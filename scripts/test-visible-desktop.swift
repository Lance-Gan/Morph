// Run the fixture-only desktop driver while temporarily uncovering Finder's desktop.
import AppKit
import ApplicationServices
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

    static func bounds(of window: AXUIElement) -> CGRect? {
        var pos: CFTypeRef?, size: CFTypeRef?, origin = CGPoint.zero, extent = CGSize.zero
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &pos) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &size) == .success,
              let pos, let size, CFGetTypeID(pos) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID(),
              AXValueGetValue(pos as! AXValue, .cgPoint, &origin), AXValueGetValue(size as! AXValue, .cgSize, &extent)
        else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    static func writable(_ attribute: String, on window: AXUIElement) -> Bool {
        var flag = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(window, attribute as CFString, &flag) == .success && flag.boolValue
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
        var minimizedFinder: [(id: Int, element: AXUIElement)] = []
        func minimizeCoveringFinderWindows(_ info: [[String: Any]], region: CGRect) {
            guard AXIsProcessTrusted(), let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.processIdentifier else { return }
            let app = AXUIElementCreateApplication(pid)
            var value: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
                  let elements = value as? [AXUIElement] else { return }
            for w in info {
                guard w[kCGWindowOwnerPID as String] as? pid_t == pid, w[kCGWindowLayer as String] as? Int == 0,
                      let id = w[kCGWindowNumber as String] as? Int, let original = windows[id],
                      original.intersects(region), let bounds = w[kCGWindowBounds as String] as? [String: Any],
                      let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary), frame == original else { continue }
                let matching = elements.filter { window in
                    var minimized: CFTypeRef?
                    return Self.bounds(of: window) == original && Self.writable(kAXMinimizedAttribute, on: window) &&
                        AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimized) == .success &&
                        minimized as? Bool == false
                }
                if matching.count == 1, let window = matching.first,
                   AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue) == .success {
                    minimizedFinder.append((id, window))
                    restoredWindows.insert(id)
                }
            }
        }
        var movedMorphWindows: [(id: Int, element: AXUIElement)] = []
        func moveCoveringTestWindows(_ info: [[String: Any]], region: CGRect) {
            guard AXIsProcessTrusted(), let path = ProcessInfo.processInfo.environment["MORPH_EXPECTED_APP"] else { return }
            let expected = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
            let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "app.morph.local")
            guard apps.count == 1, let app = apps.first, app.bundleURL?.resolvingSymlinksInPath().path == expected else { return }
            let command = Process()
            let buffer = Pipe()
            command.executableURL = URL(fileURLWithPath: "/bin/ps")
            command.arguments = ["-ww", "-p", String(app.processIdentifier), "-o", "command="]
            command.standardOutput = buffer
            guard (try? command.run()) != nil else { return }
            let args = String(decoding: buffer.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).split(whereSeparator: { $0.isWhitespace })
            command.waitUntilExit()
            guard command.terminationStatus == 0, args.contains("--morph-ephemeral-workflow") else { return }
            var result: CFTypeRef?
            let target = AXUIElementCreateApplication(app.processIdentifier)
            guard AXUIElementCopyAttributeValue(target, kAXWindowsAttribute as CFString, &result) == .success,
                  let roots = result as? [AXUIElement] else { return }
            var candidates = roots
            for root in roots {
                var children: CFTypeRef?
                if AXUIElementCopyAttributeValue(root, kAXChildrenAttribute as CFString, &children) == .success,
                   let elements = children as? [AXUIElement] {
                    candidates += elements.filter { element in
                        var role: CFTypeRef?
                        return AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role) == .success &&
                            role as? String == kAXSheetRole
                    }
                }
            }
            for w in info where w[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier && w[kCGWindowLayer as String] as? Int == 0 {
                guard let id = w[kCGWindowNumber as String] as? Int, let original = windows[id],
                      let raw = w[kCGWindowBounds as String] as? [String: Any],
                      CGRect(dictionaryRepresentation: raw as CFDictionary) == original, original.intersects(region) else { continue }
                var matched: [AXUIElement] = []
                for element in candidates {
                    guard Self.bounds(of: element) == original, Self.writable(kAXPositionAttribute, on: element) else { continue }
                    if !matched.contains(where: { CFEqual($0, element) }) { matched.append(element) }
                }
                guard matched.count == 1, let window = matched.first else { continue }
                var destination = CGPoint(x: original.minX, y: region.maxY + 8)
                if let position = AXValueCreate(.cgPoint, &destination),
                   AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position) == .success {
                    movedMorphWindows.append((id, window))
                    restoredWindows.insert(id)
                }
            }
        }
        func generatedIconFrame() -> CGRect? {
            if let data = try? Data(contentsOf: harness.appendingPathComponent("fixture-frame")),
               let frame = try? JSONDecoder().decode(CGRect.self, from: data) { return frame }
            guard let staging = try? String(contentsOf: harness.appendingPathComponent("staging"), encoding: .utf8)
                    .trimmingCharacters(in: .whitespacesAndNewlines), !staging.isEmpty,
                  let log = try? String(contentsOf: URL(fileURLWithPath: staging).appendingPathComponent("xcodebuild.log"), encoding: .utf8),
                  let match = log.range(of: #"MORPH_DESKTOP_CHECK frame=\(([-0-9., ]+)\)"#, options: .regularExpression) else { return nil }
            let values = log[match].split(separator: "(").last?.dropLast().split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) } ?? []
            guard values.count == 4 else { return nil }
            return CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
        }
        var didCheckRegion = false
        func uncoverGeneratedIcon() {
            guard unlockedConsole, !didCheckRegion, let icon = generatedIconFrame(),
                  icon.width > 0, icon.height > 0 else { return }
            didCheckRegion = true
            let rect = icon.insetBy(dx: -150, dy: -96).offsetBy(dx: 40, dy: 15)
            let info = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]] ?? []
            var pids = Set<pid_t>()
            for w in info where w[kCGWindowLayer as String] as? Int == 0 {
                guard let d = w[kCGWindowBounds as String] as? [String: Any], let b = CGRect(dictionaryRepresentation: d as CFDictionary),
                      b.intersects(rect), let pid = w[kCGWindowOwnerPID as String] as? pid_t else { continue }
                pids.insert(pid)
            }
            minimizeCoveringFinderWindows(info, region: rect)
            moveCoveringTestWindows(info, region: rect)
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
            try? Data().write(to: harness.appendingPathComponent("uncovered"))
            print("MORPH_DESKTOP_SETUP temporarilyHidden=\(hidden.count) coveringFinderMinimized=\(minimizedFinder.count) testWindowsMoved=\(movedMorphWindows.count) coveredFixtureRegion=true")
        }
        let test = Process()
        let signals = [SIGINT, SIGTERM, SIGHUP].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { if test.isRunning { test.terminate() } }
            source.resume()
            return source
        }
        var restoredLayout = false
        func restore() {
            for item in movedMorphWindows.reversed() {
                if var point = windows[item.id]?.origin, let position = AXValueCreate(.cgPoint, &point) {
                    _ = AXUIElementSetAttributeValue(item.element, kAXPositionAttribute as CFString, position)
                }
            }
            for item in minimizedFinder.reversed() {
                _ = AXUIElementSetAttributeValue(item.element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            }
            for app in hidden.reversed() where !app.isTerminated && app.isHidden { _ = app.unhide() }
            if unlockedConsole, let front, !front.isTerminated { _ = front.activate(options: []) }
            let end = Date().addingTimeInterval(2)
            while Date() < end && (hidden.contains { $0.isHidden && !$0.isTerminated } || (front != nil && front?.isActive != true)) {
                RunLoop.current.run(until: .now.addingTimeInterval(0.1))
            }
            func waitForOriginalFrames(until deadline: Date) {
                repeat {
                    let current = Self.geometry()
                    if restoredWindows.allSatisfy({ current[$0] == windows[$0] }) { break }
                    RunLoop.current.run(until: .now.addingTimeInterval(0.10))
                } while Date() < deadline
            }
            waitForOriginalFrames(until: end)
            let settled = Self.geometry()
            for item in minimizedFinder + movedMorphWindows where settled[item.id] != windows[item.id] {
                guard let original = windows[item.id], settled[item.id] != nil else { continue }
                var size = original.size, origin = original.origin
                if let value = AXValueCreate(.cgSize, &size) {
                    _ = AXUIElementSetAttributeValue(item.element, kAXSizeAttribute as CFString, value)
                }
                if let value = AXValueCreate(.cgPoint, &origin) {
                    _ = AXUIElementSetAttributeValue(item.element, kAXPositionAttribute as CFString, value)
                }
            }
            waitForOriginalFrames(until: Date().addingTimeInterval(2))
            let after = Self.geometry()
            let missing = restoredWindows.filter { after[$0] == nil }.count
            let moved = restoredWindows.filter { after[$0] != nil && windows[$0] != after[$0] }.count
            print("MORPH_DESKTOP_RESTORED unhidden=\(hidden.filter { !$0.isHidden || $0.isTerminated }.count)/\(hidden.count) previousFront=\(front?.isActive == true) missingOriginalWindows=\(missing) changedGeometryOfExistingWindows=\(moved)")
            restoredLayout = missing == 0 && moved == 0 && hidden.allSatisfy { !$0.isHidden || $0.isTerminated }
            for source in signals { source.cancel() }
        }
        var result: Int32 = 1
        do {
            defer { restore() }
            var env = ProcessInfo.processInfo.environment
            env["MORPH_DESKTOP_HARNESS_DIR"] = harness.path
            test.environment = env
            if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--context" {
                test.executableURL = URL(fileURLWithPath: CommandLine.arguments[2])
            } else {
                test.executableURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("scripts/test-finder-drag.sh")
                test.arguments = ["desktop"]
            }
            try test.run()
            while test.isRunning { uncoverGeneratedIcon(); RunLoop.current.run(until: .now.addingTimeInterval(0.10)) }
            result = test.terminationStatus
        }
        exit(restoredLayout ? result : 1)
    }
}
