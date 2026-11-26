import AppKit
import SwiftUI

@main
enum MorphApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        // Recording and UI tests use generated selections and a wholly in-memory queue.
        let ephemeral = CommandLine.arguments.contains("--morph-ephemeral-workflow")
        let model = PanelModel(storeURL: ephemeral ? nil : WorkflowStore.applicationURL)
        let delegate = AppDelegate(model: model)
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

/// Screen and session notifications can be nested or duplicated around a wake.
struct GestureAvailability {
    enum Reason: Hashable { case sleeping, screensAsleep, inactiveSession }
    private var suspended = Set<Reason>()
    var available: Bool { suspended.isEmpty }

    mutating func update(_ reason: Reason, suspended shouldSuspend: Bool) -> Bool {
        let before = available
        if shouldSuspend { suspended.insert(reason) } else { suspended.remove(reason) }
        return before != available
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model: PanelModel
    private var terminating = false
    private var gestureAvailability = GestureAvailability()
    private var serviceRequest: Task<Void, Never>?
    init(model: PanelModel = PanelModel()) {
        self.model = model
        super.init()
    }

    private(set) var window: NSWindow?
    private let inspector = FileInspectorController()
    private lazy var overlay = InPlaceOverlay(model: model)
    private lazy var gestures = InPlaceGestureMonitor(onDrag: { [weak self] files, point in
        self?.inspector.close()
        self?.overlay.show(files, at: point, trigger: .drag)
    }, onEnd: { [weak self] in self?.overlay.dragEnded() })
    private lazy var shortcut = FinderOverlayShortcut(onSelection: { [weak self] files, point in
        self?.inspector.close()
        self?.overlay.show(files, at: point, trigger: .shortcut)
    }, onFailure: { [weak self] reason, point in self?.overlay.notice(reason, at: point) })

    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        func submenu(_ name: String) -> NSMenu {
            let item = NSMenuItem()
            menu.addItem(item)
            let child = NSMenu(title: name)
            item.submenu = child
            return child
        }
        let commands = submenu("Morph")
        commands.addItem(withTitle: "About Morph", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        commands.addItem(.separator())
        commands.addItem(withTitle: "Hide Morph", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        commands.addItem(withTitle: "Quit Morph", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let file = submenu("File")
        file.addItem(withTitle: "Choose Files…", action: #selector(chooseFiles), keyEquivalent: "o").target = self
        file.addItem(withTitle: "Close Window", action: #selector(hidePanel), keyEquivalent: "w").target = self
        let edit = submenu("Edit")
        for (title, selector, key) in [("Cut", "cut:", "x"), ("Copy", "copy:", "c"),
                                       ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(selector), keyEquivalent: key)
        }
        let windows = submenu("Window")
        windows.addItem(withTitle: "Show Morph", action: #selector(showPanel), keyEquivalent: "0").target = self
        windows.addItem(withTitle: "Activity", action: #selector(showActivity), keyEquivalent: "j").target = self
        NSApp.mainMenu = menu

        statusItem = makeStatusItem()
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        applyGesturePreferences()
        gestures.onRightHoldObserved = { _ in
            UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: "observedRightHoldAt")
        }
        overlay.onAdvanced = { [weak self] urls, point in
            guard let self else { return }
            inspector.show(model: model, inputs: urls, at: point) { [weak self] id in self?.overlay.observeExport(id: id, at: point) }
        }
        overlay.destinationActivity = { [weak self] in self?.gestures.noteDestinationActivity() }
        gestures.start()
        shortcut.start()
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification,
                     NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification,
                     NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            workspace.addObserver(self, selector: #selector(sessionChanged), name: name, object: nil)
        }

        NotificationCenter.default.addObserver(self, selector: #selector(applyGesturePreferences),
            name: UserDefaults.didChangeNotification, object: nil)
    }

    @objc private func sessionChanged(_ notification: Notification) {
        guard !terminating else { return }
        let change: (GestureAvailability.Reason, Bool)
        switch notification.name {
        case NSWorkspace.willSleepNotification: change = (.sleeping, true)
        case NSWorkspace.didWakeNotification: change = (.sleeping, false)
        case NSWorkspace.screensDidSleepNotification: change = (.screensAsleep, true)
        case NSWorkspace.screensDidWakeNotification: change = (.screensAsleep, false)
        case NSWorkspace.sessionDidResignActiveNotification: change = (.inactiveSession, true)
        case NSWorkspace.sessionDidBecomeActiveNotification: change = (.inactiveSession, false)
        default: return
        }
        guard gestureAvailability.update(change.0, suspended: change.1) else { return }
        if gestureAvailability.available {
            gestures.start()
            shortcut.start()
        } else {
            serviceRequest?.cancel()
            gestures.stop()
            shortcut.stop()
            inspector.close()
            overlay.dismiss()
        }
    }

    @objc private func applyGesturePreferences() {
        let defaults = UserDefaults.standard
        gestures.observesDrag = !defaults.bool(forKey: "disableDragRing")
        gestures.dragDwellEnabled = defaults.bool(forKey: "dragDwellEnabled")
        shortcut.setChord(FinderRingChord(rawValue: defaults.string(forKey: "finderRingChord") ?? "") ?? .controlCommandM)
        gestures.observesRightClick = defaults.bool(forKey: "observeRightHold")
        gestures.dragModifier = defaults.string(forKey: "dragRingModifier") == "Option" ? .option : .shift
    }

    @objc func showMorphRing(_ board: NSPasteboard, userData: String?,
                            error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let urls = FinderFiles.urls(from: board)
        guard !urls.isEmpty else {
            error.pointee = "Select local files in Finder."
            return
        }
        let point = NSEvent.mouseLocation
        serviceRequest?.cancel()
        serviceRequest = Task { [weak self] in
            guard let self else { return }
            // Services can transiently activate its provider. Hand key ownership
            // back to the calling Finder before ordering the nonactivating panel.
            guard let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first else { return }
            let workspace = NSWorkspace.shared
            let providerPID = ProcessInfo.processInfo.processIdentifier
            let finderPID = finder.processIdentifier
            guard let front = workspace.frontmostApplication?.processIdentifier,
                  front == finderPID || front == providerPID else { return }
            inspector.close()
            overlay.dismiss()
            if front == providerPID || NSApp.isActive {
                NSApp.yieldActivation(to: finder)
                _ = finder.activate(options: [])
            }
            // Finder can report isActive before Services finishes transferring the
            // foreground session. Let that transfer settle before borrowing key focus.
            var finderWasFront = false
            let deadline = ContinuousClock.now + .seconds(1)
            while !Task.isCancelled, ContinuousClock.now < deadline {
                let front = workspace.frontmostApplication?.processIdentifier
                guard front == finderPID || front == providerPID else { return }
                let finderOwnsFocus = front == finderPID && !NSApp.isActive
                if finderOwnsFocus && finderWasFront { break }
                finderWasFront = finderOwnsFocus
                try? await Task.sleep(for: .milliseconds(20))
            }
            guard !Task.isCancelled, workspace.frontmostApplication?.processIdentifier == finderPID,
                  finder.isActive, !NSApp.isActive else { return }
            overlay.show(urls, at: point, trigger: .shortcut)
        }
    }

    func makeStatusItem() -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "square.2.layers.3d", accessibilityDescription: "Open Morph")
        item.button?.setAccessibilityLabel("Open Morph")
        item.button?.toolTip = "Morph — click to open or drop files to convert"
        item.button?.target = self
        item.button?.action = #selector(showPanel)
        if let button = item.button {
            let target = StatusDropTarget(frame: button.bounds)
            target.autoresizingMask = [.width, .height]
            target.receive = { [weak self] urls in self?.receive(urls) }
            button.addSubview(target)
        }
        return item
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        receive(urls)
    }

    @objc func transformFiles(_ pasteboard: NSPasteboard, userData: String?,
                              error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let urls = FinderFiles.urls(from: pasteboard)
        guard !urls.isEmpty, urls.allSatisfy(\.isFileURL) else {
            error.pointee = "Select local files in Finder and try again."
            return
        }
        receive(urls)
    }

    private func receive(_ urls: [URL]) {
        presentPanel(atPointer: true)
        guard !urls.isEmpty, urls.allSatisfy(\.isFileURL) else {
            let alert = NSAlert()
            alert.messageText = "Choose local files to convert."
            if let window { alert.beginSheetModal(for: window) }
            return
        }
        model.receive(urls)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if !terminating {
            terminating = true
            inspector.close()
            gestures.stop()
            shortcut.stop()
            overlay.dismiss()
            Task {
                await model.finishForTermination()
                sender.reply(toApplicationShouldTerminate: true)
            }
        }
        return .terminateLater
    }

    @objc private func showActivity() {
        showPanel()
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .morphShowActivity, object: nil)
        }
    }

    @objc private func hidePanel() {
        window?.orderOut(nil)
        NSApp.setActivationPolicy(.accessory)
    }

    func windowWillClose(_ notification: Notification) {
        if notification.object as? NSWindow === window { NSApp.setActivationPolicy(.accessory) }
    }

    @objc private func chooseFiles() {
        showPanel()
        model.chooseFiles()
    }

    @objc func showPanel() { presentPanel(atPointer: false) }

    private func presentPanel(atPointer: Bool) {
        overlay.dismiss()
        NSApp.setActivationPolicy(.regular)
        if window == nil {
            let panel = ConversionWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 480),
                                         styleMask: [.borderless, .closable, .resizable],
                                         backing: .buffered, defer: false)
            panel.title = "Morph"
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = false
            panel.isMovableByWindowBackground = true
            panel.level = .floating
            panel.hidesOnDeactivate = true
            panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            panel.isReleasedWhenClosed = false
            panel.delegate = self
            panel.contentMinSize = NSSize(width: 500, height: 440)
            panel.onEscape = { [weak model] in model?.escape() }
            model.onDismiss = { [weak self] in self?.hidePanel() }
            panel.contentView = NSHostingView(rootView: PanelView(model: model))
            window = panel
        }
        guard let window else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        if atPointer || !window.isVisible || window.screen?.frame.contains(NSEvent.mouseLocation) != true {
            let point = NSEvent.mouseLocation
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main {
                window.setFrame(PanelPlacement.frame(size: window.frame.size, anchor: point, screen: screen.visibleFrame), display: false)
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

/// Handle Escape in this window only. A sheet retains its own native Escape behavior.
final class ConversionWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    var onEscape: (() -> Void)?

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53, attachedSheet == nil,
           event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
            onEscape?()
            return
        }
        super.sendEvent(event)
    }
}
