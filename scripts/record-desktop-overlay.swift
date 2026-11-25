// Developer recorder for the exact synthetic desktop fixture. The movie never subscribes to an
// entire desktop layer. Small in-memory samples are admitted only if their fixture colors match.
import AppKit
import AVFoundation
import ScreenCaptureKit

@available(macOS 15, *)
final class DesktopRecordingDelegate: NSObject, SCRecordingOutputDelegate, @unchecked Sendable {
    private let done = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var success = false
    func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        lock.withLock { success = true }
        done.signal()
    }
    func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        print("Recording failed:", error.localizedDescription)
        done.signal()
    }
    func finished() -> Bool {
        done.wait(timeout: .now() + 5) == .success && lock.withLock { success }
    }
}

@MainActor
final class FixtureMask: NSView {
    var source: CGImage?
    var sourceFrame = CGRect.zero
    var moving: CGImage?
    var movingFrame = CGRect.zero
    var output: CGImage?
    var outputFrame = CGRect.zero
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor(calibratedWhite: 0.9, alpha: 1).setFill()
        dirtyRect.fill()
        for (image, rect) in [(source, sourceFrame), (moving, movingFrame), (output, outputFrame)] {
            guard let image else { continue }
            NSImage(cgImage: image, size: rect.size).draw(in: rect, from: .zero, operation: .sourceOver,
                                                        fraction: 1, respectFlipped: true, hints: nil)
        }
    }
}

@main enum RecordDesktop {
    static func requireUnlockedConsole() throws {
        let state = CGSessionCopyCurrentDictionary() as? [String: Any]
        guard state?[kCGSessionOnConsoleKey as String] as? Bool == true,
              state?["CGSSessionScreenIsLocked"] as? Bool != true else {
            print("Desktop capture requires an unlocked local console.")
            throw CocoaError(.userCancelled)
        }
    }

    static func point(at url: URL) -> CGPoint? {
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let n = raw.split(whereSeparator: { $0.isWhitespace }).compactMap { Double($0) }
        guard n.count == 2, n.allSatisfy(\.isFinite) else { return nil }
        return CGPoint(x: n[0], y: n[1])
    }

