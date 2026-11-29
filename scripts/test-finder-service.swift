// User-session acceptance for the installed Service. Run only on an unlocked Mac.
// Uses an isolated generated Finder folder and the operator's existing access.
import AppKit
import ApplicationServices
import ImageIO
import Carbon
import ScreenCaptureKit
import Vision

@main enum FinderServiceCheck {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
        init(_ message: String) { self.message = message }
    }

    static func unlocked() -> Bool {
        let state = CGSessionCopyCurrentDictionary() as? [String: Any]
        return state?[kCGSessionOnConsoleKey as String] as? Bool == true && state?["CGSSessionScreenIsLocked"] as? Bool != true
    }

    static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &result) == .success else { return nil }
        return result
    }

    static func containsSelection(_ element: AXUIElement, name: String, depth: Int = 0) -> Bool {
        guard depth < 18 else { return false }
        if let selected = attribute(element, kAXSelectedChildrenAttribute) as? [AXUIElement], selected.count == 1,
           named(selected[0], name: name) { return true }
        if attribute(element, kAXSelectedAttribute) as? Bool == true && named(element, name: name) { return true }
        // Skip the Finder sidebar and toolbar. Only the generated folder's content is relevant.
        let role = attribute(element, kAXRoleAttribute) as? String
        if role == "AXToolbar" || attribute(element, kAXIdentifierAttribute) as? String == "Sidebar" { return false }
        let children = attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
        return children.contains { containsSelection($0, name: name, depth: depth + 1) }
    }

    static func named(_ element: AXUIElement, name: String) -> Bool {
        let names = [name, (name as NSString).deletingPathExtension]
        for key in [kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute] {
            if let value = attribute(element, key) as? String, names.contains(value) { return true }
        }
        return (attribute(element, kAXURLAttribute) as? URL)?.lastPathComponent == name
    }

    static func wait(_ seconds: Double, for predicate: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if predicate() { return true }
            if !unlocked() { return false }
            RunLoop.current.run(until: Date().addingTimeInterval(0.08))
        }
        return predicate()
    }

    static func key(_ code: CGKeyCode, flags: CGEventFlags = []) throws {
        guard unlocked(), NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder",
              let down = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: false) else {
            throw Failure("Finder lost focus before key input.")
        }
        down.flags = flags
        up.flags = flags
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    static func ring(_ pid: pid_t) -> Bool {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]] ?? []
        return windows.contains {
            guard $0[kCGWindowOwnerPID as String] as? pid_t == pid, $0[kCGWindowName as String] as? String == "Morph File Actions",
                  let bounds = $0[kCGWindowBounds as String] as? [String: Any],
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return false }
            return abs(frame.width - 360) < 1 && abs(frame.height - 320) < 1
        }
    }

    /// A key-focus regression can leave both the digit and Escape with Finder.
    /// Click the tested ring's Cancel center only when WindowServer confirms that
    /// this exact window owns that point. No foreign window receives this repair.
    @MainActor static func cancelRingWithMouse(pid: pid_t) -> Bool {
        guard unlocked(), NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder",
              let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]],
              let w = windows.first(where: { $0[kCGWindowOwnerPID as String] as? pid_t == pid && $0[kCGWindowName as String] as? String == "Morph File Actions" }),
              let id = w[kCGWindowNumber as String] as? Int,
              let bounds = w[kCGWindowBounds as String] as? [String: Any], let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary),
              abs(frame.width - 360) < 1, abs(frame.height - 320) < 1, let top = NSScreen.screens.first?.frame.maxY else { return false }
        let point = CGPoint(x: frame.midX, y: frame.midY - 7)
        guard NSWindow.windowNumber(at: CGPoint(x: point.x, y: top - point.y), belowWindowWithWindowNumber: 0) == id else { return false }
        let previous = CGEvent(source: nil)?.location
        for type in [CGEventType.leftMouseDown, .leftMouseUp] {
            guard let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left) else { return false }
            event.flags = []
            event.post(tap: .cghidEventTap)
        }
        let hidden = wait(1.5) { !ring(pid) }
        if let previous, unlocked() { CGWarpMouseCursorPosition(previous) }
        return hidden
    }

    static func inspectorVisible(_ pid: pid_t) -> Bool {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]] ?? []
        return windows.contains {
            $0[kCGWindowOwnerPID as String] as? pid_t == pid && $0[kCGWindowName as String] as? String == "Morph File Options"
        }
    }

    /// Resolve the actual characters on the current hardware keyboard layout.
    static func keyCode(for character: String) throws -> CGKeyCode {
        let source = TISCopyCurrentKeyboardLayoutInputSource().takeRetainedValue()
        guard let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            throw Failure("No printable keyboard layout is available.")
        }
        let bytes = CFDataGetBytePtr(Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue())!
        return try bytes.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { layout in
            for code in UInt16(0)..<50 {
                var dead: UInt32 = 0, length = 0
                var buffer = [UniChar](repeating: 0, count: 8)
                let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), 0,
                    UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask),
                    &dead, buffer.count, &length, &buffer)
                if status == noErr, String(utf16CodeUnits: buffer, count: length) == character { return code }
            }
            throw Failure("The current layout has no unmodified key for \(character).")
        }
    }

    @available(macOS 14.0, *)
    static func displayedShortcut(pid: pid_t, advanced: Bool) async throws -> String {
        let deadline = ContinuousClock.now + .seconds(5)
        repeat {
            guard unlocked(), ring(pid) else { throw Failure("The tested ring disappeared before its action was ready.") }
            let inventory = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            guard let window = inventory.windows.first(where: {
                $0.owningApplication?.processID == pid && $0.title == "Morph File Actions" &&
                    abs($0.frame.width - 360) < 1 && abs($0.frame.height - 320) < 1
            }) else { try await Task.sleep(for: .milliseconds(100)); continue }
            let config = SCStreamConfiguration()
            config.width = 720; config.height = 640; config.showsCursor = false
            let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config)
            let request = VNRecognizeTextRequest()
            request.usesLanguageCorrection = false
            request.recognitionLevel = .accurate
            try VNImageRequestHandler(cgImage: image).perform([request])
            let words = (request.results ?? []).compactMap { observation -> (String, CGRect)? in
                guard let word = observation.topCandidates(1).first?.string else { return nil }
                return (word, observation.boundingBox)
            }
            // The keyboard ring exposes a format list and Advanced in its footer.
            if words.contains(where: { $0.0.contains("Advanced") && $0.1.midY < 0.22 }),
               let png = words.first(where: { $0.0 == "PNG" }) {
                if advanced { return "," }
                let labels = words.filter { word, box in
                    ["1", "2", "3"].contains(word) && box.midX > png.1.midX &&
                        box.midX - png.1.midX < 0.19 && abs(box.midY - png.1.midY) < 0.08
                }
                if labels.count == 1 { return labels[0].0 }
            }
            try await Task.sleep(for: .milliseconds(100))
        } while ContinuousClock.now < deadline
        throw Failure("The focused installation's ring did not show the requested action and shortcut.")
    }

    @MainActor static func run() async throws {
        guard unlocked(), AXIsProcessTrusted(), CGPreflightPostEventAccess(), CGPreflightScreenCaptureAccess() else {
            print("SKIPPED: unlocked desktop and existing UI control access required."); exit(77)
        }
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "app.morph.local")
        guard CommandLine.arguments.count == 3, ["keyboard", "advanced", "advanced-export"].contains(CommandLine.arguments[2]),
              apps.count == 1, let app = apps.first,
              app.bundleURL?.resolvingSymlinksInPath().path == URL(fileURLWithPath: CommandLine.arguments[1]).resolvingSymlinksInPath().path,
              let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first else {
            throw Failure("Expected the single specified installed Morph and Finder.")
        }
        let ps = Process(), out = Pipe()
        ps.executableURL = URL(fileURLWithPath: "/bin/ps")
        ps.arguments = ["-ww","-p",String(app.processIdentifier),"-o","command="]
        ps.standardOutput = out
        try ps.run(); ps.waitUntilExit()
        let command = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        guard command.split(whereSeparator: \.isWhitespace).contains("--morph-ephemeral-workflow"), !ring(app.processIdentifier) else {
            throw Failure("Expected an idle isolated test instance.")
        }
        let exportInPlace = CommandLine.arguments[2] == "advanced-export"
        guard !exportInPlace || (!workbenchVisible(app.processIdentifier) && !inspectorVisible(app.processIdentifier)) else {
            throw Failure("The in-place export requires a hidden workbench and inspector before the test.")
        }
        let id = UUID().uuidString.prefix(8)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Morph Keys QA " + id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        let source = folder.appendingPathComponent("Morph keys " + id + ".heic")
        let output = source.deletingPathExtension().appendingPathExtension("png")
        let bytes = try Data(contentsOf: URL(fileURLWithPath: "tests/fixtures/red-white-64x32.heic"))
        try bytes.write(to: source, options: .withoutOverwriting)
        print("MORPH_FIXTURE_CREATED id=\(id)")
        let previous = NSWorkspace.shared.frontmostApplication
        let cleanup = FinderFixtureWindows([source], expected: bytes)
        defer {
            cleanup?.finish()
            if unlocked(), let previous, !previous.isHidden, !previous.isTerminated,
               let front = NSWorkspace.shared.frontmostApplication, front != previous,
               front == finder || front == app { _ = previous.activate(options: []) }
        }
        NSWorkspace.shared.activateFileViewerSelecting([source])
        let axFinder = AXUIElementCreateApplication(finder.processIdentifier)
        AXUIElementSetMessagingTimeout(axFinder, 0.6)
        func fixtureIsSelected() -> Bool {
            guard unlocked(), finder.isActive, let window = attribute(axFinder, kAXFocusedWindowAttribute),
                  CFGetTypeID(window) == AXUIElementGetTypeID() else { return false }
            let element = window as! AXUIElement
            return attribute(element, kAXTitleAttribute) as? String == folder.lastPathComponent &&
                containsSelection(element, name: source.lastPathComponent)
        }
        if !wait(2, for: fixtureIsSelected) {
            guard wait(4, for: { fixtureIsSelected() || cleanup?.raiseGeneratedWindow(for: source) == true }),
                  wait(3, for: fixtureIsSelected) else {
                throw Failure("Generated Finder selection was not confirmed. No shortcut issued.")
            }
        }
        let evidence = FileManager.default.temporaryDirectory.appendingPathComponent("Morph-Service-Capture." + id)
        if exportInPlace { try FileManager.default.createDirectory(at: evidence, withIntermediateDirectories: false) }
        let originalPointer = CGEvent(source: nil)?.location
        defer { if exportInPlace, let originalPointer, unlocked(), finder.isActive { CGWarpMouseCursorPosition(originalPointer) } }
        let recording = exportInPlace ? try startInspectorRecording(finder: axFinder, source: source, evidence: evidence) : nil
        defer {
            if let recording, recording.process.isRunning {
                try? Data().write(to: recording.movie.appendingPathExtension("stop"))
                recording.process.waitUntilExit()
            }
        }
        if recording != nil { try await Task.sleep(for: .milliseconds(1100)) }
        guard fixtureIsSelected() else { throw Failure("The test file lost selection before the shortcut.") }
        try key(try keyCode(for: "m"), flags: [.maskShift, .maskCommand])
        guard wait(5, for: { ring(app.processIdentifier) && finder.isActive }) else {
            if let id = app.bundleIdentifier, let testedURL = app.bundleURL,
               let registered = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id),
               let bundle = Bundle(url: registered), bundle.bundleIdentifier == id {
                let matches = registered.standardizedFileURL.resolvingSymlinksInPath() == testedURL.standardizedFileURL.resolvingSymlinksInPath()
                let version = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
                print("MORPH_KEYBOARD_REGISTRATION defaultBuild=\(version) isTestInstallation=\(matches)")
            }
            throw Failure("The installed Finder Service ring did not appear.")
        }
        var completed = false
        defer {
            if !completed && unlocked() && finder.isActive && (ring(app.processIdentifier) || inspectorVisible(app.processIdentifier)) {
                // This invocation started with neither surface visible. Return Finder
                // to the fixture after failure without sending keys to another app.
                try? key(53)
                var hidden = wait(1.5) { !ring(app.processIdentifier) && !inspectorVisible(app.processIdentifier) }
                if !hidden && ring(app.processIdentifier) { hidden = cancelRingWithMouse(pid: app.processIdentifier) }
                print("Failed test surface dismissed=\(hidden)")
            }
        }
        let advanced = CommandLine.arguments[2] != "keyboard"
        let shortcut = try await displayedShortcut(pid: app.processIdentifier, advanced: advanced)
        if recording != nil { try await Task.sleep(for: .milliseconds(1300)) }
        guard finder.isActive, ring(app.processIdentifier) else { throw Failure("Finder or the tested ring changed before selection.") }
        // Chinese input sources can publish U+FF0C for the physical comma.
        // Exercise that native layout unchanged when it offers no ASCII comma.
        let nativeCharacter = advanced && (try? keyCode(for: ",")) == nil ? "，" : shortcut
        let code = try keyCode(for: nativeCharacter)
        print("MORPH_RING_READY pixelVerified=true action=\(advanced ? "Advanced" : "PNG") shownKey=\(shortcut) layoutCode=\(code) character=\(nativeCharacter)")
        try key(code)
        if advanced {
            guard wait(4, for: { inspectorVisible(app.processIdentifier) && finder.isActive }) else {
                throw Failure("The in-place inspector did not open with Finder in front.")
            }
            if exportInPlace {
                try await exportFromInspector(app: app, source: source, original: bytes, evidence: evidence, recording: recording != nil)
                if let recording {
                    try await Task.sleep(for: .milliseconds(1600))
                    try Data().write(to: recording.movie.appendingPathExtension("stop"))
                    recording.process.waitUntilExit()
                    guard recording.process.terminationStatus == 0 else { throw Failure("The in-place recording did not complete.") }
                }
                completed = true
                return
            }
            try key(53) // Escape
            guard wait(3, for: { !inspectorVisible(app.processIdentifier) && finder.isActive }),
                  try Data(contentsOf: source) == bytes else { throw Failure("Inspector dismissal failed.") }
            completed = true
            print("MORPH_INSPECTOR_VERIFIED service=true comma=true escape=true finderRetained=true")
            return
        }
        guard wait(8, for: { FileManager.default.fileExists(atPath: output.path) }),
              let decoder = CGImageSourceCreateWithURL(output as CFURL,nil),
              CGImageSourceGetType(decoder) as String? == "public.png",
              let image = CGImageSourceCreateImageAtIndex(decoder,0,nil), image.width == 64, image.height == 32,
              try Data(contentsOf: source) == bytes, finder.isActive else {
            throw Failure("Keyboard selection did not produce the expected PNG with Finder in front. Fixture: " + folder.path)
        }
        completed = true
        print("MORPH_KEYBOARD_VERIFIED realService=true sessionNumberKey=\(shortcut) finderRetained=true originalUnchanged=true png=64x32 fixture=" + folder.path)
    }

    static func main() async {
        do { try await run() }
        catch { FileHandle.standardError.write(Data(("Finder keyboard check: " + error.localizedDescription + "\n").utf8)); exit(1) }
    }
}
