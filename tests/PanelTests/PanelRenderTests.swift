import AppKit
import SwiftUI
import XCTest
@testable import MorphApp

/// Opt in on a logged-in Mac to render only Morph's views. No desktop capture or AX access.
@MainActor
final class PanelRenderTests: XCTestCase {
    func testMenuBarButtonOpensAndReopensWindow() throws {
        guard ProcessInfo.processInfo.environment["MORPH_PANEL_CAPTURE_DIR"] != nil else {
            throw XCTSkip("Requires a logged-in Mac for menu bar verification.")
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        let item = delegate.makeStatusItem()
        defer { NSStatusBar.system.removeStatusItem(item) }
        let button = try XCTUnwrap(item.button)
        XCTAssertNotNil(button.image)
        button.performClick(nil)
        let window = try XCTUnwrap(app.windows.first { $0.delegate === delegate })
        defer { window.close() }
        XCTAssertTrue(window.isVisible)
        let escape = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53))
        window.sendEvent(escape)
        XCTAssertFalse(window.isVisible)
        button.performClick(nil)
        XCTAssertTrue(window.isVisible)
        print("Verified native menu bar button on Mac with \(NSScreen.screens.count) active display(s).")
    }

    func testNumberKeyAndCaptureAppearances() async throws {
        guard let path = ProcessInfo.processInfo.environment["MORPH_PANEL_CAPTURE_DIR"], !path.isEmpty else {
            throw XCTSkip("Set MORPH_PANEL_CAPTURE_DIR to save window-only captures on a Mac.")
        }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
            .appendingPathComponent("panel-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        print("Morph panel captures: " + directory.path)
        _ = NSApplication.shared
        let model = PanelModel()
        let rect = CGRect(x: 0, y: 0, width: 510, height: 430)
        let window = NSWindow(contentRect: rect, styleMask: [.titled], backing: .buffered, defer: false)

        func capture(_ name: String, _ scheme: ColorScheme) async throws {
            let view = NSHostingView(rootView: PanelView(model: model).environment(\.colorScheme, scheme)
                .frame(width: rect.width, height: rect.height))
            window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
            window.contentView = view
            view.frame = rect
            view.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(150))
            let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
            view.cacheDisplay(in: view.bounds, to: bitmap)
            let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            try data.write(to: directory.appendingPathComponent(name + ".png"), options: .withoutOverwriting)
        }

        func settle() async throws {
            let end = ContinuousClock.now + .seconds(6)
            while model.isBusy && ContinuousClock.now < end {
                try await Task.sleep(for: .milliseconds(10))
            }
            XCTAssertFalse(model.isBusy)
        }

        try await capture("empty-light", .light)
        model.trySample()
        try await settle()
        let sample = try XCTUnwrap(model.files.first)
        defer { try? FileManager.default.removeItem(at: sample.deletingLastPathComponent()) }
        XCTAssertEqual(model.phase, .ready)
        try await capture("targets-light", .light)
        try await capture("targets-dark", .dark)
        let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: "1", charactersIgnoringModifiers: "1", isARepeat: false, keyCode: 18))
        XCTAssertTrue(window.performKeyEquivalent(with: key))
        try await settle()
        XCTAssertEqual(model.phase, .done)
        let output = try XCTUnwrap(model.outputs.first)
        XCTAssertTrue(FileManager.default.fileExists(atPath: output.path))
        try await capture("result-light", .light)
    }
}
