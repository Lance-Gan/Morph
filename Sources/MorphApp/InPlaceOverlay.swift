import AppKit
import Combine
import ConversionCore
import SwiftUI

@MainActor
final class InPlaceRingState: ObservableObject {
    @Published var feedback: InPlaceFeedback = .info
    @Published var previewURL: URL?
    @Published var formats: [OutputFormat] = []
    @Published var highlighted: Int?
    @Published var message: String?
    @Published var name = ""
    @Published var showsList = false
    @Published var query = ""
    var select: (OutputFormat) -> Void = { _ in }
    var cancel: () -> Void = {}
}

enum OverlayTrigger { case drag, shortcut }

/// A nonactivating window. The file manager stays frontmost even while the
/// keyboard is temporarily directed to this panel.
final class FileActionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    var handleKey: ((NSEvent) -> Bool)?
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, handleKey?(event) == true { return }
        super.sendEvent(event)
    }
}

@MainActor
final class InPlaceOverlay: NSObject, NSWindowDelegate {
    let state = InPlaceRingState()
    var destinationActivity: (() -> Void)?
    private static let measuresLatency = ProcessInfo.processInfo.environment["MORPH_GESTURE_QA"] == "1"
    private let model: PanelModel
    private(set) var panel: FileActionPanel?
    private var inputs: [URL] = []
    private var trigger: OverlayTrigger?
    private var anchor = CGPoint.zero
    private var originPID: pid_t?
    private var inspection: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private var releaseGrace: Task<Void, Never>?
    private var generation = UUID()
    private var observedJob: UUID?
    private var subscriptions: Set<AnyCancellable> = []
    private var outsideMonitor: Any?

    init(model: PanelModel) {
        self.model = model
        super.init()
        state.select = { [weak self] in self?.choose($0) }
        state.cancel = { [weak self] in self?.dismiss() }
        model.$jobs.sink { [weak self] jobs in self?.activityChanged(jobs) }.store(in: &subscriptions)
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            workspace.addObserver(self, selector: #selector(environmentChanged(_:)), name: name, object: nil)
        }
    }

    func show(_ urls: [URL], at point: CGPoint, trigger: OverlayTrigger) {
        let started = ProcessInfo.processInfo.systemUptime
        dismiss()
        var seen = Set<URL>()
        guard !urls.isEmpty, urls.allSatisfy({ $0.isFileURL && ["", "localhost"].contains($0.host ?? "") }) else {
            notice("Choose local files in Finder.", at: point)
            return
        }
        inputs = urls.filter { seen.insert($0.standardizedFileURL).inserted }
        self.trigger = trigger
        anchor = point
        originPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        state.previewURL = inputs.count == 1 ? inputs.first : nil
        state.name = inputs.count == 1 ? inputs[0].lastPathComponent : "\(inputs.count) files"
        state.feedback = .progress
        state.message = "Checking formats…"
        display(at: point, keyboard: trigger == .shortcut)
        let selection = inputs
        let token = generation
        let worker = Task.detached(priority: .userInitiated) { try PanelModel.commonTargets(for: selection) }
        inspection = Task { [weak self] in
            let result = await withTaskCancellationHandler { await worker.result } onCancel: { worker.cancel() }
            guard let self, generation == token, !Task.isCancelled else { return }
            inspection = nil
            switch result {
            case let .success(formats) where !formats.isEmpty:
                state.formats = formats
                state.message = nil
                if Self.measuresLatency {
                    let elapsed = (ProcessInfo.processInfo.systemUptime - started) * 1000
                    let sample = String(format: "[MorphOverlay] %@ eligible to actionable %.1f ms\n", trigger == .drag ? "drag" : "shortcut", elapsed)
                    FileHandle.standardError.write(Data(sample.utf8))
                }
                announce("\(state.name). \(formats.count) available formats.")
            case .success: notice("These files have no common output format.", at: point)
            case let .failure(error): notice(error.localizedDescription, at: point)
            }
        }
    }