    @available(macOS 15, *)
    @MainActor static func sample(_ roi: CGRect, on display: SCDisplay, window: SCWindow) async throws -> CGImage? {
        guard display.frame.contains(roi), window.frame.contains(roi) else { return nil }
        let configuration = SCStreamConfiguration()
        let side = 34
        configuration.width = side
        configuration.height = side
        configuration.sourceRect = roi.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        configuration.showsCursor = false
        let filter = SCContentFilter(display: display, including: [window])
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        guard let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue),
              let buffer = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        var red = 0, white = 0
        for pixel in 0..<(side * side) {
            let i = pixel * 4
            let x = pixel % side
            let r = buffer[i], g = buffer[i + 1], b = buffer[i + 2]
            let left = x < side / 2 && r > 170 && g < 110 && b < 110
            let right = x >= side / 2 && min(r, min(g, b)) > 200
            if left { red += 1 }
            if right { white += 1 }
            if !left && !right {
                buffer[i] = 0; buffer[i+1] = 0; buffer[i+2] = 0; buffer[i+3] = 0
            }
        }
        guard red >= side * side / 14, white >= side * side / 14 else { return nil }
        return ctx.makeImage()
    }

    @available(macOS 15, *)
    @MainActor static func main() async {
        do {
            try await run()
        } catch {
            FileHandle.standardError.write(Data(("Desktop capture stopped: " + error.localizedDescription + "\n").utf8))
            exit(1)
        }
    }

    @available(macOS 15, *)
    @MainActor static func verifyMovie(_ movie: URL) async throws {
        let asset = AVURLAsset(url: movie)
        let duration = try await asset.load(.duration)
        guard duration.seconds.isFinite, duration.seconds > 0,
              try await !asset.loadTracks(withMediaType: .video).isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        let extractor = AVAssetImageGenerator(asset: asset)
        let frame = try await extractor.image(at: CMTimeMultiplyByFloat64(duration, multiplier: 0.5)).image
        guard frame.width > 0, frame.height > 0 else { throw CocoaError(.fileReadCorruptFile) }
        print("MORPH_FILM_DECODED width=\(frame.width) height=\(frame.height)")
    }

    @available(macOS 15, *)
    @MainActor static func run() async throws {
        let args = CommandLine.arguments
        if args.count == 3, args[1] == "--verify-movie" {
            try await verifyMovie(URL(fileURLWithPath: args[2]))
            return
        }
        guard CGPreflightScreenCaptureAccess() else {
            print("Screen capture access is unavailable to this recorder.")
            throw CocoaError(.featureUnsupported)
        }
        if args.dropFirst().elementsEqual(["--check"]) {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let layers = content.windows.filter { $0.windowLayer == CGWindowLevelForKey(.desktopIconWindow) &&
                $0.owningApplication?.bundleIdentifier == "com.apple.finder" }
            print("Desktop capture access available. Finder desktop surfaces: \(layers.count).")
            if layers.isEmpty { throw CocoaError(.fileNoSuchFile) }
            return
        }
        guard args.count == 4, let pid = Int32(args[3]) else { throw CocoaError(.fileReadInvalidFileName) }
        try requireUnlockedConsole()
        let movie = URL(fileURLWithPath: args[1]), handoff = URL(fileURLWithPath: args[2])
        guard let sourcePoint = point(at: handoff.appendingPathComponent("desktop-source.point")) else {
            throw CocoaError(.fileReadInvalidFileName)
        }
        let first = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = first.displays.first(where: { $0.frame.contains(sourcePoint) }),
              let desktop = first.windows.first(where: { $0.windowLayer == CGWindowLevelForKey(.desktopIconWindow) &&
                  $0.owningApplication?.bundleIdentifier == "com.apple.finder" && $0.frame.contains(sourcePoint) }),
              let primaryTop = NSScreen.screens.first?.frame.maxY else { throw CocoaError(.fileNoSuchFile) }

        let bounds = display.frame
        let size = CGSize(width: min(540, bounds.width), height: min(410, bounds.height))
        let crop = CGRect(x: min(max(sourcePoint.x - size.width / 2, bounds.minX), bounds.maxX - size.width),
                          y: min(max(sourcePoint.y - size.height / 2, bounds.minY), bounds.maxY - size.height),
                          width: size.width, height: size.height).integral
        func roi(_ p: CGPoint) -> CGRect { CGRect(x: p.x-17, y: p.y-17, width: 34, height: 34).integral }
        func local(_ r: CGRect) -> CGRect { r.offsetBy(dx: -crop.minX, dy: -crop.minY) }
        let location = roi(sourcePoint)
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let mask = FixtureMask(frame: CGRect(origin: .zero, size: crop.size))
        mask.sourceFrame = local(location)
        mask.source = try await sample(location, on: display, window: desktop)
        guard mask.source != nil else {
            print("Finder did not expose the expected red-left/white-right icon pixels. No movie recorded.")
            throw CocoaError(.fileReadCorruptFile)
        }

        // This real backing surface is below Finder's icons and ignores all mouse input.
        // Only this surface and the tested Morph panel are visible to the movie stream.
        let panel = NSPanel(contentRect: CGRect(x: crop.minX, y: primaryTop-crop.maxY, width: crop.width, height: crop.height),
                            styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.level = .init(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow))-1)
        panel.contentView = mask
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        let inventory = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let matte = inventory.windows.first(where: { Int($0.windowID) == panel.windowNumber &&
            $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier }) else { throw CocoaError(.fileNoSuchFile) }
        func rings(_ list: [SCWindow]) -> [SCWindow] {
            list.filter { $0.owningApplication?.processID == pid && $0.title == "Morph File Actions" }
        }
        func filter(_ windows: [SCWindow]) -> SCContentFilter { SCContentFilter(display: display, including: [matte] + windows) }
        let config = SCStreamConfiguration()
        config.width = Int(crop.width)
        config.height = Int(crop.height)
        config.sourceRect = crop.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        config.showsCursor = true
        config.capturesAudio = false
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        let stream = SCStream(filter: filter(rings(inventory.windows)), configuration: config, delegate: nil)
        let setup = SCRecordingOutputConfiguration()
        setup.outputURL = movie
        let delegate = DesktopRecordingDelegate()
        let recording = SCRecordingOutput(configuration: setup, delegate: delegate)
        try stream.addRecordingOutput(recording)
        try await stream.startCapture()
        try Data().write(to: movie.appendingPathExtension("ready"))
        var previous = rings(inventory.windows).map(\.windowID)
        var sourceFrames = 1, movingFrames = 0, verifiedOutputFrames = 0, ringSamples = 0
        let end = ContinuousClock.now + .seconds(60)
        while ContinuousClock.now < end && !FileManager.default.fileExists(atPath: movie.appendingPathExtension("stop").path) {
            try await Task.sleep(for: .milliseconds(65))
            try requireUnlockedConsole()
            let all = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            let next = rings(all.windows)
            if !next.isEmpty { ringSamples += 1 }
            if next.map(\.windowID) != previous {
                try await stream.updateContentFilter(filter(next))
                previous = next.map(\.windowID)
            }
            let dropped = FileManager.default.fileExists(atPath: handoff.appendingPathComponent("desktop-released").path)
            mask.source = dropped ? nil : try await sample(location, on: display, window: desktop)
            if mask.source != nil { sourceFrames += 1 }
            mask.moving = nil
            if !dropped, let pointer = CGEvent(source: nil)?.location,
               let ghost = all.windows.first(where: { $0.windowLayer == CGWindowLevelForKey(.draggingWindow) &&
                   $0.owningApplication?.bundleIdentifier == "com.apple.finder" &&
                   $0.frame.insetBy(dx: -45, dy: -45).contains(pointer) && $0.frame.width < 240 && $0.frame.height < 180 }) {
                let patch = roi(CGPoint(x: ghost.frame.midX, y: ghost.frame.midY))
                mask.moving = try? await sample(patch, on: display, window: ghost)
                mask.movingFrame = local(patch)
                if mask.moving != nil { movingFrames += 1 }
            }
            if dropped, FileManager.default.fileExists(atPath: handoff.appendingPathComponent("desktop-verified").path),
               let at = point(at: handoff.appendingPathComponent("desktop-output.point")) {
                let r = roi(at)
                if let picture = try? await sample(r, on: display, window: desktop) {
                    mask.output = picture
                    if crop.contains(r) {
                        mask.outputFrame = local(r)
                    } else {
                        // Preserve the video's spatial truth. Save an independent Finder-icon still for distant outputs.
                        mask.output = nil
                    }
                    if verifiedOutputFrames == 0 {
                        let bmp = NSBitmapImageRep(cgImage: picture)
                        try bmp.representation(using: .png, properties: [:])?.write(to: movie.appendingPathExtension("output-icon.png"))
                    }
                    verifiedOutputFrames += 1
                }
            }
            mask.needsDisplay = true
        }
        try await stream.stopCapture()
        guard await Task.detached(operation: { delegate.finished() }).value else { throw CocoaError(.fileWriteUnknown) }
        try await verifyMovie(movie)
        print("MORPH_DESKTOP_FILM sourceSamples=\(sourceFrames) nativeGhostSamples=\(movingFrames) verifiedOutputSamples=\(verifiedOutputFrames) ringSamples=\(ringSamples)")
        guard ringSamples > 0 else { throw CocoaError(.fileReadCorruptFile) }
    }
}
