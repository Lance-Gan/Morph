import AppKit
import Darwin
import ImageIO
import UniformTypeIdentifiers
import XCTest

final class OtherAppDragTests: XCTestCase {
    @MainActor func testAlternateSource() async throws {
        continueAfterFailure = false
        let env = ProcessInfo.processInfo.environment
        let root = try XCTUnwrap(env["MORPH_OTHER_ROOT"]).withURL
        let lab = try XCTUnwrap(env["MORPH_OTHER_LAB"]).withURL
        let expected = try XCTUnwrap(env["MORPH_TESTED_BUNDLE"]).withURL.resolvingSymlinksInPath()
        let interrupted = root.appendingPathComponent("system-ui-interrupted")
        guard !FileManager.default.fileExists(atPath: interrupted.path) else {
            throw XCTSkip("A system dialog interrupted this isolated test run.")
        }
        addUIInterruptionMonitor(withDescription: "Stop the dedicated runner before interacting with any dialog") { _ in
            // XCTest appends system handlers underneath user handlers. Never return to the
            // framework from this interruption and never send any event to its UI element.
            FileHandle.standardError.write(Data("MORPH_QA_STOP_SYSTEM_UI\n".utf8))
            try? Data().write(to: interrupted)
            Darwin._exit(78)
        }

        _ = try XCTUnwrap(NSRunningApplication.runningApplications(withBundleIdentifier: "app.morph.local").first {
            $0.bundleURL?.resolvingSymlinksInPath().path == expected.path
        })
        let fixture = root.appendingPathComponent("Sample.heic")
        let original = try Data(contentsOf: fixture)
        let source = XCUIApplication(url: lab)
        let overlayWindow = XCUIApplication(bundleIdentifier: "app.morph.local").windows["Morph File Actions"]
        var cases = [("text", "window"), ("promise", "window"), ("file", "window"), ("file", "full")]
        if env["MORPH_OTHER_REPEAT_ONLY"] == "1" { cases = [("file", "repeat")] }
        if env["MORPH_OTHER_BATCH_ONLY"] == "1" { cases = [("batch", "window")] }
        defer { source.terminate() }
        for (kind, mode) in cases {
            source.launchEnvironment = ["MORPH_SOURCE_KIND": kind, "MORPH_SOURCE_ROOT": root.path, "MORPH_SOURCE_MODE": mode]
            source.launch()
            let window = source.windows["Morph Drag Lab"]
            XCTAssertTrue(window.waitForExistence(timeout: 8))
            let senderPID = try XCTUnwrap(NSRunningApplication.runningApplications(withBundleIdentifier: "app.morph.qa.dragsource")
                .first { $0.bundleURL?.resolvingSymlinksInPath().path == lab.resolvingSymlinksInPath().path }?.processIdentifier)
            let trace = root.appendingPathComponent("sender-" + kind + "-" + mode + ".txt")
            let message = mode == "full" ? "native full screen entered" : "window ready"
            func logged(_ message: String) -> Bool {
                (try? String(contentsOf: trace, encoding: .utf8).contains(message)) == true
            }
            let waitForSource = ContinuousClock.now + .seconds(5)
            while !logged(message), ContinuousClock.now < waitForSource { try await Task.sleep(for: .milliseconds(80)) }
            XCTAssertTrue(logged(message))
            XCTAssertEqual(NSWorkspace.shared.frontmostApplication?.processIdentifier, senderPID)
            let lastOutput = kind == "batch" ? "Batch-161.png" : (mode == "full" ? "Sample (2).png" : "Sample.png")
            let png = root.appendingPathComponent(lastOutput)
            XCTAssertFalse(FileManager.default.fileExists(atPath: png.path))
            let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.50, dy: 0.52))
            // The drag is centered safely inside the synthetic window. The HEIC target PNG is southeast.
            let finish = start.withOffset(CGVector(dx: 114, dy: 52))
            if mode == "repeat" {
                let center = start.withOffset(CGVector(dx: 26, dy: 10))
                XCUIElement.perform(withKeyModifiers: .shift) {
                    start.click(forDuration: 0.2, thenDragTo: center, withVelocity: .init(rawValue: 30), thenHoldForDuration: 0.75)
                }
                XCTAssertTrue(logged("ended operation=0"), "Center release cancels the source drag.")
                XCTAssertFalse(FileManager.default.fileExists(atPath: png.path))
                XCTAssertFalse(overlayWindow.exists, "The canceled ring should be gone.")
                print("OTHER_APP_CENTER canceled=true fileWritten=false panelAfterRelease=false")
            }
            XCUIElement.perform(withKeyModifiers: .shift) {
                start.click(forDuration: 0.2, thenDragTo: finish, withVelocity: .init(rawValue: 75), thenHoldForDuration: 0.8)
            }
            let suppliesFiles = kind == "file" || kind == "batch"
            let end = ContinuousClock.now + .seconds(kind == "batch" ? 30 : (suppliesFiles ? 8 : 2))
            while !logged("ended operation=") || (suppliesFiles && !FileManager.default.fileExists(atPath: png.path)) {
                if ContinuousClock.now >= end { break }
                try await Task.sleep(for: .milliseconds(100))
            }
            XCTAssertTrue(logged("began kind=" + kind + " fileURL=" + (suppliesFiles ? "true" : "false")))
            XCTAssertTrue(logged("ended operation="))
            XCTAssertEqual(try Data(contentsOf: fixture), original)
            let focus = NSWorkspace.shared.frontmostApplication?.processIdentifier == senderPID
            print("OTHER_APP_QA kind=\(kind) space=\(mode) frontRetained=\(focus) \((try String(contentsOf: trace, encoding: .utf8)).replacingOccurrences(of: "\n", with: ", "))")
            XCTAssertTrue(focus)
            if suppliesFiles {
                let outputs = kind == "batch" ? (1...161).map { root.appendingPathComponent("Batch-\($0).png") } : [png]
                for output in outputs {
                    if kind == "batch" {
                        XCTAssertEqual(try Data(contentsOf: output.deletingPathExtension().appendingPathExtension("heic")), original)
                    }
                    let data = try Data(contentsOf: output)
                    let decoded = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
                    let raster = try XCTUnwrap(CGImageSourceCreateImageAtIndex(decoded, 0, nil))
                    XCTAssertEqual(CGImageSourceGetType(decoded) as String?, UTType.png.identifier)
                    XCTAssertEqual([raster.width, raster.height], [64, 32])
                    XCTAssertEqual(CGImageSourceGetStatusAtIndex(decoded, 0), .statusComplete)
                }
                XCTAssertTrue(logged("ended operation=1"))
            } else {
                XCTAssertFalse(FileManager.default.fileExists(atPath: png.path))
                XCTAssertTrue(logged("ended operation=0"))
                XCTAssertFalse(overlayWindow.exists)
            }
            if mode == "repeat" {
                let files = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
                XCTAssertEqual(files.filter { $0.pathExtension == "png" }.map(\.lastPathComponent), ["Sample.png"])
                try await Task.sleep(for: .milliseconds(3600))
                XCTAssertFalse(overlayWindow.exists, "The completion capsule must expire.")
                XCTAssertEqual(NSWorkspace.shared.frontmostApplication?.processIdentifier, senderPID)
                print("OTHER_APP_REPEAT outputs=1 dimensions=64x32 panelAfterCompletion=false focusRetained=true")
            }
            source.terminate()
            // Let the completion capsule expire before the next independent drag.
            if kind == "file" && mode != "repeat" { try await Task.sleep(for: .milliseconds(3400)) }
        }
    }
}

private extension String {
    var withURL: URL { URL(fileURLWithPath: self) }
}
