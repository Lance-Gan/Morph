// Exercise the compiled AppKit drag-source fixture, aiming at a label on the actual installed ring.
import AppKit
import ImageIO
import ScreenCaptureKit
import Vision

struct BatchCheckError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

@main @MainActor enum BatchDragCheck {
    static func unlocked() -> Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?[kCGSessionOnConsoleKey as String] as? Bool == true
            && session?["CGSSessionScreenIsLocked"] as? Bool != true
    }

    static func window(pid: pid_t, name: String) -> CGRect? {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as? [[String: Any]] ?? []
        guard
            let w = windows.first(where: {
                $0[kCGWindowOwnerPID as String] as? pid_t == pid && $0[kCGWindowName as String] as? String == name
            }),
            let bounds = w[kCGWindowBounds as String] as? [String: Any]
        else { return nil }
        return CGRect(dictionaryRepresentation: bounds as CFDictionary)
    }

    static func ownsPoint(_ point: CGPoint, pid: pid_t, name: String) -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0) as? [[String: Any]] ?? []
        let top = windows.first { window in
            guard let bounds = window[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return false }
            return rect.contains(point) && (window[kCGWindowAlpha as String] as? Double ?? 1) > 0.05
        }
        if top?[kCGWindowOwnerPID as String] as? pid_t == pid, top?[kCGWindowName as String] as? String == name { return true }
        // A noninteractive system overlay can be above the application in the compositing list.
        // Verify the actual interactive hit and the named test window underneath it.
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &element) == .success,
              let element else { return false }
        var owner: pid_t = 0
        return AXUIElementGetPid(element, &owner) == .success && owner == pid && window(pid: pid, name: name)?.contains(point) == true
    }

    static func aim(pid: pid_t) async throws -> (CGRect, CGPoint) {
        let end = ContinuousClock.now + .seconds(6)
        while unlocked(), ContinuousClock.now < end {
            let share = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            if let ring = share.windows.first(where: {
                $0.owningApplication?.processID == pid && $0.title == "Morph File Actions"
                    && $0.frame.size == CGSize(width: 360, height: 320)
            }) {
                let config = SCStreamConfiguration()
                config.width = 720
                config.height = 640
                config.showsCursor = false
                config.ignoreShadowsSingleWindow = true
                let frame = try await SCScreenshotManager.captureImage(
                    contentFilter: SCContentFilter(desktopIndependentWindow: ring), configuration: config)
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = false
                try VNImageRequestHandler(cgImage: frame).perform([request])
                let labels = (request.results ?? []).filter { $0.topCandidates(1).first?.string == "PNG" }
                if labels.count == 1 {
                    let box = labels[0].boundingBox
                    let rect = ring.frame
                    return (rect, CGPoint(x: rect.minX + box.midX * rect.width, y: rect.minY + (1 - box.midY) * rect.height))
                }
            }
            try await Task.sleep(for: .milliseconds(80))
        }
        throw BatchCheckError("The installed ring did not show exactly one PNG target.")
    }

    static func cancelDrag(from sender: NSRunningApplication, source: CGEventSource, point: CGPoint) {
        if unlocked(), NSWorkspace.shared.frontmostApplication?.processIdentifier == sender.processIdentifier {
            for down in [true, false] {
                CGEvent(keyboardEventSource: source, virtualKey: 53, keyDown: down)?.post(tap: .cghidEventTap)
            }
            // Direct the cleanup release to the test source before its window closes.
            CGEvent(mouseEventSource: source, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)?
                .postToPid(sender.processIdentifier)
        }
        sender.terminate()
    }

    static func run() async throws {
        let args = CommandLine.arguments
        guard args.count == 4, unlocked(), CGPreflightPostEventAccess(), CGPreflightScreenCaptureAccess() else { exit(77) }
        let installed = URL(fileURLWithPath: args[1]).resolvingSymlinksInPath()
        let lab = URL(fileURLWithPath: args[2]).resolvingSymlinksInPath()
        let folder = URL(fileURLWithPath: args[3], isDirectory: true).resolvingSymlinksInPath()
        let temp = URL(
            fileURLWithPath: ProcessInfo.processInfo.environment["TMPDIR"] ?? NSTemporaryDirectory(), isDirectory: true
        ).resolvingSymlinksInPath()
        guard folder.deletingLastPathComponent().path == temp.path, folder.lastPathComponent.hasPrefix("Morph-Other-App."),
            FileManager.default.fileExists(atPath: folder.appendingPathComponent("run.active").path),
            lab.lastPathComponent == "Morph Drag Lab.app", Bundle(url: lab)?.bundleIdentifier == "app.morph.qa.dragsource",
            NSRunningApplication.runningApplications(withBundleIdentifier: "app.morph.qa.dragsource").isEmpty
        else { throw BatchCheckError("Expected an isolated generated lab and temporary folder.") }
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "app.morph.local")
        guard apps.count == 1, let app = apps.first, app.bundleURL?.resolvingSymlinksInPath().path == installed.path else {
            throw BatchCheckError("Wrong Morph instance.")
        }
        let ps = Process()
        let pipe = Pipe()
        ps.executableURL = URL(fileURLWithPath: "/bin/ps")
        ps.arguments = ["-ww", "-p", String(app.processIdentifier), "-o", "command="]
        ps.standardOutput = pipe
        try ps.run()
        ps.waitUntilExit()
        let command = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        guard command.split(whereSeparator: \.isWhitespace).contains("--morph-ephemeral-workflow") else {
            throw BatchCheckError("Expected the isolated test installation.")
        }
        let expected = try Data(contentsOf: URL(fileURLWithPath: "tests/fixtures/red-white-64x32.heic"))
        let inputs = (1...161).map { folder.appendingPathComponent("Batch-\($0).heic") }
        let outputs = inputs.map { $0.deletingPathExtension().appendingPathExtension("png") }
        for (input, output) in zip(inputs, outputs) {
            guard try Data(contentsOf: input) == expected, !FileManager.default.fileExists(atPath: output.path) else {
                throw BatchCheckError("Fixture mismatch.")
            }
        }
        let previous = NSWorkspace.shared.frontmostApplication
        let pointer = CGEvent(source: nil)?.location
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.environment = ["MORPH_SOURCE_KIND": "batch", "MORPH_SOURCE_MODE": "window", "MORPH_SOURCE_ROOT": folder.path]
        let sender = try await NSWorkspace.shared.openApplication(at: lab, configuration: config)
        defer {
            let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
            let ownsSession =
                front == sender.processIdentifier || front == app.processIdentifier || front == previous?.processIdentifier
            sender.terminate()
            if unlocked(), ownsSession {
                if let pointer { CGWarpMouseCursorPosition(pointer) }
                if let previous, !previous.isTerminated { _ = previous.activate(options: []) }
            }
        }
        let ready = ContinuousClock.now + .seconds(5)
        while (!sender.isActive || window(pid: sender.processIdentifier, name: "Morph Drag Lab") == nil)
            && ContinuousClock.now < ready
        {
            try await Task.sleep(for: .milliseconds(60))
        }
        guard let surface = window(pid: sender.processIdentifier, name: "Morph Drag Lab")?.insetBy(dx: 10, dy: 35),
            sender.isActive,
            let source = CGEventSource(stateID: .combinedSessionState),
            !CGEventSource.buttonState(.combinedSessionState, button: .left)
        else { throw BatchCheckError("Drag lab unavailable or pointer already in use.") }
        let origin = CGPoint(x: surface.midX, y: surface.midY)
        let frontDeadline = ContinuousClock.now + .seconds(4)
        while !ownsPoint(origin, pid: sender.processIdentifier, name: "Morph Drag Lab"), ContinuousClock.now < frontDeadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        guard ownsPoint(origin, pid: sender.processIdentifier, name: "Morph Drag Lab") else {
            throw BatchCheckError("The generated drag source is covered.")
        }
        var point = origin
        var held = false
        func mouse(_ kind: CGEventType, to at: CGPoint) throws {
            guard unlocked(), sender.isActive, surface.contains(at),
                let event = CGEvent(mouseEventSource: source, mouseType: kind, mouseCursorPosition: at, mouseButton: .left)
            else { throw BatchCheckError("The verified source lost the pointer or focus.") }
            event.flags = [.maskShift]
            event.post(tap: .cghidEventTap)
            point = at
        }
        func move(to target: CGPoint, steps: Int) async throws {
            let start = point
            for index in 1...steps {
                let f = CGFloat(index) / CGFloat(steps)
                try mouse(
                    .leftMouseDragged,
                    to: CGPoint(x: start.x + f * (target.x - start.x), y: start.y + f * (target.y - start.y)))
                try await Task.sleep(for: .milliseconds(18))
            }
        }
        defer {
            if held {
                cancelDrag(from: sender, source: source, point: point)
            }
        }
        try mouse(.mouseMoved, to: origin)
        try mouse(.leftMouseDown, to: origin)
        held = true
        try await Task.sleep(for: .milliseconds(180))
        try await move(to: CGPoint(x: origin.x + 36, y: origin.y + 6), steps: 12)
        let (ring, png) = try await aim(pid: app.processIdentifier)
        let outside = CGPoint(x: ring.maxX + 13, y: png.y)
        guard surface.contains(outside), surface.contains(png) else {
            throw BatchCheckError("A verified route does not fit inside the source fixture.")
        }
        // Leave and re-enter so the asynchronous large selection is actionable before AppKit negotiates the drop.
        try await move(to: outside, steps: 20)
        try await move(to: png, steps: 16)
        // Keep the held pointer moving inside the visible target while the source negotiates the copy.
        for offset in [4, -4, 0] {
            try await move(to: CGPoint(x: png.x + CGFloat(offset), y: png.y), steps: 6)
        }
        guard window(pid: app.processIdentifier, name: "Morph File Actions") == ring,
            ownsPoint(png, pid: app.processIdentifier, name: "Morph File Actions") else {
            throw BatchCheckError("The installed ring moved or the target was covered before release.")
        }
        try mouse(.leftMouseUp, to: png)
        held = false
        let end = ContinuousClock.now + .seconds(25)
        while !outputs.allSatisfy({ FileManager.default.fileExists(atPath: $0.path) }) && ContinuousClock.now < end {
            try await Task.sleep(for: .milliseconds(120))
        }
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        let generated = files.filter { $0.pathExtension == "png" }
        let retainedFocus = NSWorkspace.shared.frontmostApplication?.processIdentifier == sender.processIdentifier
        print("Observed PNG label at \(png) in \(ring), saved \(generated.count)/161, senderForeground=\(retainedFocus)")
        guard Set(generated.map(\.lastPathComponent)) == Set(outputs.map(\.lastPathComponent)) else {
            throw BatchCheckError("The published filenames did not match the 161 inputs.")
        }
        for (input, output) in zip(inputs, outputs) {
            guard try Data(contentsOf: input) == expected, let decoded = CGImageSourceCreateWithURL(output as CFURL, nil),
                CGImageSourceGetType(decoded) as String? == "public.png",
                let image = CGImageSourceCreateImageAtIndex(decoded, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary),
                image.width == 64, image.height == 32,
                CGImageSourceGetStatusAtIndex(decoded, 0) == .statusComplete
            else { throw BatchCheckError("An original or decoded output differs from the fixture.") }
        }
        guard retainedFocus else { throw BatchCheckError("All 161 PNGs decoded, but the source application lost focus.") }
        print("Passed native drag of 161 HEICs, 161 independently decoded PNGs, originals intact, sender foreground.")
    }

    static func main() async {
        do { try await run() } catch {
            FileHandle.standardError.write(Data("Batch drag: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}
