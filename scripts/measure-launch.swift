// Run on a logged-in Mac with a fresh development copy. Only Morph's window count is reported.
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count == 2 else {
    print("Usage: swift scripts/measure-launch.swift /path/to/Morph.app")
    exit(2)
}
let bundleURL = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
guard Bundle(url: bundleURL)?.bundleIdentifier == "app.morph.local" else { exit(2) }
let existing = NSRunningApplication.runningApplications(withBundleIdentifier: "app.morph.local")
let started = ProcessInfo.processInfo.systemUptime
let configuration = NSWorkspace.OpenConfiguration()
NSWorkspace.shared.openApplication(at: bundleURL, configuration: configuration) { application, error in
    guard let application, application.bundleURL?.resolvingSymlinksInPath().path == bundleURL.resolvingSymlinksInPath().path else {
        print(error?.localizedDescription ?? "Launch Services selected a different copy of Morph.")
        exit(1)
    }
    let pid = application.processIdentifier
    let fresh = !existing.contains { $0.processIdentifier == pid }
    func visibleWindow() -> Bool {
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        return (info as? [[String: Any]] ?? []).contains {
            guard $0[kCGWindowOwnerPID as String] as? Int32 == pid,
                  let rect = $0[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            return (rect["Width"] ?? 0) >= 300 && (rect["Height"] ?? 0) >= 300
        }
    }
    while !visibleWindow() && ProcessInfo.processInfo.systemUptime - started < 8 {
        RunLoop.main.run(until: Date().addingTimeInterval(0.01))
    }
    guard visibleWindow() else { print("No visible Morph panel within eight seconds."); exit(1) }
    let elapsed = (ProcessInfo.processInfo.systemUptime - started) * 1000
    print(String(format: "%@ to visible Morph window: %.1f ms; PID %d", fresh ? "Process launch" : "Reopen", elapsed, pid))
    let stats = Process()
    stats.executableURL = URL(fileURLWithPath: "/bin/ps")
    stats.arguments = ["-p", String(pid), "-o", "rss=RSS_KiB,%cpu=CPU_percent"]
    try? stats.run()
    stats.waitUntilExit()
    exit(stats.terminationStatus)
}
RunLoop.main.run()
