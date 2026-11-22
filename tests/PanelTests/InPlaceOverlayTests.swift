import AppKit
import ConversionCore
import ImageIO
import XCTest
@testable import MorphApp

@MainActor
final class InPlaceOverlayTests: XCTestCase {
    private func until(_ ready: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !ready() && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(3)) }
        XCTAssertTrue(ready())
    }

    func testIndependentPanelKeyboardExportAndSafeRepeatedTrigger() async throws {
        guard let screen = NSScreen.main else { throw XCTSkip("Requires a WindowServer session.") }
        _ = NSApplication.shared
        let input = try PanelSample.create()
        defer { try? FileManager.default.removeItem(at: input.deletingLastPathComponent()) }
        let bytes = try Data(contentsOf: input)
        let model = PanelModel()
        let overlay = InPlaceOverlay(model: model)
        defer { overlay.dismiss() }
        let edge = CGPoint(x: screen.visibleFrame.minX + 4, y: screen.visibleFrame.maxY - 4)
        var samples: [Double] = []
        for _ in 0..<6 {
            let start = ProcessInfo.processInfo.systemUptime
            overlay.show([input, input], at: edge, trigger: .shortcut)
            try await until { overlay.state.formats.contains(.jpeg) }
            samples.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
            XCTAssertTrue(try XCTUnwrap(overlay.panel).styleMask.contains(.nonactivatingPanel))
            XCTAssertTrue(screen.visibleFrame.contains(try XCTUnwrap(overlay.panel).frame))
            XCTAssertEqual(model.phase, .empty)
            XCTAssertEqual(overlay.state.name, input.lastPathComponent)
            overlay.dismiss()
        }
        samples.sort()
        print("Native overlay setup-to-decoded-target latency ms: \(samples)")
        overlay.show([input], at: edge, trigger: .shortcut)
        try await until { overlay.state.formats.contains(.jpeg) }
        let panel = try XCTUnwrap(overlay.panel)
        let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: panel.windowNumber, context: nil, characters: "1", charactersIgnoringModifiers: "1", isARepeat: false, keyCode: 18))
        panel.sendEvent(event)
        panel.sendEvent(event)
        try await until { model.jobs.first?.status == .completed }
        XCTAssertEqual(model.jobs.count, 1)
        XCTAssertEqual(model.files, [])
        let output = try XCTUnwrap(model.jobs.first?.outputs.first)
        let decoded = try XCTUnwrap(CGImageSourceCreateWithURL(output as CFURL, nil))
        XCTAssertNotNil(CGImageSourceCreateImageAtIndex(decoded, 0, nil))
        XCTAssertEqual(try Data(contentsOf: input), bytes)
        XCTAssertTrue(overlay.state.message?.contains(output.lastPathComponent) == true)
    }

    func testStaleDetectionAndDragReleaseLeaveNoJobOrVisibleRing() async throws {
        guard let screen = NSScreen.main else { throw XCTSkip("Requires a WindowServer session.") }
        _ = NSApplication.shared
        let input = try PanelSample.create()
        defer { try? FileManager.default.removeItem(at: input.deletingLastPathComponent()) }
        let model = PanelModel()
        let overlay = InPlaceOverlay(model: model)
        defer { overlay.dismiss() }
        let p = CGPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY)
        overlay.show([input], at: p, trigger: .drag)
        overlay.dragEnded()
        try await until { overlay.panel?.isVisible == false }
        overlay.show([input], at: p, trigger: .shortcut)
        overlay.dismiss()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(overlay.state.formats.isEmpty)
        XCTAssertTrue(model.jobs.isEmpty)
        let remote = try XCTUnwrap(URL(string: "https://example.org/picture.png"))
        overlay.show([input, remote], at: p, trigger: .drag)
        XCTAssertTrue(overlay.state.formats.isEmpty)
        XCTAssertEqual(overlay.state.message, "Choose local files in Finder.")
    }
}
