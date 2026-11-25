// Capture only windows of the isolated Release process. No microphone, system audio or desktop.
import AppKit
import AVFoundation
import ScreenCaptureKit

@available(macOS 15, *)
private final class Movie: NSObject, SCRecordingOutputDelegate, @unchecked Sendable {
    let seal = DispatchSemaphore(value: 0)
    func wait() -> Bool { seal.wait(timeout: .now() + 8) == .success }
    func recordingOutputDidFinishRecording(_ output: SCRecordingOutput) { seal.signal() }
    func recordingOutput(_ output: SCRecordingOutput, didFailWithError error: Error) {
        FileHandle.standardError.write(Data(error.localizedDescription.utf8))
    }
}

@main private enum Run {
    @available(macOS 15, *) static func main() async throws {
        if CommandLine.arguments == [CommandLine.arguments[0], "--can-drive"] {
            let session = CGSessionCopyCurrentDictionary() as? [String: Any]
            guard session?["kCGSSessionOnConsoleKey"] as? Bool == true,
                  session?["CGSSessionScreenIsLocked"] as? Bool != true else {
                print("The macOS console is locked or unavailable. No UI test was started.")
                exit(77)
            }
            return
        }
        guard CommandLine.arguments.count == 4 else { throw CocoaError(.fileReadInvalidFileName) }
        let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let bundle = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true).resolvingSymlinksInPath()
        let name = CommandLine.arguments[3]
        guard dir.lastPathComponent.hasPrefix("Morph-Advanced-QA."), ["encoded-preview","editable-slides","ring-settings"].contains(name),
              !FileManager.default.fileExists(atPath: dir.appendingPathComponent(name + ".mp4").path),
              let pid = Int32(try String(contentsOf: dir.appendingPathComponent("tested-pid"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)),
              let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier == "app.morph.local",
              app.bundleURL?.resolvingSymlinksInPath().path == bundle.path else { throw CocoaError(.fileReadNoPermission) }
        let config = SCStreamConfiguration()
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        config.capturesAudio = false
        config.showsCursor = false
        config.captureResolution = .best
        let inventory = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        func allowed(_ window: SCWindow) -> Bool {
            window.owningApplication?.processID == pid && window.frame.width >= 350 && window.frame.height >= 240 &&
                ["Morph", "", "Morph File Options"].contains(window.title ?? "")
        }
        let windows = inventory.windows.filter(allowed)
        guard let main = windows.first(where: { $0.title == "Morph" }),
              let display = inventory.displays.first(where: { $0.frame.contains(CGPoint(x: main.frame.midX,y: main.frame.midY)) }) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let union = windows.reduce(main.frame) { $0.union($1.frame) }.intersection(display.frame).integral
        let crop = union.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
        config.sourceRect = crop
        config.width = Int(crop.width) / 2 * 2
        config.height = Int(crop.height) / 2 * 2
        var visible = windows.map(\.windowID)
        var filter = SCContentFilter(display: display, including: windows)
        let stream = SCStream(filter: filter, configuration: config, delegate: nil)
        let recording = SCRecordingOutputConfiguration()
        recording.outputURL = dir.appendingPathComponent(name + ".mp4")
        let movie = Movie()
        let output = SCRecordingOutput(configuration: recording, delegate: movie)
        try stream.addRecordingOutput(output)
        try await stream.startCapture()
        try Data().write(to: dir.appendingPathComponent(name + ".ready"))
        let finish = ContinuousClock.now + .seconds(70)
        repeat {
            try await Task.sleep(for: .milliseconds(100))
            let session = CGSessionCopyCurrentDictionary() as? [String: Any]
            guard !app.isTerminated, session?["kCGSSessionOnConsoleKey"] as? Bool == true,
                  session?["CGSSessionScreenIsLocked"] as? Bool != true else { break }
            let current = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            let eligible = current.windows.filter(allowed)
            if !eligible.isEmpty && eligible.map(\.windowID) != visible {
                visible = eligible.map(\.windowID)
                filter = SCContentFilter(display: display, including: eligible)
                try await stream.updateContentFilter(filter)
            }
            for photo in ["advanced-options","actual-preview","slide-outline","invalid-image-size","ring-preferences"] {
                let file = dir.appendingPathComponent(photo + ".png")
                if FileManager.default.fileExists(atPath: dir.appendingPathComponent(photo + ".requested").path),
                   !FileManager.default.fileExists(atPath: file.path) {
                    let pic = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                    guard let bytes = NSBitmapImageRep(cgImage: pic).representation(using: .png, properties: [:]) else {
                        throw CocoaError(.fileWriteUnknown)
                    }
                    try bytes.write(to: file)
                }
            }
        } while ContinuousClock.now < finish && !FileManager.default.fileExists(atPath: dir.appendingPathComponent(name + ".stop").path)
        try await stream.stopCapture()
        guard await Task.detached(operation: { movie.wait() }).value else { throw CocoaError(.fileWriteUnknown) }
    }
}
