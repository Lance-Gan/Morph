import AppKit
import SwiftUI

@main
enum MorphApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate(model: PanelModel(storeURL: WorkflowStore.applicationURL))
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model: PanelModel
    private var terminating = false
    init(model: PanelModel = PanelModel()) {
        self.model = model
        super.init()
    }

    private var window: NSWindow?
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
        showPanel()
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

    @objc private func hidePanel() { window?.orderOut(nil) }

    @objc private func chooseFiles() {
        showPanel()
        model.chooseFiles()
    }

    @objc func showPanel() { presentPanel(atPointer: false) }

    private func presentPanel(atPointer: Bool) {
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
            model.onDismiss = { [weak panel] in panel?.orderOut(nil) }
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
