// Run the fixture-only desktop driver while temporarily uncovering Finder's desktop.
import AppKit
import Darwin

@main struct DesktopRun {
    static var unlockedConsole: Bool {
        let state = CGSessionCopyCurrentDictionary() as? [String: Any]
        return state?[kCGSessionOnConsoleKey as String] as? Bool == true && state?["CGSSessionScreenIsLocked"] as? Bool != true
    }

    static func geometry() -> [Int: CGRect] {
        let info = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]] ?? []
        var result: [Int: CGRect] = [:]
        for w in info {
            guard (w[kCGWindowLayer as String] as? Int) == 0,
                  let id = w[kCGWindowNumber as String] as? Int,
                  let d = w[kCGWindowBounds as String] as? [String: Any], let r = CGRect(dictionaryRepresentation: d as CFDictionary)
            else { continue }
            result[id] = r
        }
        return result
    }

    @MainActor static func main() throws {
        guard unlockedConsole else {
            print("MORPH_DESKTOP_SKIP console unavailable or locked; no test actions issued")
            exit(77)
        }
        if CommandLine.arguments.dropFirst() == ["--check-session"] {
            print("MORPH_DESKTOP_READY unlocked console")
            return
        }
        let front = NSWorkspace.shared.frontmostApplication
        let windows = geometry()
        let harness = FileManager.default.temporaryDirectory.appendingPathComponent("Morph-Desktop-QA-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: harness, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: harness) }
        var hidden: [NSRunningApplication] = []
        var restoredWindows: Set<Int> = []
        var didCheckRegion = false
        func uncoverGeneratedIcon() {
            guard unlockedConsole, !didCheckRegion,
                  let staging = try? String(contentsOf: harness.appendingPathComponent("staging"), encoding: .utf8)
                    .trimmingCharacters(in: .whitespacesAndNewlines), !staging.isEmpty,
                  let log = try? String(contentsOf: URL(fileURLWithPath: staging).appendingPathComponent("xcodebuild.log"), encoding: .utf8),
                  let match = log.range(of: #"MORPH_DESKTOP_CHECK frame=\(([-0-9., ]+)\)"#, options: .regularExpression) else { return }
            let values = log[match].split(separator: "(").last?.dropLast().split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) } ?? []
            guard values.count == 4, values[2] > 0, values[3] > 0 else { return }
            didCheckRegion = true
            let icon = CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
            let rect = icon.insetBy(dx: -150, dy: -96).offsetBy(dx: 40, dy: 15)
            let info = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]] ?? []
            var pids = Set<pid_t>()
            for w in info where w[kCGWindowLayer as String] as? Int == 0 {
                guard let d = w[kCGWindowBounds as String] as? [String: Any], let b = CGRect(dictionaryRepresentation: d as CFDictionary),
                      b.intersects(rect), let pid = w[kCGWindowOwnerPID as String] as? pid_t else { continue }
                pids.insert(pid)
            }
            for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular &&
                    pids.contains(app.processIdentifier) && !app.isHidden && !app.isTerminated &&
                    app.bundleIdentifier != "com.apple.finder" && app.bundleIdentifier != "app.morph.local" {
                if app.hide() {
                    hidden.append(app)
                    for w in info where w[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier {
                        if let id = w[kCGWindowNumber as String] as? Int, windows[id] != nil { restoredWindows.insert(id) }
                    }
                }
            }
            print("MORPH_DESKTOP_SETUP temporarilyHidden=\(hidden.count) coveredFixtureRegion=true")
        }
        let test = Process()
        let signals = [SIGINT, SIGTERM, SIGHUP].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { if test.isRunning { test.terminate() } }
            source.resume()
            return source
        }
        func restore() {
            for app in hidden.reversed() where !app.isTerminated && app.isHidden { _ = app.unhide() }
            if unlockedConsole, let front, !front.isTerminated { _ = front.activate(options: []) }
            let end = Date().addingTimeInterval(2)
            while Date() < end && (hidden.contains { $0.isHidden && !$0.isTerminated } || (front != nil && front?.isActive != true)) {
                RunLoop.current.run(until: .now.addingTimeInterval(0.1))
            }
            while Date() < end && !restoredWindows.isSubset(of: Set(Self.geometry().keys)) {
                RunLoop.current.run(until: .now.addingTimeInterval(0.1))
            }
            let after = Self.geometry()
            let missing = restoredWindows.filter { after[$0] == nil }.count
            let moved = restoredWindows.filter { after[$0] != nil && windows[$0] != after[$0] }.count
            print("MORPH_DESKTOP_RESTORED unhidden=\(hidden.filter { !$0.isHidden || $0.isTerminated }.count)/\(hidden.count) previousFront=\(front?.isActive == true) missingOriginalWindows=\(missing) changedGeometryOfExistingWindows=\(moved)")
            for source in signals { source.cancel() }
        }
        var result: Int32 = 1
        do {
            defer { restore() }
            var env = ProcessInfo.processInfo.environment
            env["MORPH_DESKTOP_HARNESS_DIR"] = harness.path
            test.environment = env
            test.executableURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("scripts/test-finder-drag.sh")
            test.arguments = ["desktop"]
            try test.run()
            while test.isRunning { uncoverGeneratedIcon(); RunLoop.current.run(until: .now.addingTimeInterval(0.10)) }
            result = test.terminationStatus
        }
        exit(result)
    }
}
