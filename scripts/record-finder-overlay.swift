// QA utility for macOS 15+. Use only with a synthetic Finder window.
import AppKit
import AVFoundation
import ScreenCaptureKit

@available(macOS 15, *)
final class Writer: NSObject, SCRecordingOutputDelegate, @unchecked Sendable {
    let finished = DispatchSemaphore(value: 0)
    func waitForFinish() { _ = finished.wait(timeout: .now() + 5) }
    func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) { finished.signal() }
    func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        print("Recording error:", error.localizedDescription)
        finished.signal()
    }
}
@main enum Capture {
    @available(macOS 15, *) static func main() async throws {
        let args = CommandLine.arguments
        guard args.count >= 4, args[1].hasPrefix("Morph Ring QA ") else { throw CocoaError(.fileReadInvalidFileName) }
        let title = args[1], destination = URL(fileURLWithPath: args[2])
        let inventory = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        guard let finder = inventory.windows.first(where: { $0.owningApplication?.bundleIdentifier == "com.apple.finder" && $0.title == title }),
              let display = inventory.displays.first(where: { $0.frame.contains(CGPoint(x: finder.frame.midX, y: finder.frame.midY)) }) else { throw CocoaError(.fileNoSuchFile) }
        print("Finder frame", finder.frame, "display", display.frame, "window", finder.windowID)
        let frame = finder.frame.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        // Capture only the QA Finder content and this overlay. Exclude sidebar, status bar and other windows.
        var crop = CGRect(x: frame.minX + 132, y: frame.minY + 51, width: min(720,frame.width - 140), height: min(425,frame.height - 88))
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
        while ContinuousClock.now < end && !FileManager.default.fileExists(atPath: destination.appendingPathExtension("stop").path) {
            try await Task.sleep(for: .milliseconds(150))
            let current = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            guard let sameWindow = current.windows.first(where: { $0.windowID == finder.windowID && $0.title == title }) else { break }
            let matching = current.windows.filter { $0.owningApplication?.bundleIdentifier == "app.morph.local" && $0.title == "Morph File Actions" }
            if matching.map(\.windowID) != overlays {
                overlays = matching.map(\.windowID)
                try await stream.updateContentFilter(SCContentFilter(display: display, including: [sameWindow] + matching))
                print("Overlay count", overlays.count)
            }
        }
        try await stream.stopCapture()
        await Task.detached { delegate.waitForFinish() }.value
        print("Capture ended", destination.lastPathComponent)
    }
}
