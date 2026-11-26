import AppKit
import CryptoKit
import Darwin
import ImageIO
import XCTest

/// The target is a separately launched Release. Artifacts are restricted to synthetic test content.
@MainActor
final class AdvancedTests: XCTestCase {
    func testEncodedPreviewAndEditableSlides() async throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        let folder = URL(fileURLWithPath: try XCTUnwrap(env["MORPH_ADVANCED_FIXTURE"]), isDirectory: true)
        let bundle = URL(fileURLWithPath: try XCTUnwrap(env["MORPH_ADVANCED_APP"]), isDirectory: true).resolvingSymlinksInPath()
        XCTAssertTrue(folder.lastPathComponent.hasPrefix("Morph-Advanced-QA."))
        XCTAssertTrue(folder.path.contains("/T/Morph-Advanced-QA.") || folder.path.contains("/tmp/Morph-Advanced-QA."))
        func requireUnlocked() throws {
            let state = CGSessionCopyCurrentDictionary() as? [String: Any]
            guard state?["kCGSSessionOnConsoleKey"] as? Bool == true,
                  state?["CGSSessionScreenIsLocked"] as? Bool != true else {
                throw XCTSkip("The console is locked or unavailable. Resume after a normal user login.")
            }
        }
        try requireUnlocked()
        let app = XCUIApplication(url: bundle)
        let process = try XCTUnwrap(NSRunningApplication.runningApplications(withBundleIdentifier: "app.morph.local").first {
            $0.bundleURL?.resolvingSymlinksInPath().path == bundle.path
        })
        FileHandle.standardError.write(Data("MORPH_ADVANCED_PID \(process.processIdentifier)\n".utf8))
        addUIInterruptionMonitor(withDescription: "Stop before interacting with any unexpected dialog") { dialog in
            let hasFileChooser = dialog.buttons["Open"].exists || dialog.buttons["Save"].exists
            FileHandle.standardError.write(Data("MORPH_ADVANCED_SYSTEM_DIALOG fileChooser=\(hasFileChooser)\n".utf8))
            Darwin._exit(78)
        }

