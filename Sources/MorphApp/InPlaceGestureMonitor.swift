import AppKit

/// One external primary-button gesture. All input is sampled on the AppKit main thread.
/// A file URL on the drag pasteboard can outlive its drag. A new declaration after
/// mouse-down, movement and an intentional modifier are required before reading it.
struct FileDragObservation {
    private let start: CGPoint
    private let initialChange: Int
    private let sourcePID: pid_t
    private var rejectedChange: Int?
    private var lastDestinationActivity: TimeInterval?
    private(set) var presentedChange: Int?

    init(start: CGPoint, change: Int, sourcePID: pid_t) {
        self.start = start
        initialChange = change
        self.sourcePID = sourcePID
    }

    func shouldInspect(at point: CGPoint, change: Int, modifierDown: Bool) -> Bool {
        presentedChange == nil && rejectedChange != change && change != initialChange && modifierDown
            && hypot(point.x - start.x, point.y - start.y) >= 6
    }

    mutating func presented(change: Int, now: TimeInterval) {
        presentedChange = change
        lastDestinationActivity = now
    }

    mutating func reject(change: Int) { rejectedChange = change }

    mutating func destinationIsTracking(now: TimeInterval) {
        if presentedChange != nil { lastDestinationActivity = now }
    }

    func remainsActive(buttons: Int, activePID: pid_t?, change: Int, now: TimeInterval) -> Bool {
        buttons == 1 && sourcePID == activePID && (presentedChange == nil || presentedChange == change)
            && (lastDestinationActivity.map { now - $0 < 15 } ?? true)
    }
}

struct RightHoldObservation {
    let start: CGPoint
    let time: TimeInterval

    enum Result: Equatable { case waiting, observed, cancelled }

    func sample(at point: CGPoint, now: TimeInterval, buttons: Int) -> Result {
        guard buttons == 2, hypot(point.x - start.x, point.y - start.y) <= 5 else { return .cancelled }
        return now - time >= 0.65 ? .observed : .waiting
    }
}

@MainActor
final class InPlaceGestureMonitor {
    var observesDrag = true { didSet { if oldValue != observesDrag { configureMonitors() } } }
    var observesRightClick = false { didSet { if oldValue != observesRightClick { configureMonitors() } } }
    var dragModifier: NSEvent.ModifierFlags = .shift { didSet { if oldValue != dragModifier { cancel() } } }
    var onRightHoldObserved: ((CGPoint) -> Void)?

    private let onDrag: ([URL], CGPoint) -> Void
    private let onEnd: () -> Void
    private var running = false
    private var leftMonitor: Any?
    private var rightMonitor: Any?
    var monitorsDrag: Bool { leftMonitor != nil }
    var monitorsRightClick: Bool { rightMonitor != nil }
    private var timer: Timer?
    private var drag: FileDragObservation?
    private var rightHold: RightHoldObservation?
    private var dragBoard: NSPasteboard { NSPasteboard(name: .drag) }

    init(onDrag: @escaping ([URL], CGPoint) -> Void, onEnd: @escaping () -> Void) {
        self.onDrag = onDrag
        self.onEnd = onEnd
    }

    func start() {
        guard !running else { return }
        running = true
        configureMonitors()
    }

    func stop() {
        running = false
        configureMonitors()
        cancel()
    }

    /// Dismissal, completed drop or change of configuration invalidates this gesture.
    /// The next presentation always requires another physical button-down.
    func cancel() {
        let wasPresenting = drag?.presentedChange != nil
        drag = nil
        rightHold = nil
        timer?.invalidate()
        timer = nil
        if wasPresenting { onEnd() }
    }

    private func configureMonitors() {
        if running && observesDrag {
            if leftMonitor == nil { leftMonitor = install(.leftMouseDown) }
        } else if let leftMonitor {
            NSEvent.removeMonitor(leftMonitor)
            self.leftMonitor = nil
            if drag != nil { cancel() }
        }
        if running && observesRightClick {
            if rightMonitor == nil { rightMonitor = install(.rightMouseDown) }
        } else if let rightMonitor {
            NSEvent.removeMonitor(rightMonitor)
            self.rightMonitor = nil
            if rightHold != nil { cancel() }
        }
    }

