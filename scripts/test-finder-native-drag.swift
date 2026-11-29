// Run through test-finder-drag.sh native-film on a normally unlocked macOS console.
// The source is a real Finder drag. All fixture paths belong to this invocation.
import AppKit
import CryptoKit
import ImageIO

@main @MainActor enum FinderDragFieldCheck {
    static func petalWitness(pid: pid_t, caseName: String) -> Bool {
        let exact = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(exact, 0.6)
        let expected = [
            "Convert to JPEG": "Save a compressed JPEG with a white background. Release here to convert.",
            "Convert to PNG": "Save a lossless PNG. Release here to convert.",
            "Convert to PDF": "Create a single-page PDF for each image. Release here to convert."
        ]
        var captured = [String: String]()
        let ready = wait(
            2,
            for: {
                guard let windows = attribute(exact, kAXWindowsAttribute) as? [AXUIElement] else {
                    return false
                }
                for window in windows {
                    var size = CGSize.zero
                    if let value = attribute(window, kAXSizeAttribute),
                        CFGetTypeID(value) == AXValueGetTypeID()
                    {
                        _ = AXValueGetValue(value as! AXValue, .cgSize, &size)
                    }
                    guard
                        attribute(window, kAXTitleAttribute) as? String == "Morph File Actions"
                            || (abs(size.width - 360) < 1 && abs(size.height - 320) < 1)
                    else { continue }
                    var pending = [window]
                    var visited = Set<AXUIElement>()
                    while let item = pending.popLast(), visited.count < 130 {
                        guard visited.insert(item).inserted else { continue }
                        let names = [kAXTitleAttribute, kAXValueAttribute, kAXDescriptionAttribute].compactMap {
                            attribute(item, $0) as? String
                        }
                        if let name = names.first(where: { expected[$0] != nil }) {
                            var help: CFTypeRef?
                            let result = AXUIElementCopyAttributeValue(item, kAXHelpAttribute as CFString, &help)
                            let hint = help as? String ?? "<absent AX error " + String(result.rawValue) + ">"
                            if hint.utf8.count <= 200, !hint.contains("/"), !hint.contains("\n") {
                                captured[name] = hint.isEmpty ? "<empty>" : hint
                            }
                        }
                        pending += attribute(item, kAXChildrenAttribute) as? [AXUIElement] ?? []
                    }
                }
                return captured == expected
            })
        for (name, hint) in captured.sorted(by: { $0.key < $1.key }) {
            print("MORPH_NATIVE_AX", caseName, name, "->", hint)
        }
        print("MORPH_NATIVE_AX inspected", captured.count, "expected", expected.count)
        let verified = ready && captured == expected
        print("MORPH_DRAG_ACCESSIBILITY", verified ? "VERIFIED" : "UNVERIFIED")
        return verified
    }

