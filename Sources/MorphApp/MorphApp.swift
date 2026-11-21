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
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        showPanel()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        receive(urls)
    }

    @objc func transformFiles(_ pasteboard: NSPasteboard, userData: String?,
                              error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        var urls = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        if urls.isEmpty, let paths = pasteboard.propertyList(forType: .init("NSFilenamesPboardType")) as? [String] {
            urls = paths.filter { $0.hasPrefix("/") }.map { URL(fileURLWithPath: $0) }
        }
        guard !urls.isEmpty, urls.allSatisfy(\.isFileURL) else {
            error.pointee = "Morph 需要 Finder 中选定的本机文件。"
            return
        }
        receive(urls)
    }

    private func receive(_ urls: [URL]) {
        showPanel()
        guard !urls.isEmpty, urls.allSatisfy(\.isFileURL) else {
            let alert = NSAlert()
            alert.messageText = "请选择本机文件"
            if let window { alert.beginSheetModal(for: window) }
            return
        }
        window?.contentView = NSHostingView(rootView: VStack {
            Text("已收到 \(urls.count) 个文件")
            Text(urls.map(\.lastPathComponent).joined(separator: "、"))
        }.padding())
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
