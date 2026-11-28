import AppKit
import Combine
import ConversionCore
import SwiftUI

@MainActor
final class InPlaceRingState: ObservableObject {
    @Published var feedback: InPlaceFeedback = .info
    @Published var formats: [OutputFormat] = []
    @Published var highlighted: Int?
    @Published var message: String?
    @Published var name = ""
    @Published var showsList = false
    @Published var query = ""
    @Published var design: RingDesign = .configured
    @Published var session = UUID()
    @Published var fileCount = 0
    @Published var isKeyboard = false
    @Published var selectedFormat: OutputFormat?
    @Published var titles: [OutputFormat: String] = [:]
    func presetName(for format: OutputFormat) -> String? {
        guard let title = titles[format], title != format.panelTitle else { return nil }
        return title
    }
    var filteredFormats: [OutputFormat] { InPlaceRingLayout.filtered(formats, query: query, titles: titles) }
    @Published var compactReceipt = false
    @Published var outputs: [URL] = []
    @Published var advancedHighlighted = false
    @Published var offersAdvanced = false
    var advanced: () -> Void = {}
    var resultAction: (SavedFileAction) -> Void = { _ in }
    var receiptInteraction: (Bool) -> Void = { _ in }
    var select: (OutputFormat) -> Void = { _ in }
    var cancel: () -> Void = {}
}

enum SavedFileAction { case reveal, open, copy }

enum OverlayTrigger { case drag, shortcut }

/// A nonactivating window. The file manager stays frontmost even while the
/// keyboard is temporarily directed to this panel.
final class FileActionPanel: NSPanel {
    var acceptsKeyboard = true
    override var canBecomeKey: Bool { acceptsKeyboard }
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
    var onAdvanced: (([URL], CGPoint) -> Void)?
    var destinationActivity: (() -> Void)?
    private static let measuresLatency = ProcessInfo.processInfo.environment["MORPH_GESTURE_QA"] == "1"
    private let model: PanelModel
    private(set) var panel: FileActionPanel?
    private var inputs: [URL] = []
    private var scope = RingScope.mixed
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

