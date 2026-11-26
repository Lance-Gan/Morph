// QA utility for macOS 15+. Use only with a synthetic Finder window.
import AppKit
import AVFoundation
import ScreenCaptureKit
import Vision

@available(macOS 15, *)
final class Writer: NSObject, SCRecordingOutputDelegate, @unchecked Sendable {
    private let finished = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var wroteMovie = false
    func waitForFinish() -> Bool {
        finished.wait(timeout: .now() + 5) == .success && lock.withLock { wroteMovie }
    }
    func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        lock.withLock { wroteMovie = true }
        finished.signal()
    }
    func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        print("Recording error:", error.localizedDescription)
        finished.signal()
    }
}
@main enum Capture {
    // A successful screen stream also produces a valid movie if the menu lay outside the crop.
    // The synthetic HEIC exposes exactly three petals: one above two others on the same row.
    @available(macOS 15, *)
    static func verifyPetals(in movie: URL) async throws {
        let asset = AVURLAsset(url: movie)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0, duration <= 100,
              try await !asset.loadTracks(withMediaType: .video).isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.2, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = generator.requestedTimeToleranceBefore
        let formats: Set<String> = ["JPEG", "PNG", "PDF"]
        for seconds in stride(from: 0.0, to: duration, by: 0.4) {
            let time = CMTime(seconds: seconds, preferredTimescale: 600)
            guard let frame = try? await generator.image(at: time) else { continue }
            let recognize = VNRecognizeTextRequest()
            recognize.recognitionLevel = .accurate
            recognize.usesLanguageCorrection = false
            recognize.recognitionLanguages = ["en-US"]
            try VNImageRequestHandler(cgImage: frame.image).perform([recognize])
            let titles = (recognize.results ?? []).compactMap { observation -> (String, CGPoint)? in
                guard let label = observation.topCandidates(1).first?.string, formats.contains(label) else { return nil }
                let box = observation.boundingBox
                return (label, CGPoint(x: box.midX * CGFloat(frame.image.width), y: box.midY * CGFloat(frame.image.height)))
            }
            guard titles.count == 3, Set(titles.map(\.0)) == formats else { continue }
            let points = titles.map(\.1).sorted { $0.x < $1.x }
            let width = points[2].x - points[0].x
            let height = points[1].y - (points[0].y + points[2].y) / 2
            guard width > 65, height > width * 0.35, height < width,
                  abs(points[0].y - points[2].y) < height * 0.3,
                  abs(points[1].x - (points[0].x + points[2].x) / 2) < width * 0.2 else { continue }
            print("MORPH_FINDER_FILM frameSeconds=\(frame.actualTime.seconds) visiblePetals=JPEG,PDF,PNG")
            return
        }
        print("No decoded frame contained the three format petals around the synthetic HEIC selection.")
        throw CocoaError(.fileReadCorruptFile)
    }

    @available(macOS 15, *)
    @MainActor static func main() async {
        do { try await run() }
        catch {
            FileHandle.standardError.write(Data(("Finder recording failed: " + error.localizedDescription + "\n").utf8))
            exit(1)
        }
    }

