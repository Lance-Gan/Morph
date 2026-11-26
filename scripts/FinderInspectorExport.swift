import AppKit
import ImageIO
import ScreenCaptureKit
import Vision

extension FinderServiceCheck {
    private struct InspectorFrame {
        let window: SCWindow
        let image: CGImage
        let observations: [VNRecognizedTextObservation]

        var lines: [String] { observations.compactMap { $0.topCandidates(1).first?.string } }

        func footerButton(_ label: String) -> CGPoint? {
            let matches = observations.compactMap { observation -> CGPoint? in
                guard observation.boundingBox.midY < 0.18, let text = observation.topCandidates(1).first,
                      let range = text.string.range(of: label, options: [.caseInsensitive, .diacriticInsensitive]),
                      let box = try? text.boundingBox(for: range)?.boundingBox else { return nil }
                return CGPoint(x: window.frame.minX + box.midX * window.frame.width,
                               y: window.frame.maxY - box.midY * window.frame.height)
            }
            return matches.count == 1 ? matches[0] : nil
        }
    }

    static func workbenchVisible(_ pid: pid_t) -> Bool {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]] ?? []
        return windows.contains { $0[kCGWindowOwnerPID as String] as? pid_t == pid && $0[kCGWindowName as String] as? String == "Morph" }
    }

    @MainActor private static func inspectorFrame(_ app: NSRunningApplication) async throws -> InspectorFrame {
        guard unlocked(), NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder",
              !workbenchVisible(app.processIdentifier) else { throw Failure("Finder or the in-place work surface changed.") }
        let inventory = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        let windows = inventory.windows.filter { $0.owningApplication?.processID == app.processIdentifier && $0.title == "Morph File Options" }
        guard windows.count == 1, let window = windows.first else { throw Failure("Expected one standalone Morph File Options panel.") }
        let config = SCStreamConfiguration()
        config.width = Int(window.frame.width) * 2
        config.height = Int(window.frame.height) * 2
        config.ignoreShadowsSingleWindow = true
        config.showsCursor = false
        let image = try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image).perform([request])
        return InspectorFrame(window: window, image: image, observations: request.results ?? [])
    }

    @MainActor private static func clickInspector(_ label: String, frame: InspectorFrame, app: NSRunningApplication) throws {
        guard let point = frame.footerButton(label), let top = NSScreen.screens.first?.frame.maxY,
              unlocked(), NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder",
              !workbenchVisible(app.processIdentifier),
              NSWindow.windowNumber(at: CGPoint(x: point.x, y: top - point.y), belowWindowWithWindowNumber: 0) == Int(frame.window.windowID)
        else { throw Failure("The verified inspector does not own its visible \(label) button.") }
        for kind in [CGEventType.leftMouseDown, .leftMouseUp] {
            guard let event = CGEvent(mouseEventSource: nil, mouseType: kind, mouseCursorPosition: point, mouseButton: .left) else {
                throw Failure("Could not send the inspector click.")
            }
            event.flags = []
            event.post(tap: .cghidEventTap)
        }
    }

    @MainActor static func exportFromInspector(app: NSRunningApplication, source: URL, original: Data, evidence: URL, recording: Bool) async throws {
        let target = source.deletingPathExtension().appendingPathExtension("jpg")
        guard !FileManager.default.fileExists(atPath: target.path) else { throw Failure("The synthetic output already exists.") }
        let pointer = CGEvent(source: nil)?.location
        defer {
            if let pointer, unlocked(), NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" {
                CGWarpMouseCursorPosition(pointer)
            }
        }
        let readyBy = ContinuousClock.now + .seconds(6)
        var before = try await inspectorFrame(app)
        while before.footerButton("Preview result") == nil && ContinuousClock.now < readyBy {
            try await Task.sleep(for: .milliseconds(120))
            before = try await inspectorFrame(app)
        }
        guard before.lines.contains(where: { $0.contains("Morph keys") }), before.footerButton("Export") != nil else {
            throw Failure("The standalone inspector did not identify the generated source and export control.")
        }
        if recording { try await Task.sleep(for: .milliseconds(1200)) }
        try clickInspector("Preview result", frame: before, app: app)
        let previewBy = ContinuousClock.now + .seconds(8)
        var preview = try await inspectorFrame(app)
        while !preview.lines.contains(where: { $0.localizedCaseInsensitiveContains("Opaque") }) && ContinuousClock.now < previewBy {
            try await Task.sleep(for: .milliseconds(120))
            preview = try await inspectorFrame(app)
        }
        guard preview.footerButton("Refresh preview") != nil, preview.lines.contains(where: { $0.localizedCaseInsensitiveContains("encoded") }),
              let png = NSBitmapImageRep(cgImage: preview.image).representation(using: .png, properties: [:])
        else { throw Failure("The inspector did not show a completed encoded preview.") }
        try png.write(to: evidence.appendingPathComponent("in-place-encoded-preview.png"), options: .withoutOverwriting)
        if recording { try await Task.sleep(for: .milliseconds(2100)) }
        try clickInspector("Export", frame: preview, app: app)
        guard wait(10, for: { FileManager.default.fileExists(atPath: target.path) && !inspectorVisible(app.processIdentifier) }),
              let decoder = CGImageSourceCreateWithURL(target as CFURL, nil), CGImageSourceGetType(decoder) as String? == "public.jpeg",
              let image = CGImageSourceCreateImageAtIndex(decoder, 0, nil), image.width == 64, image.height == 32,
              try Data(contentsOf: source) == original, !workbenchVisible(app.processIdentifier),
              NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
        else { throw Failure("The in-place export did not deliver the expected JPEG beside its unchanged original with Finder active.") }
        let bytes = try Data(contentsOf: target).count
        func compact(_ value: String) -> String { value.lowercased().filter { $0.isLetter || $0.isNumber } }
        let expected = compact(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) + " encoded")
        guard compact(preview.lines.joined(separator: " ")).contains(expected) else {
            throw Failure("The inspector's encoded size did not match the exported JPEG.")
        }
        print("MORPH_INPLACE_EXPORT_VERIFIED service=true comma=true workbenchVisible=false finderRetained=true previewBytes=\(bytes) savedJPEG=64x32 originalUnchanged=true fixture=" + source.deletingLastPathComponent().path)
        print("In-place evidence: " + evidence.path)
    }
}