    init(model: PanelModel, filePasteboard: NSPasteboard? = nil) {
        self.model = model
        super.init()
        state.select = { [weak self] in self?.choose($0) }
        state.cancel = { [weak self] in self?.dismiss() }
        state.advanced = { [weak self] in self?.openAdvanced() }
        state.resultAction = { [weak self] in self?.performResultAction($0, filePasteboard: filePasteboard) }
        state.receiptInteraction = { [weak self] held in
            guard let self, state.feedback == .success else { return }
            if held { expiry?.cancel() } else { scheduleDismiss(after: .seconds(6)) }
        }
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
        state.fileCount = inputs.count
        state.isKeyboard = trigger == .shortcut
        state.name = inputs.count == 1 ? inputs[0].lastPathComponent : "\(inputs.count) files"
        state.feedback = .progress
        state.message = "Checking formats…"
        display(at: point, keyboard: trigger == .shortcut)
        let selection = inputs
        let token = generation
        let worker = Task.detached(priority: .userInitiated) {
            try PanelModel.inspectSelection(selection)
        }
        inspection = Task { [weak self] in
            let result = await withTaskCancellationHandler { await worker.result } onCancel: { worker.cancel() }
            guard let self, generation == token, !Task.isCancelled else { return }
            inspection = nil
            switch result {
            case let .success(options) where !options.formats.isEmpty || options.hasAdvanced:
                scope = options.scope
                state.formats = model.ringFormats(options.formats, scope: scope, inputCount: selection.count)
                state.offersAdvanced = options.hasAdvanced
                state.titles = Dictionary(uniqueKeysWithValues: state.formats.map { ($0, model.ringTitle(for: $0, scope: scope, inputCount: selection.count)) })
                state.message = nil
                if Self.measuresLatency {
                    let elapsed = (ProcessInfo.processInfo.systemUptime - started) * 1000
                    let sample = String(format: "[MorphOverlay] %@ eligible to actionable %.1f ms\n", trigger == .drag ? "drag" : "shortcut", elapsed)
                    FileHandle.standardError.write(Data(sample.utf8))
                }
                announce("\(state.name). \(state.formats.count) formats." + (state.offersAdvanced ? " Advanced options available." : ""))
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
        // AppKit can lend a nonactivating drag destination key status without activating Morph.
        panel.acceptsKeyboard = trigger != nil
        if keyboard {
            panel.makeKeyAndOrderFront(nil)
            // Detect clicks outside the key panel even when Finder was already active.
            outsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { self?.dismiss() }
            }
        } else { panel.orderFrontRegardless() }
    }

    @objc private func environmentChanged(_ notification: Notification) {
        guard panel?.isVisible == true else { return }
        if notification.name == NSWorkspace.activeSpaceDidChangeNotification ||
            (originPID != nil && NSWorkspace.shared.frontmostApplication?.processIdentifier != originPID) { dismiss() }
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

    enum DropTarget: Equatable { case format(Int), advanced }

    func dropTarget(at point: CGPoint) -> DropTarget? {
        if state.offersAdvanced {
            let count = InPlaceRingLayout.visibleCount(state.formats)
            if Capsule().path(in: InPlaceRingLayout.advancedZone(for: count)).contains(point) { return .advanced }
        }
        return InPlaceRingLayout.target(at: point, formats: state.formats, design: state.design).map(DropTarget.format)
    }

    func target(for sender: NSDraggingInfo, in view: NSView) -> DropTarget? {
        guard trigger == .drag, sender.draggingSourceOperationMask.contains(.copy), let panel else { return nil }
        let location = panel.convertPoint(toScreen: sender.draggingLocation)
        guard hypot(location.x - anchor.x, location.y - anchor.y) >= 10 else { return nil }
        let original = view.convert(sender.draggingLocation, from: nil)
        let point = CGPoint(x: original.x, y: view.isFlipped ? original.y : view.bounds.height - original.y)
        return dropTarget(at: point)
    }

    func drop(_ sender: NSDraggingInfo, in view: NSView) -> Bool {
        guard let choice = target(for: sender, in: view) else { return false }
        // The final drag session itself must still carry exactly the inspected files.
        var seen = Set<URL>()
        let supplied = InPlaceGestureMonitor.localFileURLs(in: sender.draggingPasteboard)
            .map(\.standardizedFileURL).filter { seen.insert($0).inserted }
        guard !supplied.isEmpty, supplied == inputs.map(\.standardizedFileURL) else { dismiss(); return false }
        switch choice {
        case let .format(index): choose(state.formats[index])
        case .advanced: openAdvanced()
        }
        return true
    }

    private func openAdvanced() {
        guard let onAdvanced, trigger != nil, state.offersAdvanced else { return }
        let selection = inputs, point = anchor
        dismiss()
        onAdvanced(selection, point)
    }

    func key(_ event: NSEvent) -> Bool {
        if state.compactReceipt && event.keyCode == 53 { dismiss(); return true }
        guard trigger == .shortcut else { return false }
        if event.keyCode == 53 { dismiss(); return true }
        guard !event.isARepeat,
              event.modifierFlags.intersection([.control, .command, .option]).isEmpty else { return false }
        if !state.showsList {
            if event.charactersIgnoringModifiers == "," || event.charactersIgnoringModifiers == "，" {
                openAdvanced()
                return true
            }
            guard !state.formats.isEmpty else { return false }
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
        let visible = state.filteredFormats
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
        guard let id = model.enqueueOverlay(urls, format: format, scope: scope) else { return }
        releaseGrace?.cancel()
        trigger = nil
        state.selectedFormat = format
        if let panel {
            let wasKey = panel.isKeyWindow
            // Ordering out lets AppKit return key focus to the source application.
            // Present the progress and receipt in place as a mouse-only panel.
            if wasKey { panel.orderOut(nil) }
            panel.acceptsKeyboard = false
            panel.ignoresMouseEvents = true
            if wasKey { panel.orderFrontRegardless() }
        }
        observeJob(id)
    }

    func observeExport(id: UUID, at point: CGPoint) {
        dismiss()
        anchor = point
        originPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        display(at: point, keyboard: false)
        observeJob(id)
    }

    func observeJob(_ id: UUID) {
        observedJob = id
        activityChanged(model.jobs)
    }

    private func activityChanged(_ jobs: [WorkflowJob]) {
        guard let id = observedJob, let job = jobs.first(where: { $0.id == id }) else { return }
        switch job.status {
        case .running, .cancelling:
            state.feedback = .progress
            state.message = job.status == .cancelling ? "Cancelling…" : "Converting \(min(job.outputs.count + 1, job.outputCount)) of \(job.outputCount)…"
        case .queued:
            state.feedback = .progress
            state.message = model.queuePaused ? "Queue paused" : "Queued for conversion"
        case .completed where !job.outputs.isEmpty && job.outputs.count == job.outputCount:
            state.outputs = job.outputs
            state.feedback = .success
            state.message = job.outputs.count == 1 ? "Saved \(job.outputs[0].lastPathComponent)" : "Saved \(job.outputs.count) files"
            if !state.compactReceipt, let panel {
                let midpoint = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
                state.compactReceipt = true
                if let display = panel.screen {
                    panel.setFrame(PanelPlacement.frame(size: InPlaceRingLayout.receiptSize, anchor: midpoint, screen: display.visibleFrame), display: false)
                }
                panel.ignoresMouseEvents = false
            }
        case .failed, .interrupted, .completed, .cancelled:
            let prefix = job.outputs.isEmpty ? "" : "Saved \(job.outputs.count) of \(job.outputCount). "
            state.feedback = job.status == .cancelled ? .info : .failure
            let detail = job.status == .cancelled ? "Conversion cancelled" : job.message.isEmpty ? "Conversion interrupted" : job.message
            state.message = prefix + detail
        }
        if !job.status.isPending || job.status == .queued && model.queuePaused {
            observedJob = nil
            if let message = state.message { announce(message) }
            scheduleDismiss(after: .seconds(6))
        }
    }

    private func performResultAction(_ action: SavedFileAction, filePasteboard: NSPasteboard?) {
        let urls = state.outputs
        guard !urls.isEmpty else { return }
        guard urls.allSatisfy({ FileManager.default.fileExists(atPath: $0.path) }) else {
            notice("The saved file is no longer at its original location.", at: anchor)
            return
        }
        switch action {
        case .reveal:
            NSWorkspace.shared.activateFileViewerSelecting(urls)
        case .open:
            guard urls.count == 1, NSWorkspace.shared.open(urls[0]) else {
                notice("The saved file could not be opened.", at: anchor)
                return
            }
        case .copy:
            let pasteboard = filePasteboard ?? .general
            pasteboard.clearContents()
            guard pasteboard.writeObjects(urls as [NSURL]) else {
                notice("The saved file could not be copied.", at: anchor)
                return
            }
        }
        dismiss()
    }

    private func announce(_ message: String) {
        guard NSWorkspace.shared.isVoiceOverEnabled, let panel else { return }
        NSAccessibility.post(element: panel, notification: .announcementRequested, userInfo: [
            .announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
    }

    private func scheduleDismiss(after delay: Duration) {
        expiry?.cancel()
        if state.feedback == .success && NSWorkspace.shared.isVoiceOverEnabled { return }
        expiry = Task { [weak self] in
            try? await Task.sleep(for: delay)
            if !Task.isCancelled { self?.dismiss() }
        }
    }

    func dismiss() {
        generation = UUID()
        state.session = generation
        state.advancedHighlighted = false
        state.offersAdvanced = false
        state.selectedFormat = nil
        state.compactReceipt = false
        state.titles = [:]
        state.fileCount = 0
        state.outputs = []
        inspection?.cancel(); inspection = nil
        expiry?.cancel(); expiry = nil
        releaseGrace?.cancel(); releaseGrace = nil
        if let outsideMonitor { NSEvent.removeMonitor(outsideMonitor); self.outsideMonitor = nil }
        trigger = nil
        originPID = nil
        observedJob = nil
        panel?.orderOut(nil)
        state.formats = []
        state.message = nil
        state.feedback = .info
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
        let target = overlay.target(for: sender, in: self)
        let index: Int?
        if case let .format(value) = target { index = value } else { index = nil }
        if overlay.state.highlighted != index { overlay.state.highlighted = index }
        if overlay.state.advancedHighlighted != (target == .advanced) { overlay.state.advancedHighlighted = target == .advanced }
        return target == nil ? [] : .copy
    }
    override func draggingExited(_ sender: NSDraggingInfo?) {
        overlay?.state.highlighted = nil
        overlay?.state.advancedHighlighted = false
    }
    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { overlay?.target(for: sender, in: self) != nil }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool { overlay?.drop(sender, in: self) ?? false }
}
