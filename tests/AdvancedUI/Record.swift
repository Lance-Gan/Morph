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
    static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
    }

    // The UI runner focuses the actual title control. Use the macOS accessibility
    // editing operation so input methods and synthetic Command chords cannot open a menu.
    static func editFocusedTitle(in app: NSRunningApplication) throws {
        let state = CGSessionCopyCurrentDictionary() as? [String: Any]
        guard state?[kCGSessionOnConsoleKey as String] as? Bool == true,
              state?["CGSSessionScreenIsLocked"] as? Bool != true,
              AXIsProcessTrusted(), NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
            throw CocoaError(.userCancelled)
        }
        let application = AXUIElementCreateApplication(app.processIdentifier)
        guard let focus = attribute(application, kAXFocusedUIElementAttribute), CFGetTypeID(focus) == AXUIElementGetTypeID() else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let editor = focus as! AXUIElement
        guard let value = attribute(editor, kAXValueAttribute) as? String, value == "Quarterly findings",
              let role = attribute(editor, kAXRoleAttribute) as? String, [kAXTextFieldRole, kAXTextAreaRole].contains(role) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        var range = CFRange(location: 0, length: value.utf16.count)
        guard let full = AXValueCreate(.cfRange, &range),
              AXUIElementSetAttributeValue(editor, kAXSelectedTextRangeAttribute as CFString, full) == .success,
              attribute(editor, kAXSelectedTextAttribute) as? String == value,
              AXUIElementSetAttributeValue(editor, kAXSelectedTextAttribute as CFString, "Coastal field briefing" as CFString) == .success,
              attribute(editor, kAXValueAttribute) as? String == "Coastal field briefing" else {
            throw CocoaError(.fileWriteUnknown)
        }
        print("Edited generated document title through focused AX text editor.")
    }
    static func expandImagePreset(in app: NSRunningApplication) throws {
        let state = CGSessionCopyCurrentDictionary() as? [String: Any]
        guard state?[kCGSessionOnConsoleKey as String] as? Bool == true,
              state?["CGSSessionScreenIsLocked"] as? Bool != true,
              AXIsProcessTrusted(), NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
            throw CocoaError(.userCancelled)
        }
        let application = AXUIElementCreateApplication(app.processIdentifier)
        let windows = attribute(application, kAXWindowsAttribute) as? [AXUIElement] ?? []
        guard let window = windows.first(where: { attribute($0, kAXTitleAttribute) as? String == "Morph" }),
              let sheet = (attribute(window, kAXChildrenAttribute) as? [AXUIElement])?.first(where: { attribute($0, kAXRoleAttribute) as? String == kAXSheetRole }) else {
            throw CocoaError(.fileNoSuchFile)
        }
        var matching = [AXUIElement]()
        var generatedImage = false
        func inspect(_ element: AXUIElement, depth: Int) {
            let role = attribute(element, kAXRoleAttribute) as? String ?? ""
            if role == kAXDisclosureTriangleRole {
                if [kAXTitleAttribute, kAXDescriptionAttribute].contains(where: { attribute(element, $0) as? String == "Save as a ring preset" }) {
                    matching.append(element)
                }
            } else if role == kAXStaticTextRole {
                if attribute(element, kAXValueAttribute) as? String == "Coastal contours.png" { generatedImage = true }
            } else if depth < 12 && [kAXSheetRole, kAXGroupRole, kAXScrollAreaRole, kAXSplitGroupRole].contains(role) {
                for child in attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] { inspect(child, depth: depth + 1) }
            }
        }
        inspect(sheet, depth: 0)
        guard generatedImage, matching.count == 1, let triangle = matching.first,
              attribute(triangle, kAXValueAttribute) as? Int == 0,
              AXUIElementPerformAction(triangle, kAXPressAction as CFString) == .success else {
            throw CocoaError(.fileWriteUnknown)
        }
        print("Pressed the identified native preset disclosure for the generated image.")
    }

    @available(macOS 15, *) static func main() async {
        do { try await run() }
        catch {
            FileHandle.standardError.write(Data(("Advanced UI verification failed: " + error.localizedDescription + "\n").utf8))
            exit(1)
        }
    }

    @available(macOS 15, *) static func run() async throws {
        guard CommandLine.arguments.count == 4 else { throw CocoaError(.fileReadInvalidFileName) }
        let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let bundle = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true).resolvingSymlinksInPath()
        let name = CommandLine.arguments[3]
        guard dir.lastPathComponent.hasPrefix("Morph-Advanced-QA."), ["encoded-preview","editable-slides","ring-settings","--edit-title","--expand-preset"].contains(name),
              !FileManager.default.fileExists(atPath: dir.appendingPathComponent(name + ".mp4").path),
              let pid = Int32(try String(contentsOf: dir.appendingPathComponent("tested-pid"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)),
              let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier == "app.morph.local",
              app.bundleURL?.resolvingSymlinksInPath().path == bundle.path else { throw CocoaError(.fileReadNoPermission) }
        if name == "--edit-title" {
            try editFocusedTitle(in: app)
            return
        }
        if name == "--expand-preset" {
            try expandImagePreset(in: app)
            return
        }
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
            for photo in ["advanced-options","actual-preview","slide-outline","invalid-image-size","ring-preferences","ring-pinned-preset"] {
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
