import AppKit
import SwiftUI

@main
enum MorphApp {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: NSWindow?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let application = NSMenuItem()
        menu.addItem(application)
        let commands = NSMenu()
        application.submenu = commands
        commands.addItem(withTitle: "显示 Morph", action: #selector(showPanel), keyEquivalent: "0").target = self
        commands.addItem(.separator())
        commands.addItem(withTitle: "退出 Morph", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        NSApp.mainMenu = menu

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "square.2.layers.3d", accessibilityDescription: "打开 Morph")
        item.button?.toolTip = "Morph · 文件转换"
        item.button?.target = self
        item.button?.action = #selector(showPanel)
        statusItem = item
        showPanel()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    @objc func showPanel() {
        if window == nil {
            let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 510, height: 430),
                                 styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                 backing: .buffered, defer: false)
            panel.title = "Morph"
            panel.isReleasedWhenClosed = false
            panel.contentView = NSHostingView(rootView: Text("Morph · 本地文件转换").padding())
            window = panel
        }
        guard let window else { return }
        if !window.isVisible {
            let point = NSEvent.mouseLocation
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main {
                window.setFrame(PanelPlacement.frame(size: window.frame.size, anchor: point, screen: screen.visibleFrame), display: false)
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