    static func attribute(_ node: AXUIElement, _ key: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(node, key as CFString, &v) == .success ? v : nil
    }
    static func wait(_ seconds: Double, for predicate: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while !predicate(), NativeDragTarget.unlocked(), Date() < end {
            RunLoop.current.run(until: .now.addingTimeInterval(0.1))
        }
        return predicate()
    }
    static func findSource(_ fixtureWindow: AXUIElement, _ wanted: URL) -> CGRect? {
        var queue = [fixtureWindow]
        var seen = Set<AXUIElement>()
        while let el = queue.popLast(), seen.count < 450 {
            guard seen.insert(el).inserted else { continue }
            let role = attribute(el, kAXRoleAttribute) as? String
            if role == "AXImage", let u = attribute(el, kAXURLAttribute) as? URL,
                u.resolvingSymlinksInPath().path == wanted.resolvingSymlinksInPath().path,
                let p = attribute(el, kAXPositionAttribute), let z = attribute(el, kAXSizeAttribute),
                CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(z) == AXValueGetTypeID()
            {
                var point = CGPoint.zero
                var size = CGSize.zero
                if AXValueGetValue(p as! AXValue, .cgPoint, &point),
                    AXValueGetValue(z as! AXValue, .cgSize, &size), size.width > 20, size.height > 20
                {
                    return CGRect(origin: point, size: size)
                }
            }
            if role != "AXOutline" && role != "AXToolbar" {
                queue += attribute(el, kAXChildrenAttribute) as? [AXUIElement] ?? []
            }
        }
        return nil
    }
    static func run() async throws {
        let env = ProcessInfo.processInfo.environment
        guard CommandLine.arguments.count == 2, let mode = CommandLine.arguments.last,
            ["run", "dwell", "cancel", "source-access"].contains(mode),
            let expected = env["MORPH_EXPECTED_APP"], let recorderPath = env["MORPH_FINDER_RECORDER"],
            AXIsProcessTrusted(), NativeDragTarget.unlocked(), CGPreflightPostEventAccess(),
            CGPreflightScreenCaptureAccess(),
            let finder = NSRunningApplication.runningApplications(
                withBundleIdentifier: "com.apple.finder"
            ).first
        else { exit(77) }
        let copies = NSRunningApplication.runningApplications(withBundleIdentifier: "app.morph.local")
        guard copies.count == 1, let app = copies.first,
            app.bundleURL?.resolvingSymlinksInPath().path
                == URL(fileURLWithPath: expected).resolvingSymlinksInPath().path
        else { exit(77) }
        let executable = URL(fileURLWithPath: expected).appendingPathComponent("Contents/MacOS/Morph")
        if let pinnedHash = env["MORPH_EXPECTED_EXE_SHA"] {
            let digest = SHA256.hash(data: try Data(contentsOf: executable)).map {
                String(format: "%02x", $0)
            }.joined()
            guard digest == pinnedHash else {
                throw NativeDragError("The installed binary differs from the requested hash.")
            }
        }
        let query = Process()
        let command = Pipe()
        query.executableURL = URL(fileURLWithPath: "/bin/ps")
        query.arguments = ["-ww", "-p", String(app.processIdentifier), "-o", "command="]
        query.standardOutput = command
        try query.run()
        query.waitUntilExit()
        let arguments = String(
            decoding: command.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self
        ).split(whereSeparator: { $0.isWhitespace })
        guard arguments.contains("--morph-ephemeral-workflow") else {
            throw NativeDragError("Expected the isolated acceptance instance.")
        }
        let token = String(UUID().uuidString.prefix(8))
        let fileManager = FileManager.default
        let staging = fileManager.temporaryDirectory.appendingPathComponent(
            "Morph-Finder-QA." + String(UUID().uuidString.prefix(8)))
        let folder = staging.appendingPathComponent("Morph Ring QA " + token)
        try fileManager.createDirectory(
            at: staging, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: false)
        let input = folder.appendingPathComponent("Morph test " + token + ".heic")
        let output = input.deletingPathExtension().appendingPathExtension("png")
        let sourceBytes = try Data(
            contentsOf: URL(fileURLWithPath: "tests/fixtures/red-white-64x32.heic"))
        try sourceBytes.write(to: input, options: .withoutOverwriting)
        print("Synthetic fixture and original capture:", staging.path)
        let prior = NSWorkspace.shared.frontmostApplication
        let cleanup = FinderFixtureWindows([input], expected: sourceBytes)
        defer {
            cleanup?.finish()
            if let prior, !prior.isHidden, !prior.isTerminated, finder.isActive, prior != finder {
                _ = prior.activate(options: [])
            }
        }
        NSWorkspace.shared.activateFileViewerSelecting([input])
        let finderAccessibility = AXUIElementCreateApplication(finder.processIdentifier)
        AXUIElementSetMessagingTimeout(finderAccessibility, 0.6)
        var exact: AXUIElement?
        var rect: CGRect?
        var sawTitle = false
        for index in 0..<45 where rect == nil {
            guard NativeDragTarget.unlocked() else { exit(77) }
            let windows = attribute(finderAccessibility, kAXWindowsAttribute) as? [AXUIElement] ?? []
            if let fixtureWindow = windows.first(where: {
                attribute($0, kAXTitleAttribute) as? String == folder.lastPathComponent
            }) {
                sawTitle = true
                if let candidate = findSource(fixtureWindow, input) {
                    exact = fixtureWindow
                    rect = candidate
                }
            }
            if index == 14 && !sawTitle { _ = NSWorkspace.shared.open(folder) }
            if rect == nil { try await Task.sleep(for: .milliseconds(150)) }
        }
        print(
            "MORPH_NATIVE_FIELD matchedFolder", sawTitle, "matchedSource", rect != nil, "finderActive",
            finder.isActive)
        guard let fixtureWindow = exact, let originalRect = rect else {
            throw NativeDragError("No Finder AX window with the exact generated URL; no pointer events.")
        }
        if !finder.isActive { _ = finder.activate(options: []) }
        _ = AXUIElementPerformAction(fixtureWindow, kAXRaiseAction as CFString)
        try await Task.sleep(for: .milliseconds(300))
        let visibleDeadline = ContinuousClock.now + .seconds(4)
        var visible = NativeDragTarget.window(pid: finder.processIdentifier, name: folder.lastPathComponent)
        while visible == nil, NativeDragTarget.unlocked(), finder.isActive, ContinuousClock.now < visibleDeadline {
            try await Task.sleep(for: .milliseconds(90))
            visible = NativeDragTarget.window(pid: finder.processIdentifier, name: folder.lastPathComponent)
        }
        guard let fixtureFrame = visible else { throw NativeDragError("The generated Finder window is not on screen.") }
        guard finder.isActive else { throw NativeDragError("Finder lost foreground before the drag.") }
        guard !CGEventSource.buttonState(.combinedSessionState, button: .left) else { throw NativeDragError("The left pointer button is in use.") }
        guard let eventSource = CGEventSource(stateID: .combinedSessionState) else { throw NativeDragError("The event source is unavailable.") }
        let safe = fixtureFrame.insetBy(dx: 12, dy: 38)
        var point = CGPoint(x: originalRect.midX, y: originalRect.midY)
        var held = false
        guard
            NativeDragTarget.ownsPoint(
                point, pid: finder.processIdentifier, name: folder.lastPathComponent, expectedWindow: fixtureWindow),
            safe.contains(point)
        else { throw NativeDragError("Verified generated icon obscured; no drag.") }
        let priorPointer = CGEvent(source: nil)?.location
        func releaseAfterFailure() {
            guard held else { return }
            held = false
            guard NativeDragTarget.unlocked(), !finder.isTerminated,
                let rawFocus = attribute(finderAccessibility, kAXFocusedWindowAttribute),
                CFGetTypeID(rawFocus) == AXUIElementGetTypeID(), CFEqual(rawFocus, fixtureWindow),
                (try? Data(contentsOf: input)) == sourceBytes, let icon = findSource(fixtureWindow, input)
            else {
                print("MORPH_NATIVE_FIELD lost the verified drag source; no release posted")
                return
            }
            for down in [true, false] {
                CGEvent(keyboardEventSource: eventSource, virtualKey: 53, keyDown: down)?.postToPid(
                    finder.processIdentifier)
            }
            let safeRelease = CGPoint(x: icon.midX, y: icon.midY)
            guard wait(0.6, for: {
                NativeDragTarget.ownsPoint(
                    safeRelease, pid: finder.processIdentifier, name: folder.lastPathComponent,
                    expectedWindow: fixtureWindow)
            }), NativeDragTarget.unlocked() else {
                print("MORPH_NATIVE_FIELD cancelled at source; no trusted release target")
                return
            }
            CGEvent(
                mouseEventSource: eventSource, mouseType: .leftMouseUp, mouseCursorPosition: safeRelease,
                mouseButton: .left)?.postToPid(finder.processIdentifier)
        }
        defer {
            releaseAfterFailure()
            if NativeDragTarget.unlocked(), let priorPointer { CGWarpMouseCursorPosition(priorPointer) }
        }
        func send(_ type: CGEventType, _ to: CGPoint, _ flags: CGEventFlags) throws {
            guard NativeDragTarget.unlocked(), finder.isActive, safe.contains(to),
                let event = CGEvent(
                    mouseEventSource: eventSource, mouseType: type, mouseCursorPosition: to,
                    mouseButton: .left)
            else { throw NativeDragError("Generated pointer trajectory lost source focus or bounds.") }
            event.flags = flags
            event.post(tap: .cghidEventTap)
            point = to
        }
        func move(_ to: CGPoint, _ flags: CGEventFlags, _ steps: Int) async throws {
            let start = point
            for i in 1...steps {
                let t = CGFloat(i) / CGFloat(steps)
                try send(
                    .leftMouseDragged,
                    CGPoint(x: start.x + t * (to.x - start.x), y: start.y + t * (to.y - start.y)), flags)
                try await Task.sleep(for: .milliseconds(19))
            }
        }
        let center = CGPoint(
            x: fixtureFrame.minX + fixtureFrame.width * 0.56,
            y: fixtureFrame.minY + fixtureFrame.height * 0.52)
        guard
            NativeDragTarget.ownsPoint(
                center, pid: finder.processIdentifier, name: folder.lastPathComponent, expectedWindow: fixtureWindow)
        else { throw NativeDragError("Generated Finder center was obscured.") }
        // Move only this invocation's verified icon to the middle of its folder so all
        // petals fit inside the recorder's sidebar-free crop. This drag has no modifier.
        if hypot(center.x - point.x, center.y - point.y) > 75 {
            try send(.mouseMoved, point, [])
            guard findSource(fixtureWindow, input)?.contains(point) == true,
                NativeDragTarget.ownsPoint(
                    point, pid: finder.processIdentifier, name: folder.lastPathComponent, expectedWindow: fixtureWindow)
            else { throw NativeDragError("Generated Finder icon was covered before repositioning.") }
            try send(.leftMouseDown, point, [])
            held = true
            try await Task.sleep(for: .milliseconds(90))
            try await move(center, [], 13)
            guard
                NativeDragTarget.ownsPoint(
                    center, pid: finder.processIdentifier, name: folder.lastPathComponent, expectedWindow: fixtureWindow
                )
            else { throw NativeDragError("Another window covers the generated folder; cancelling the drag.") }
            try send(.leftMouseUp, center, [])
            held = false
            try await Task.sleep(for: .milliseconds(350))
            guard let updated = findSource(fixtureWindow, input) else {
                throw NativeDragError("Cannot reacquire exact generated icon.")
            }
            point = CGPoint(x: updated.midX, y: updated.midY)
        }
        guard
            NativeDragTarget.ownsPoint(
                point, pid: finder.processIdentifier, name: folder.lastPathComponent, expectedWindow: fixtureWindow)
        else { throw NativeDragError("Generated icon not directly hittable.") }
        let movie = staging.appendingPathComponent("finder-drag-" + token + ".mp4")
        let record = Process()
        record.executableURL = URL(fileURLWithPath: recorderPath)
        record.arguments = [folder.lastPathComponent, movie.path, "32", "--require-film"]
        try record.run()
        var stopped = false
        defer {
            releaseAfterFailure()
            if !stopped {
                try? Data().write(to: movie.appendingPathExtension("stop"))
                if record.isRunning { record.waitUntilExit() }
            }
        }
        guard
            wait(5, for: { fileManager.fileExists(atPath: movie.appendingPathExtension("ready").path) })
        else { throw NativeDragError("The fixture-only recorder did not become ready.") }
        try await Task.sleep(for: .milliseconds(400))
        func dragFromFinder(checkDeniedAccess: Bool) async throws -> Bool {
            guard let icon = findSource(fixtureWindow, input) else { throw NativeDragError("The generated Finder icon disappeared.") }
            let start = CGPoint(x: icon.midX, y: icon.midY)
            let flags: CGEventFlags = mode == "dwell" ? [] : [.maskShift]
            try send(.mouseMoved, start, flags)
            guard findSource(fixtureWindow, input)?.contains(start) == true,
                NativeDragTarget.ownsPoint(
                    start, pid: finder.processIdentifier, name: folder.lastPathComponent, expectedWindow: fixtureWindow)
            else { throw NativeDragError("Generated Finder icon was covered before the drag.") }
            try send(.leftMouseDown, start, flags)
            held = true
            try await Task.sleep(for: .milliseconds(150))
            try await move(CGPoint(x: start.x + 22, y: start.y + 8), flags, 10)
            // Keep the native drag active within the configured four-point motion tolerance.
            if mode == "dwell" {
                for i in 0..<16 {
                    try send(.leftMouseDragged, CGPoint(x: start.x + 23 + CGFloat(i % 2), y: start.y + 9), [])
                    try await Task.sleep(for: .milliseconds(75))
                }
            }
            let (ring, png, ringNumber) = try await NativeDragTarget.aim(pid: app.processIdentifier)
            let dragHintsVerified = petalWitness(pid: app.processIdentifier, caseName: "release")
            try await Task.sleep(for: .milliseconds(350))
            let target = mode == "cancel" ? CGPoint(x: ring.midX, y: ring.midY - 7) : png
            guard safe.contains(target) else {
                throw NativeDragError("Actual target outside generated Finder surface.")
            }
            try await move(target, flags, 16)
            try await Task.sleep(for: .milliseconds(350))
            try send(.leftMouseDragged, target, flags)
            try await Task.sleep(for: .milliseconds(220))
            guard finder.isActive,
                NativeDragTarget.window(pid: app.processIdentifier, name: "Morph File Actions") == ring,
                NativeDragTarget.ownsPoint(
                    target, pid: app.processIdentifier, name: "Morph File Actions", expectedNumber: ringNumber),
                ring.contains(target),
                NativeDragTarget.window(pid: finder.processIdentifier, name: folder.lastPathComponent)
                    == fixtureFrame
            else { throw NativeDragError("Ring disappeared before confirmed drop.") }
            func drop() throws {
                try send(.leftMouseUp, target, flags)
                held = false
            }
            if checkDeniedAccess {
                try await verifyDeniedRead(input: input, bytes: sourceBytes, output: output, app: app, finder: finder,
                                           ring: ringNumber, capture: staging.appendingPathComponent("input-read-warning.png"), drop: drop)
            } else { try drop() }
            return dragHintsVerified
        }
        if mode == "source-access" {
            guard try await dragFromFinder(checkDeniedAccess: true), wait(9, for: {
                NativeDragTarget.window(pid: app.processIdentifier, name: "Morph File Actions") == nil
            }), finder.isActive, NativeDragTarget.window(pid: app.processIdentifier, name: "Morph") == nil else {
                throw NativeDragError("The warning or the foreground changed before the second drag.")
            }
        }
        let dragHintsVerified = try await dragFromFinder(checkDeniedAccess: false)
        if mode == "cancel" {
            try await Task.sleep(for: .milliseconds(1400))
            let visible = try fileManager.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            guard visible.count == 1, visible[0].lastPathComponent == input.lastPathComponent,
                NativeDragTarget.window(pid: app.processIdentifier, name: "Morph File Actions") == nil
            else { throw NativeDragError("Center release did not cancel.") }
            print("MORPH_QA_CANCEL observedRing=true originalOnly=true finderRetained=true")
        } else {
            guard wait(8, for: { fileManager.fileExists(atPath: output.path) }),
                let src = CGImageSourceCreateWithURL(output as CFURL, nil),
                CGImageSourceGetType(src) as String? == "public.png",
                let im = CGImageSourceCreateImageAtIndex(
                    src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary), im.width == 64,
                im.height == 32
            else { throw NativeDragError("Generated PNG absent or undecodable.") }
            try await Task.sleep(for: .seconds(2))
        }
        guard finder.isActive, try Data(contentsOf: input) == sourceBytes else {
            throw NativeDragError("Original bytes or Finder focus changed.")
        }
        try Data().write(to: movie.appendingPathExtension("stop"))
        record.waitUntilExit()
        stopped = true
        guard record.terminationStatus == 0 else {
            throw NativeDragError("Film failed independent petal recognition.")
        }
        guard dragHintsVerified else {
            throw NativeDragError(
                "Conversion or cancel completed, but the drag-specific accessibility hints were unverified.")
        }
        print("MORPH_NATIVE_FIELD passed", mode, token, "finderRetained=true originalUnchanged=true")
        print("Review local Finder film:", movie.path)
    }
    // The caller created this one fixture in its private temporary directory and
    // already saw the PNG petal. Change only this inode between inspection and drop.
    static func verifyDeniedRead(input: URL, bytes: Data, output: URL, app: NSRunningApplication,
                                 finder: NSRunningApplication, ring: CGWindowID, capture: URL,
                                 drop: () throws -> Void) async throws {
        let fd = open(input.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw NativeDragError("The generated file could not be opened.") }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var original = stat()
        guard fstat(fd, &original) == 0, original.st_uid == getuid(), original.st_nlink == 1,
              original.st_mode & S_IFMT == S_IFREG, try handle.readToEnd() == bytes else {
            throw NativeDragError("Generated source identity or bytes changed.")
        }
        let mode = original.st_mode & 0o7777
        guard fchmod(fd, 0) == 0 else { throw NativeDragError("Could not create the read-denied fixture.") }
        defer { _ = fchmod(fd, mode) }
        try drop()
        try await NativeDragTarget.captureWarning(app: app, sender: finder, ring: ring,
            terms: ["Read access denied", "Sharing", "Permissions", "Get Info", input.lastPathComponent], to: capture)
        var current = stat()
        guard finder.isActive, NativeDragTarget.window(pid: app.processIdentifier, name: "Morph") == nil,
              !FileManager.default.fileExists(atPath: output.path), fchmod(fd, mode) == 0,
              lstat(input.path, &current) == 0, current.st_dev == original.st_dev, current.st_ino == original.st_ino,
              current.st_mode == original.st_mode, try Data(contentsOf: input) == bytes else {
            throw NativeDragError("Source read-access recovery, focus or output did not match.")
        }
        print("MORPH_FINDER_READ_DENIED warningRead=true workbenchClosed=true originalRestored=true outputAbsent=true")
    }

    static func main() async {
        do { try await run() } catch {
            print("MORPH_NATIVE_FIELD", error.localizedDescription)
            exit(1)
        }
    }
}