        func open(_ url: URL) async throws {
            try requireUnlocked()
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = true
            let target = try await NSWorkspace.shared.open([url], withApplicationAt: bundle, configuration: configuration)
            XCTAssertEqual(target.processIdentifier, process.processIdentifier)
            try requireUnlocked()
            if !target.isActive { _ = target.activate(options: []) }
        }
        func button(_ id: String) -> XCUIElement { app.buttons[id].firstMatch }
        func click(_ element: XCUIElement) throws {
            guard element.waitForExistence(timeout: 4) else {
                FileHandle.standardError.write(Data(("MORPH_QA_TREE " + app.windows.firstMatch.debugDescription + "\n").utf8))
                throw NSError(domain: "Morph.QA", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing control: \(element)"])
            }
            XCTAssertEqual(NSWorkspace.shared.frontmostApplication?.processIdentifier, process.processIdentifier)
            try requireUnlocked()
            element.click()
        }
        func marker(_ name: String) throws { FileHandle.standardError.write(Data("MORPH_ADVANCED_SIGNAL \(name)\n".utf8)) }
        func capture(_ name: String) async throws {
            try marker(name + ".requested")
            let end = ContinuousClock.now + .seconds(6)
            while !FileManager.default.fileExists(atPath: folder.appendingPathComponent(name + ".png").path), ContinuousClock.now < end {
                try await Task.sleep(for: .milliseconds(60))
            }
            XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(name + ".png").path))
        }
        func beginFilm(_ name: String) async throws {
            try marker(name + ".begin")
            let end = ContinuousClock.now + .seconds(8)
            while !FileManager.default.fileExists(atPath: folder.appendingPathComponent(name + ".ready").path), ContinuousClock.now < end {
                try await Task.sleep(for: .milliseconds(60))
            }
            XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent(name + ".ready").path))
        }

        let scenario = try XCTUnwrap(env["MORPH_ADVANCED_SCENARIO"])
        if ["media", "preset", "all"].contains(scenario) {
            let input = folder.appendingPathComponent("Coastal contours.png")
            let original = try Data(contentsOf: input)
            try await open(input)
            if button("Close file actions").exists { try click(button("Close file actions")) }
            if !button("File actions…").exists { try click(button("more-actions")) }
            try click(button("File actions…"))
            let field = app.textFields["media-long-edge"].firstMatch
            try await beginFilm("encoded-preview")
            try await capture("advanced-options")
            try click(field)
            try requireUnlocked()
            field.typeText("0")
            let invalid = app.staticTexts.matching(NSPredicate(format: "value CONTAINS '32,000' OR label CONTAINS '32,000'")).firstMatch
            XCTAssertTrue(invalid.waitForExistence(timeout: 4))
            XCTAssertFalse(button("Preview result").isEnabled)
            XCTAssertFalse(button("Export").isEnabled)
            try await capture("invalid-image-size")
            try click(field)
            try requireUnlocked()
            field.typeKey("a", modifierFlags: .command)
            try requireUnlocked()
            field.typeText("640")
            XCTAssertTrue(button("Export").isEnabled)
            try click(button("Preview result"))
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "value CONTAINS ' encoded' OR label CONTAINS ' encoded'")).firstMatch.waitForExistence(timeout: 6))
            try await capture("actual-preview")
            var openedPreset = false
            if scenario == "preset" || scenario == "all" {
                let preset = app.disclosureTriangles["Save as a ring preset"].firstMatch
                XCTAssertTrue(preset.waitForExistence(timeout: 5))
                try requireUnlocked()
                preset.coordinate(withNormalizedOffset: .init(dx: 0.025, dy: 0.5)).click()
                let nameField = app.textFields.matching(NSPredicate(format: "placeholderValue == %@ OR label == %@", "Client JPEG", "Preset name")).firstMatch
                openedPreset = nameField.waitForExistence(timeout: 2)
                if !openedPreset {
                    try marker("preset-expansion.requested")
                    openedPreset = nameField.waitForExistence(timeout: 8)
                }
                FileHandle.standardError.write(Data(("MORPH_ADVANCED_TRIANGLE " + String(describing: preset.value) + "\n").utf8))
                if openedPreset {
                    try click(nameField)
                    try requireUnlocked()
                    nameField.typeText("Client JPEG")
                    try click(button("Save and pin"))
                    FileHandle.standardError.write(Data("MORPH_ADVANCED_PRESET saved\n".utf8))
                } else {
                    FileHandle.standardError.write(Data("MORPH_ADVANCED_PRESET editor-not-accessible\n".utf8))
                }
            }
            try click(button("Export"))
            let result = folder.appendingPathComponent("Coastal contours.jpg")
            let end = ContinuousClock.now + .seconds(8)
            while !FileManager.default.fileExists(atPath: result.path), ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(100)) }
            let stream = try XCTUnwrap(CGImageSourceCreateWithURL(result as CFURL, nil))
            let raster = try XCTUnwrap(CGImageSourceCreateImageAtIndex(stream, 0, nil))
            XCTAssertEqual(raster.width, 640)
            XCTAssertEqual(try Data(contentsOf: input), original)
            try marker("encoded-preview.stop")
            if scenario != "media" {
                XCTAssertTrue(openedPreset, "The native disclosure arrow should expose the preset-name editor.")
            }

        }
        if scenario == "slides" || scenario == "all" {
            let doc = folder.appendingPathComponent("Coastal measurements.docx")
            let saved = try Data(contentsOf: doc)
            try await open(doc)
            if button("Close file actions").exists { try click(button("Close file actions")) }
            if !button("File actions…").exists { try click(button("more-actions")) }
            try click(button("File actions…"))
            let export = button("Export PowerPoint")
            guard export.waitForExistence(timeout: 8) else {
                throw NSError(domain: "Morph.QA", code: 2, userInfo: [NSLocalizedDescriptionKey: "The DOCX inspector did not present the slide editor."])
            }
            try await beginFilm("editable-slides")
            let mode = app.descendants(matching: .any).matching(identifier: "Presentation").firstMatch
            try click(mode)
            let style = app.popUpButtons.matching(NSPredicate(format: "value IN %@", ["Studio", "Paper"])).firstMatch
            if style.value as? String != "Studio" {
                try click(style)
                try click(app.menuItems["Studio"].firstMatch)
            }
            let title = app.textFields["slide-title-1"].firstMatch
            try click(title)
            try marker("title-edit.requested")
            let deadline = ContinuousClock.now + .seconds(10)
            while !FileManager.default.fileExists(atPath: folder.appendingPathComponent("title-edit.done").path), ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(70))
            }
            XCTAssertEqual(title.value as? String, "Coastal field briefing")
            try click(style)
            try click(app.menuItems["Paper"].firstMatch)
            XCTAssertEqual(title.value as? String, "Coastal field briefing")
            try click(button("Preview deck"))
            XCTAssertTrue(button("Open preview").waitForExistence(timeout: 18))
            try await capture("slide-outline")
            try click(export)
            let out = folder.appendingPathComponent("Coastal measurements.pptx")
            let finish = ContinuousClock.now + .seconds(8)
            while !FileManager.default.fileExists(atPath: out.path), ContinuousClock.now < finish { try await Task.sleep(for: .milliseconds(100)) }
            XCTAssertGreaterThan(try Data(contentsOf: out).count, 1000)
            XCTAssertEqual(try Data(contentsOf: doc), saved)
            try await Task.sleep(for: .milliseconds(550))
            try marker("editable-slides.stop")
        }
        if scenario == "settings" || scenario == "all" {
            if scenario == "settings" { try await open(folder.appendingPathComponent("Coastal contours.png")) }
            try click(button("show-activity"))
            try click(app.descendants(matching: .any).matching(identifier: "Options").firstMatch)
            // Scroll only the QA settings sheet. The persisted workflow is isolated by the launch argument.
            let ringScopes = NSPredicate(format: "value IN %@", ["Images", "PDFs", "Documents", "Mixed files"])
            let pinScope = app.popUpButtons.matching(ringScopes).firstMatch
            XCTAssertTrue(pinScope.waitForExistence(timeout: 5))
            let scrollArea = app.scrollViews.containing(ringScopes).firstMatch
            for _ in 0..<8 where !pinScope.isHittable {
                try requireUnlocked()
                scrollArea.scroll(byDeltaX: 0, deltaY: -140)
            }
            XCTAssertTrue(pinScope.isHittable)
            try await beginFilm("ring-settings")
            try await capture("ring-preferences")
            let pinned = app.staticTexts["1. Client JPEG"].firstMatch
            if pinned.exists {
                for _ in 0..<5 where !pinned.isHittable {
                    try requireUnlocked()
                    scrollArea.scroll(byDeltaX: 0, deltaY: -140)
                }
                if pinned.isHittable {
                    try requireUnlocked()
                    scrollArea.scroll(byDeltaX: 0, deltaY: -155)
                    try await capture("ring-pinned-preset")
                }
            }
            try marker("ring-settings.stop")
            try click(button("Done"))
        }
    }
}