    func notice(_ message: String, at point: CGPoint) {
        dismiss()
        state.feedback = .failure
        state.message = message
        anchor = point
        display(at: point, keyboard: false)
        announce(message)
        scheduleDismiss(after: .seconds(6))
    }

    private func display(at point: CGPoint, keyboard: Bool) {
        if panel == nil {
            let window = FileActionPanel(contentRect: .init(origin: .zero, size: InPlaceRingLayout.size),
                styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            window.title = "Morph File Actions"
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = false
            window.level = .popUpMenu
            window.isFloatingPanel = true
            window.hidesOnDeactivate = false
            window.isReleasedWhenClosed = false
            window.isMovable = false
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
            window.delegate = self
            window.handleKey = { [weak self] in self?.key($0) ?? false }
            let hosting = OverlayDropView(rootView: InPlaceRingView(state: state))
            hosting.overlay = self
            hosting.registerForDraggedTypes([.fileURL, .init("NSFilenamesPboardType")])
            window.contentView = hosting
            panel = window
        }
        guard let panel, let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main else { return }
        panel.setFrame(PanelPlacement.frame(size: InPlaceRingLayout.size, anchor: point, screen: screen.visibleFrame), display: false)
        panel.ignoresMouseEvents = trigger == nil
        if keyboard {
            panel.makeKeyAndOrderFront(nil)
            // Detect clicks outside the key panel even when Finder was already active.
            outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { self?.dismiss() }
            }
        } else { panel.orderFrontRegardless() }
    }

    @objc private func environmentChanged(_ notification: Notification) {
        guard trigger != nil else { return }
        if notification.name == NSWorkspace.activeSpaceDidChangeNotification ||
            NSWorkspace.shared.frontmostApplication?.processIdentifier != originPID { dismiss() }
    }