extension FinderServiceCheck {
    /// Record only the generated Finder content pane and then the tested app's
    /// standalone surfaces. Anchor the pointer inside the generated content.
    @MainActor static func startInspectorRecording(finder: AXUIElement, source: URL, evidence: URL) throws -> (process: Process, movie: URL)? {
        guard let tool = ProcessInfo.processInfo.environment["MORPH_SERVICE_RECORDER"] else { return nil }
        guard let rawWindow = attribute(finder, kAXFocusedWindowAttribute),
              CFGetTypeID(rawWindow) == AXUIElementGetTypeID() else { throw Failure("The generated Finder window is unavailable.") }
        let window = rawWindow as! AXUIElement
        let folder = source.deletingLastPathComponent()
        guard attribute(window, kAXTitleAttribute) as? String == folder.lastPathComponent else {
            throw Failure("The generated Finder window is not focused.")
        }
        let exact = source.resolvingSymlinksInPath().path
        func contentPane(_ element: AXUIElement, pane: AXUIElement?, depth: Int) -> AXUIElement? {
            guard depth < 18 else { return nil }
            let role = attribute(element, kAXRoleAttribute) as? String
            if ["AXToolbar", "AXOutline"].contains(role) { return nil }
            if (attribute(element, kAXURLAttribute) as? URL)?.resolvingSymlinksInPath().path == exact { return pane }
            let next = role == kAXScrollAreaRole ? element : pane
            for child in attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
                if let found = contentPane(child, pane: next, depth: depth + 1) { return found }
            }
            return nil
        }
        guard let pane = contentPane(window, pane: nil, depth: 0),
              let position = attribute(pane, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let dimensions = attribute(pane, kAXSizeAttribute), CFGetTypeID(dimensions) == AXValueGetTypeID() else {
            throw Failure("Could not isolate the generated Finder content pane.")
        }
        var origin = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin), AXValueGetValue(dimensions as! AXValue, .cgSize, &size) else {
            throw Failure("Could not locate the generated Finder content pane.")
        }
        let crop = CGRect(origin: origin, size: size).insetBy(dx: 3, dy: 3)
        let anchor = CGPoint(x: crop.minX + min(700, crop.width) / 2, y: crop.midY)
        guard unlocked(), NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder",
              CGWarpMouseCursorPosition(anchor) == .success else { throw Failure("Could not anchor the recording inside Finder.") }
        let movie = evidence.appendingPathComponent("in-place-export.mp4")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = [folder.lastPathComponent, movie.path, "48", "--service-inspector"] +
            [crop.minX, crop.minY, crop.width, crop.height].map { String(Double($0)) }
        try process.run()
        guard wait(6, for: { FileManager.default.fileExists(atPath: movie.appendingPathExtension("ready").path) || !process.isRunning }),
              process.isRunning else {
            try? Data().write(to: movie.appendingPathExtension("stop"))
            throw Failure("The scoped Finder recording did not start.")
        }
        return (process, movie)
    }
}
