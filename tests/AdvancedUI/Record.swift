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

    static func frame(_ element: AXUIElement) -> CGRect? {
        var point = CGPoint.zero, size = CGSize.zero
        guard let p = attribute(element, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
              let s = attribute(element, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID(),
              AXValueGetValue(p as! AXValue, .cgPoint, &point), AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }

    // Finder and the standard panels can expose real user paths. Never enroll
    // an untitled SCWindow on the strength of its process or dimensions alone.
    static func captureWindows(_ shareable: [SCWindow], pid: pid_t, generated: Set<String>,
                               mainID: CGWindowID? = nil, previous: Set<CGWindowID> = []) throws -> [SCWindow] {
        func denied(_ reason: String) -> NSError {
            NSError(domain: "Morph.QA.Recording", code: 1, userInfo: [NSLocalizedDescriptionKey: reason])
        }
        let ax = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(ax, 0.5)
        let windows = attribute(ax, kAXWindowsAttribute) as? [AXUIElement] ?? []
        guard windows.count == 1, let workbench = windows.first,
              attribute(workbench, kAXTitleAttribute) as? String == "Morph",
              let bounds = frame(workbench) else { throw denied("A unique native workbench could not be identified") }
        let owned = shareable.filter { $0.owningApplication?.processID == pid && $0.frame.width >= 350 && $0.frame.height >= 240 }
        func sameFrame(_ candidate: CGRect, _ actual: CGRect) -> Bool {
            abs(candidate.minX-actual.minX) <= 2 && abs(candidate.minY-actual.minY) <= 2 &&
            abs(candidate.width-actual.width) <= 2 && abs(candidate.height-actual.height) <= 2
        }
        let main = owned.filter { $0.title == "Morph" && sameFrame($0.frame,bounds) }
        guard main.count == 1, mainID == nil || main[0].windowID == mainID else { throw denied("Workbench bounds or identity changed") }
        func children(_ node: AXUIElement) -> [AXUIElement] {
            attribute(node, kAXChildrenAttribute) as? [AXUIElement] ?? []
        }
        // Only inspect common view containers, never an Open/Save panel's file list or sidebar.
        func labels(_ node: AXUIElement) -> Set<String> {
            var pending = [node], seen = Set<AXUIElement>(), names = Set<String>()
            let containers = ["AXWindow","AXSheet","AXGroup","AXScrollArea","AXSplitGroup","AXTabGroup","AXRadioGroup"]
            while let child = pending.popLast(), seen.count < 350 {
                guard seen.insert(child).inserted else {continue}
                let role = attribute(child,kAXRoleAttribute) as? String ?? ""
                if containers.contains(role) {
                    pending += children(child).filter { attribute($0,kAXRoleAttribute) as? String != kAXSheetRole }
                } else if ["AXStaticText","AXButton","AXRadioButton"].contains(role) {
                    for key in [kAXTitleAttribute,kAXDescriptionAttribute,kAXValueAttribute] {
                        if let value = attribute(child, key) as? String, generated.contains(value) ||
                           ["Close file actions","Export","Export PowerPoint","Done","Activity","Options"].contains(value) { names.insert(value) }
                    }
                }
            }
            return names
        }
        let workbenchLabels = labels(workbench)
        let sheets = children(workbench).filter { attribute($0,kAXRoleAttribute) as? String == kAXSheetRole }
        guard sheets.count <= 1 else {throw denied("Unexpected attached dialogs")}
        var result = main
        if let sheet = sheets.first {
            let items = labels(sheet)
            let fileActions = !items.isDisjoint(with: generated) && items.contains("Close file actions") &&
                (items.contains("Export") || items.contains("Export PowerPoint"))
            let activity = items.isSuperset(of:["Activity","Options","Done"]) && !workbenchLabels.isDisjoint(with:generated)
            guard fileActions || activity, let sheetBounds = frame(sheet) else {throw denied("The attached dialog is not a generated file action or Options sheet")}
            let candidates = owned.filter { $0.windowID != main[0].windowID && sameFrame($0.frame,sheetBounds) }
            guard candidates.count <= 1 else {throw denied("Multiple capture candidates match the native sheet")}
            result += candidates
        } else {
            // Export temporarily shows progress before replacing the already proven
            // workbench content with a receipt for the generated file.
            guard mainID != nil || !workbenchLabels.isDisjoint(with:generated) else {throw denied("Workbench does not identify the generated fixture")}
        }
        // AX can detach a sheet a frame before WindowServer removes it. Exclude
        // its old ID from the new filter during this transition.
        let unrecognized = Set(owned.map(\.windowID)).subtracting(result.map(\.windowID))
        guard unrecognized.isEmpty || (sheets.isEmpty && unrecognized.isSubset(of:previous)) else {
            throw denied("A new auxiliary window could not be positively identified")
        }
        return result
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
        let sourceName = name == "editable-slides" ? "Coastal measurements.docx" : "Coastal contours.png"
        let outputName = name == "editable-slides" ? "Coastal measurements.pptx" : "Coastal contours.jpg"
        guard dir.resolvingSymlinksInPath().deletingLastPathComponent().path == FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path,
              try Data(contentsOf: dir.appendingPathComponent(sourceName)) == Data(contentsOf: URL(fileURLWithPath:"tests/fixtures/advanced/"+sourceName)) else {throw CocoaError(.fileReadNoPermission)}
        let generated: Set<String> = [sourceName, outputName]
        let config = SCStreamConfiguration()
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        config.includeChildWindows = false
        config.capturesAudio = false
        config.showsCursor = false
        config.captureResolution = .best
        let inventory = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        let windows = try captureWindows(inventory.windows,pid:pid,generated:generated)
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
        var unverifiedSince: ContinuousClock.Instant?
        repeat {
            try await Task.sleep(for: .milliseconds(100))
            let session = CGSessionCopyCurrentDictionary() as? [String: Any]
            guard !app.isTerminated, session?["kCGSSessionOnConsoleKey"] as? Bool == true,
                  session?["CGSSessionScreenIsLocked"] as? Bool != true else { break }
            let current = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            let eligible: [SCWindow]
            do {
                eligible = try captureWindows(current.windows, pid: pid, generated: generated,
                                              mainID: main.windowID, previous: Set(visible))
                unverifiedSince = nil
            } catch {
                // Core Animation and Accessibility publish sheet transitions asynchronously.
                // Omit all auxiliary surfaces until the new sheet is positively identified.
                let now = ContinuousClock.now
                let start = unverifiedSince ?? now
                unverifiedSince = start
                guard now-start < .seconds(1),
                      let proven = current.windows.first(where: { $0.windowID == main.windowID &&
                          $0.owningApplication?.processID == pid && $0.title == "Morph" }) else { throw error }
                eligible = [proven]
            }
            if !eligible.isEmpty && eligible.map(\.windowID) != visible {
                visible = eligible.map(\.windowID)
                filter = SCContentFilter(display: display, including: eligible)
                try await stream.updateContentFilter(filter)
            }
            if unverifiedSince != nil { continue }
            for photo in ["advanced-options","actual-preview","slide-outline","slide-preview","invalid-image-size","ring-preferences","ring-pinned-preset"] {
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