    func dragEnded() {
        guard trigger == .drag else { return }
        // Finder can release the physical button just before AppKit delivers performDragOperation.
        releaseGrace?.cancel()
        releaseGrace = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled, self?.trigger == .drag else { return }
            self?.dismiss()
        }
    }

    func target(for sender: NSDraggingInfo, in view: NSView) -> Int? {
        guard trigger == .drag, sender.draggingSourceOperationMask.contains(.copy), let panel else { return nil }
        let location = panel.convertPoint(toScreen: sender.draggingLocation)
        guard hypot(location.x - anchor.x, location.y - anchor.y) >= 10 else { return nil }
        let original = view.convert(sender.draggingLocation, from: nil)
        let point = CGPoint(x: original.x, y: view.isFlipped ? original.y : view.bounds.height - original.y)
        return InPlaceRingLayout.target(at: point, formats: state.formats)
    }

    func drop(_ sender: NSDraggingInfo, in view: NSView) -> Bool {
        guard let index = target(for: sender, in: view), state.formats.indices.contains(index) else { return false }
        // The final drag session itself must still carry exactly the inspected files.
        var seen = Set<URL>()
        let supplied = InPlaceGestureMonitor.localFileURLs(in: sender.draggingPasteboard)
            .map(\.standardizedFileURL).filter { seen.insert($0).inserted }
        guard !supplied.isEmpty, supplied == inputs.map(\.standardizedFileURL) else { dismiss(); return false }
        choose(state.formats[index])
        return true
    }

    func key(_ event: NSEvent) -> Bool {
        guard trigger == .shortcut else { return false }
        if event.keyCode == 53 { dismiss(); return true }
        guard !state.formats.isEmpty, !event.isARepeat,
              event.modifierFlags.intersection([.control, .command, .option]).isEmpty else { return false }
        if !state.showsList {
            let count = InPlaceRingLayout.visibleCount(state.formats)
            func confirm(_ index: Int) {
                if state.formats.count > count && index == count - 1 { state.showsList = true }
                else { choose(state.formats[index]) }
            }
            if let number = Int(event.charactersIgnoringModifiers ?? ""), (1...count).contains(number) {
                confirm(number - 1)
                return true
            }
            let direction: CGVector
            switch event.keyCode {
            case 123: direction = CGVector(dx: -1, dy: 0)
            case 124: direction = CGVector(dx: 1, dy: 0)
            case 125: direction = CGVector(dx: 0, dy: 1)
            case 126: direction = CGVector(dx: 0, dy: -1)
            case 36, 76: confirm(state.highlighted ?? 0); return true
            default: return false
            }
            state.highlighted = InPlaceRingLayout.next(from: state.highlighted, direction: direction, formats: state.formats)
            return true
        }
        let visible = InPlaceRingLayout.filtered(state.formats, query: state.query)
        let indices = visible.compactMap { state.formats.firstIndex(of: $0) }
        guard !indices.isEmpty else { return false }
        let position = state.highlighted.flatMap { indices.firstIndex(of: $0) }
        switch event.keyCode {
        case 126: state.highlighted = indices[((position ?? 0) + indices.count - 1) % indices.count]
        case 125: state.highlighted = indices[((position ?? -1) + 1) % indices.count]
        case 36, 76: if let selected = state.highlighted, indices.contains(selected) { choose(state.formats[selected]) } else { choose(visible[0]) }
        default: return false
        }
        return true
    }

    private func choose(_ format: OutputFormat) {
        guard trigger != nil, state.formats.contains(format) else { return }
        let urls = inputs
        let point = anchor
        dismiss()
        guard let id = model.enqueueOverlay(urls, format: format) else { return }
        observedJob = id
        anchor = point
        activityChanged(model.jobs)
        display(at: point, keyboard: false)
    }

    private func activityChanged(_ jobs: [WorkflowJob]) {
        guard let id = observedJob, let job = jobs.first(where: { $0.id == id }) else { return }
        switch job.status {
        case .running, .cancelling: state.feedback = .progress; state.message = "Converting \(min(job.outputs.count + 1, job.inputs.count)) of \(job.inputs.count)…"
        case .queued: state.feedback = .progress; state.message = "Queued for conversion"
        case .completed: state.feedback = .success; state.message = job.outputs.count == 1 ? "Saved \(job.outputs[0].lastPathComponent)" : "Saved \(job.outputs.count) files"
        case .failed, .interrupted: state.feedback = .failure; state.message = job.message
        case .cancelled: state.message = "Conversion cancelled"
        }
        if !job.status.isPending || job.status == .queued && model.queuePaused {
            observedJob = nil
            if let message = state.message { announce(message) }
            scheduleDismiss(after: .seconds(job.status == .failed ? 6 : 3))
        }
    }

    private func announce(_ message: String) {
        guard NSWorkspace.shared.isVoiceOverEnabled, let panel else { return }
        NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [
            .announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
    }

    private func scheduleDismiss(after delay: Duration) {
        expiry?.cancel()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: delay)
            if !Task.isCancelled { self?.dismiss() }
        }
    }

    func dismiss() {
        generation = UUID()
        inspection?.cancel(); inspection = nil
        expiry?.cancel(); expiry = nil
        releaseGrace?.cancel(); releaseGrace = nil
        if let outsideMonitor { NSEvent.removeMonitor(outsideMonitor); self.outsideMonitor = nil }
        trigger = nil
        observedJob = nil
        panel?.orderOut(nil)
        state.formats = []
        state.message = nil
        state.feedback = .info
        state.previewURL = nil
        state.name = ""
        state.highlighted = nil
        state.showsList = false
        state.query = ""
        inputs = []
    }
}

private final class OverlayDropView: NSHostingView<InPlaceRingView> {
    weak var overlay: InPlaceOverlay?
    override func wantsPeriodicDraggingUpdates() -> Bool { true }
    override func draggingEnded(_ sender: NSDraggingInfo) { overlay?.dragEnded() }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }
    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard let overlay else { return [] }
        overlay.destinationActivity?()
        let index = overlay.target(for: sender, in: self)
        if overlay.state.highlighted != index { overlay.state.highlighted = index }
        return index == nil ? [] : .copy
    }
    override func draggingExited(_ sender: NSDraggingInfo?) { overlay?.state.highlighted = nil }
    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { overlay?.target(for: sender, in: self) != nil }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { overlay?.drop(sender, in: self) ?? false }
}
