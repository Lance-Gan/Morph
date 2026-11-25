import AppKit

/// One external primary-button gesture. All input is sampled on the AppKit main thread.
/// A file URL on the drag pasteboard can outlive its drag. A new declaration after
/// mouse-down, movement and an intentional modifier are required before reading it.
struct FileDragObservation {
    private let start: CGPoint
    private let initialChange: Int
    private let sourcePID: pid_t
    private var restPoint: CGPoint?
    private var restBegan: TimeInterval = 0
    private var restChange: Int?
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

    /// A dwell starts only after a new drag has travelled clear of its source.
    /// Pointer jitter is measured against the anchor, so slow motion cannot accumulate hold time.
    mutating func restingIntent(at point: CGPoint, change: Int, now: TimeInterval, enabled: Bool) -> Bool {
        guard enabled, change != initialChange, change != rejectedChange, presentedChange == nil,
              hypot(point.x - start.x, point.y - start.y) >= 18 else {
            restPoint = nil
            return false
        }
        if let anchor = restPoint, restChange == change, hypot(anchor.x - point.x, anchor.y - point.y) <= 4 {
            return now - restBegan >= 0.62
        }
        restPoint = point
        restBegan = now
        restChange = change
        return false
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
    var dragDwellEnabled = false { didSet { if oldValue != dragDwellEnabled { cancel() } } }
    var onRightHoldObserved: ((CGPoint) -> Void)?

    private let onDrag: ([URL], CGPoint) -> Void
    private let onEnd: () -> Void
    private var running = false
    private var leftMonitor: Any?
    private var rightMonitor: Any?
    var monitorsDrag: Bool { leftMonitor != nil }
    var monitorsRightClick: Bool { rightMonitor != nil }
    private var timer: Timer?
    private var pressTimer: Timer?
    private var lastPolledPress = false
    private var lastMotionTime = -Double.infinity
    private var lastMotionFlags: NSEvent.ModifierFlags = []
    private let diagnostics = ProcessInfo.processInfo.environment["MORPH_GESTURE_QA"] == "1"
    private var previousDiagnostic = ""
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
        lastMotionTime = -.infinity
        timer?.invalidate()
        timer = nil
        if wasPresenting { onEnd() }
    }