    @available(macOS 15, *)
    @MainActor static func run() async throws {
        let args = CommandLine.arguments
        if args.count == 3, args[1] == "--verify-movie" {
            try await verifyPetals(in: URL(fileURLWithPath: args[2]))
            return
        }
        guard args.count >= 4 else { throw CocoaError(.fileReadInvalidFileName) }
        let title = args[1], destination = URL(fileURLWithPath: args[2])
        let flags = args.dropFirst(4)
        let requireFilm = flags.contains("--require-film")
        let inspectorExport = flags.contains("--service-inspector")
        guard inspectorExport || title.hasPrefix("Morph Ring QA ") else { throw CocoaError(.fileReadInvalidFileName) }
        var testedPID: pid_t?
        if requireFilm || inspectorExport {
            let titlePattern = inspectorExport ? "^Morph Keys QA [0-9A-F]{8}$" : "^Morph Ring QA [0-9A-F]{8}$"
            guard title.range(of: titlePattern, options: .regularExpression) != nil,
                  let path = ProcessInfo.processInfo.environment["MORPH_EXPECTED_APP"] else { throw CocoaError(.fileReadInvalidFileName) }
            let expected = URL(fileURLWithPath: path).resolvingSymlinksInPath()
            let apps = NSRunningApplication.runningApplications(withBundleIdentifier: "app.morph.local")
            guard apps.count == 1, let app = apps.first, app.bundleURL?.resolvingSymlinksInPath().path == expected.path else {
                print("Expected a single running copy at MORPH_EXPECTED_APP.")
                throw CocoaError(.fileNoSuchFile)
            }
            testedPID = app.processIdentifier
        }
        func unlocked() -> Bool {
            let state = CGSessionCopyCurrentDictionary() as? [String: Any]
            return state?[kCGSessionOnConsoleKey as String] as? Bool == true && state?["CGSSessionScreenIsLocked"] as? Bool != true
        }
        guard unlocked(), CGPreflightScreenCaptureAccess() else { throw CocoaError(.featureUnsupported) }
        let inventory = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let finder = inventory.windows.first(where: { $0.owningApplication?.bundleIdentifier == "com.apple.finder" && $0.title == title }),
              let display = inventory.displays.first(where: { $0.frame.contains(CGPoint(x: finder.frame.midX, y: finder.frame.midY)) }) else { throw CocoaError(.fileNoSuchFile) }
        print("Finder frame", finder.frame, "display", display.frame, "window", finder.windowID)
        let frame = finder.frame.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        // Capture only the QA Finder content and this overlay. Exclude sidebar, status bar and other windows.
        var crop = CGRect(x: frame.minX + 132, y: frame.minY + 51, width: min(720,frame.width - 140), height: min(425,frame.height - 88))
        if inspectorExport {
            let coordinates = flags.dropFirst().compactMap(Double.init)
            guard coordinates.count == 4 else { throw CocoaError(.fileReadInvalidFileName) }
            let content = CGRect(x: coordinates[0], y: coordinates[1], width: coordinates[2], height: coordinates[3])
            guard finder.frame.contains(content), content.width > 40, content.height > 40 else { throw CocoaError(.fileReadInvalidFileName) }
            let pane = content.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
            let width = min(700, pane.width, display.frame.width - pane.minX)
            let height = min(660, display.frame.height)
            guard width >= 480, height >= 590 else { throw CocoaError(.featureUnsupported) }
            // The viewport starts inside the verified file pane, so the Finder
            // sidebar stays outside the recording even when the inspector opens.
            crop = CGRect(x: pane.minX, y: min(max(pane.midY - height / 2, 0), display.frame.height - height),
                          width: width, height: height).integral
        }
        if args.dropFirst(4).contains("--include-pointer"), let point = CGEvent(source: nil)?.location {
            let pointer = CGRect(x: point.x - display.frame.minX - 195, y: point.y - display.frame.minY - 170, width: 390, height: 340)
            crop = crop.union(pointer).intersection(CGRect(origin: .zero, size: display.frame.size)).integral
        }
        print("Capture rect", crop)
        let config = SCStreamConfiguration()
        config.sourceRect = crop
        config.width = Int(crop.width) / 2 * 2
        config.height = Int(crop.height) / 2 * 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        config.showsCursor = true
        config.capturesAudio = false
        let stream = SCStream(filter: SCContentFilter(display: display, including: [finder]), configuration: config, delegate: nil)
        let recording = SCRecordingOutputConfiguration()
        recording.outputURL = destination
        let delegate = Writer()
        let output = SCRecordingOutput(configuration: recording, delegate: delegate)
        try stream.addRecordingOutput(output)
        try await stream.startCapture()
        try Data().write(to: destination.appendingPathExtension("ready"))
        var overlays: [CGWindowID] = []
        let end = ContinuousClock.now + .seconds(Int(args[3]) ?? 75)
        var observedRing = false
        var observedInspector = false
        while ContinuousClock.now < end && !FileManager.default.fileExists(atPath: destination.appendingPathExtension("stop").path) {
            try await Task.sleep(for: .milliseconds(150))
            guard unlocked() else { throw CocoaError(.userCancelled) }
            let current = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            guard let sameWindow = current.windows.first(where: { $0.windowID == finder.windowID && $0.title == title }) else { break }
            let matching = current.windows.filter { window in
                window.owningApplication?.bundleIdentifier == "app.morph.local" &&
                    (window.title == "Morph File Actions" || (inspectorExport && window.title == "Morph File Options"))
                    && (testedPID == nil || window.owningApplication?.processID == testedPID)
            }
            if matching.map(\.windowID) != overlays {
                overlays = matching.map(\.windowID)
                try await stream.updateContentFilter(SCContentFilter(display: display, including: [sameWindow] + matching))
                observedRing = observedRing || matching.contains(where: { $0.title == "Morph File Actions" })
                observedInspector = observedInspector || matching.contains(where: { $0.title == "Morph File Options" })
                print("Overlay count", overlays.count)
            }
        }
        try await stream.stopCapture()
        guard await Task.detached(operation: { delegate.waitForFinish() }).value else { throw CocoaError(.fileWriteUnknown) }
        if requireFilm {
            guard observedRing else { throw CocoaError(.fileReadCorruptFile) }
            try await verifyPetals(in: destination)
        }
        if inspectorExport && (!observedRing || !observedInspector) { throw CocoaError(.fileReadCorruptFile) }
        print("Capture ended", destination.lastPathComponent)
    }
}