    private func install(_ mask: NSEvent.EventTypeMask) -> Any? {
        NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            MainActor.assumeIsolated { self?.mouseDown(event) }
        }
    }

    private func mouseDown(_ event: NSEvent) {
        cancel()
        guard let source = Self.sourceApplication(event), source.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        let point = NSEvent.mouseLocation
        switch event.type {
        case .leftMouseDown where observesDrag:
            drag = FileDragObservation(start: point, change: dragBoard.changeCount,
                                       sourcePID: source.processIdentifier)
        case .rightMouseDown where observesRightClick && source.bundleIdentifier == "com.apple.finder":
            rightHold = RightHoldObservation(start: point, time: ProcessInfo.processInfo.systemUptime)
        default:
            return
        }
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }
        timer.tolerance = 0.005
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private static func sourceApplication(_ event: NSEvent) -> NSRunningApplication? {
        let target = event.cgEvent?.getIntegerValueField(.eventTargetUnixProcessID) ?? 0
        if target > 0, let pid = pid_t(exactly: target) {
            return NSRunningApplication(processIdentifier: pid)
        }
        return NSWorkspace.shared.frontmostApplication
    }

    /// Only a real AppKit destination update may extend the observation.
    func noteDestinationActivity() {
        drag?.destinationIsTracking(now: ProcessInfo.processInfo.systemUptime)
    }

    private func sample() {
        let buttons = NSEvent.pressedMouseButtons
        let point = NSEvent.mouseLocation
        let now = ProcessInfo.processInfo.systemUptime
        let activeApp = NSWorkspace.shared.frontmostApplication
        if let rightHold {
            guard activeApp?.bundleIdentifier == "com.apple.finder" else { cancel(); return }
            switch rightHold.sample(at: point, now: now, buttons: buttons) {
            case .waiting: return
            case .cancelled: cancel()
            case .observed:
                cancel()
                onRightHoldObserved?(rightHold.start)
            }
            return
        }
        guard var gesture = drag else { cancel(); return }
        let board = dragBoard
        let change = board.changeCount
        guard gesture.remainsActive(buttons: buttons, activePID: activeApp?.processIdentifier, change: change, now: now) else {
            cancel()
            return
        }
        // Releasing the modifier after opening leaves both hands free to aim.
        if gesture.presentedChange != nil { return }
        let modifiers = NSEvent.modifierFlags.intersection([.command, .control, .option, .shift])
        let inspect = gesture.shouldInspect(at: point, change: change, modifierDown: modifiers == dragModifier)
        guard inspect, board.availableType(from: [.fileURL]) != nil else { return }
        let urls = Self.localFileURLs(in: board)
        guard board.changeCount == change, NSEvent.pressedMouseButtons == 1 else { return }
        guard !urls.isEmpty else {
            gesture.reject(change: change)
            drag = gesture
            return
        }
        gesture.presented(change: change, now: now)
        drag = gesture
        onDrag(urls, point)
    }

    /// Only the drag pasteboard is used at runtime. Reject an entire mixed payload.
    static func localFileURLs(in board: NSPasteboard) -> [URL] {
        guard let items = board.pasteboardItems, !items.isEmpty else { return [] }
        var urls: [URL] = []
        for item in items {
            guard let value = item.string(forType: .fileURL), !value.contains("\0"), !value.contains("%00"),
                  let url = URL(string: value), url.isFileURL, url.path.hasPrefix("/"),
                  (url.host ?? "").isEmpty || url.host?.lowercased() == "localhost",
                  url.user == nil, url.password == nil, url.port == nil, url.query == nil, url.fragment == nil
            else { return [] }
            urls.append(url)
        }
        return urls
    }

    isolated deinit {
        if let leftMonitor { NSEvent.removeMonitor(leftMonitor) }
        if let rightMonitor { NSEvent.removeMonitor(rightMonitor) }
        timer?.invalidate()
    }
}