    private func configureMonitors() {
        if running && observesDrag {
            if leftMonitor == nil { leftMonitor = install([.leftMouseDown, .leftMouseDragged, .leftMouseUp]) }
            if pressTimer == nil {
                // Recover a down edge even when the source's tracking loop owns the event.
                // Idle checks sample one button bit; they do not read a pasteboard or a key.
                lastPolledPress = Self.buttons & 1 != 0
                let timer = Timer(timeInterval: 0.125, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.checkForMissedPress() }
                }
                timer.tolerance = 0.025
                pressTimer = timer
                RunLoop.main.add(timer, forMode: .common)
            }
        } else {
            if let leftMonitor { NSEvent.removeMonitor(leftMonitor) }
            self.leftMonitor = nil
            pressTimer?.invalidate()
            pressTimer = nil
            if drag != nil { cancel() }
        }
        if running && observesRightClick {
            if rightMonitor == nil { rightMonitor = install(.rightMouseDown) }
        } else if let rightMonitor {
            NSEvent.removeMonitor(rightMonitor)
            self.rightMonitor = nil
            if rightHold != nil { cancel() }
        }
        trace("monitors primary=\(leftMonitor != nil) fallback=\(pressTimer != nil) secondary=\(rightMonitor != nil)")
    }

    private func install(_ mask: NSEvent.EventTypeMask) -> Any? {
        NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            MainActor.assumeIsolated { self?.mouseDown(event) }
        }
    }

    private func mouseDown(_ event: NSEvent) {
        if event.type == .leftMouseDragged {
            lastMotionFlags = event.modifierFlags
            lastMotionTime = ProcessInfo.processInfo.systemUptime
            if drag != nil { sample() }
            return
        }
        if event.type == .leftMouseUp {
            lastPolledPress = false
            if drag != nil { cancel() }
            trace("primary up")
            return
        }
        if event.type == .leftMouseDown, drag != nil && lastPolledPress { return }
        cancel()
        let target = Self.sourceApplication(event)
        trace("down target=\(Self.role(target)) front=\(Self.role(NSWorkspace.shared.frontmostApplication))")
        guard let source = target, source.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        let point = NSEvent.mouseLocation
        switch event.type {
        case .leftMouseDown where observesDrag:
            lastPolledPress = true
            drag = FileDragObservation(start: point, change: dragBoard.changeCount,
                                       sourcePID: source.processIdentifier)
            lastMotionFlags = event.modifierFlags
            lastMotionTime = ProcessInfo.processInfo.systemUptime
        case .rightMouseDown where observesRightClick && source.bundleIdentifier == "com.apple.finder":
            rightHold = RightHoldObservation(start: point, time: ProcessInfo.processInfo.systemUptime)
        default:
            return
        }
        startSampling()
    }

    private static var buttons: Int {
        let quartzLeft = CGEventSource.buttonState(.combinedSessionState, button: .left)
        return NSEvent.pressedMouseButtons | (quartzLeft ? 1 : 0)
    }

    private func checkForMissedPress() {
        let pressed = Self.buttons & 1 != 0
        defer { lastPolledPress = pressed }
        guard pressed, !lastPolledPress, drag == nil, rightHold == nil,
              let source = NSWorkspace.shared.frontmostApplication,
              source.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
        drag = FileDragObservation(start: NSEvent.mouseLocation, change: dragBoard.changeCount, sourcePID: source.processIdentifier)
        trace("polled down front=\(Self.role(source)) base=\(dragBoard.changeCount)")
        startSampling()
    }

    private func startSampling() {
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }
        timer.tolerance = 0.005
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private static func sourceApplication(_ event: NSEvent) -> NSRunningApplication? {
        let target = event.cgEvent?.getIntegerValueField(.eventTargetUnixProcessID) ?? 0
        let front = NSWorkspace.shared.frontmostApplication
        let pid = sourcePID(target: target, listener: ProcessInfo.processInfo.processIdentifier, front: front?.processIdentifier)
        guard let pid, pid != front?.processIdentifier else { return front }
        return NSRunningApplication(processIdentifier: pid) ?? front
    }

    nonisolated static func sourcePID(target: Int64, listener: pid_t, front: pid_t?) -> pid_t? {
        // Apple's global callbacks observe events dispatched outside this app. In a
        // Finder drag, the copied CGEvent can nevertheless report our listener PID.
        guard target > 0, let pid = pid_t(exactly: target), pid != listener else { return front }
        return pid
    }

    /// Only a real AppKit destination update may extend the observation.
    func noteDestinationActivity() {
        drag?.destinationIsTracking(now: ProcessInfo.processInfo.systemUptime)
    }

    private func sample() {
        let buttons = Self.buttons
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
        let motionIsRecent = now - lastMotionTime < 0.12
        let effectiveButtons = buttons == 0 && motionIsRecent ? 1 : buttons
        guard gesture.remainsActive(buttons: effectiveButtons, activePID: activeApp?.processIdentifier, change: change, now: now) else {
            trace("ended buttons=\(buttons) front=\(Self.role(activeApp)) change=\(change)")
            cancel()
            return
        }
        // Releasing the modifier after opening leaves both hands free to aim.
        if gesture.presentedChange != nil { return }
        let relevant: NSEvent.ModifierFlags = [.command, .control, .option, .shift]
        let quartz = NSEvent.ModifierFlags(rawValue: UInt(CGEventSource.flagsState(.combinedSessionState).rawValue))
        let held = NSEvent.modifierFlags.intersection(relevant) == dragModifier || quartz.intersection(relevant) == dragModifier
        let eventHeld = motionIsRecent && lastMotionFlags.intersection(relevant) == dragModifier
        let unmodified = NSEvent.modifierFlags.intersection(relevant).isEmpty
            && quartz.intersection(relevant).isEmpty && (!motionIsRecent || lastMotionFlags.intersection(relevant).isEmpty)
        let resting = gesture.restingIntent(at: point, change: change, now: now, enabled: dragDwellEnabled && unmodified)
        drag = gesture
        let inspect = gesture.shouldInspect(at: point, change: change, modifierDown: held || eventHeld || resting)
        if diagnostics {
            trace("sample buttons=\(buttons) event=\(motionIsRecent) modifier=\(held) eventModifier=\(eventHeld) change=\(change) inspect=\(inspect) fileType=\(board.availableType(from: [.fileURL]) != nil)")
        }
        guard inspect, board.availableType(from: [.fileURL]) != nil else { return }
        let urls = Self.localFileURLs(in: board)
        guard board.changeCount == change, effectiveButtons == 1 else { return }
        guard !urls.isEmpty else {
            trace("rejected payload")
            gesture.reject(change: change)
            drag = gesture
            return
        }
        gesture.presented(change: change, now: now)
        drag = gesture
        trace("presented files=true")
        onDrag(urls, point)
    }

    private static func role(_ app: NSRunningApplication?) -> String {
        guard let app else { return "unknown" }
        if app.processIdentifier == ProcessInfo.processInfo.processIdentifier { return "self" }
        return app.bundleIdentifier == "com.apple.finder" ? "Finder" : "external"
    }

    private func trace(_ message: @autoclosure () -> String) {
        guard diagnostics else { return }
        let value = message()
        guard value != previousDiagnostic else { return }
        previousDiagnostic = value
        FileHandle.standardError.write(Data("[MorphGesture] \(value)\n".utf8))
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
        pressTimer?.invalidate()
    }
}
