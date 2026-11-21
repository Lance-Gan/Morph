import AppKit
import ScreenCaptureKit
import SwiftUI
import XCTest
@testable import MorphApp

/// Capture only this process’s test window, including its own neutral backdrop.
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

    @available(macOS 14.4, *)
    private nonisolated static func captureWindow(number: Int, size: CGSize) async throws -> CGImage {
        let content = try await SCShareableContent.currentProcess
        let target = try XCTUnwrap(content.windows.first { Int($0.windowID) == number })
        let filter = SCContentFilter(desktopIndependentWindow: target)
        let config = SCStreamConfiguration()
        config.width = Int(size.width * 2)
        config.height = Int(size.height * 2)
        config.ignoreShadowsSingleWindow = true
        config.showsCursor = false
        // WindowServer can briefly reject a new stream while a previous capture is draining.
        var retries = 2
        while true {
            do { return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) }
            catch let error as SCStreamError where
                retries > 0 && (error.code == .internalError || error.code == .failedToStart) {
                retries -= 1
                try await Task.sleep(for: .milliseconds(400))
            }
        }
    }

    func testWindowArrowsAndDragCanSelectPetals() async throws {
        guard ProcessInfo.processInfo.environment["MORPH_PANEL_CAPTURE_DIR"] != nil else {
            throw XCTSkip("Requires a logged-in Mac for native pointer events.")
        }
        _ = NSApplication.shared
        let bounds = CGRect(x: 0, y: 0, width: 536, height: 374)
        let layout = PetalLayout(size: bounds.size, count: 4)
        var performed: [Int] = []
        let actions = (0..<4).map { i in
            PetalAction(id: "convert-" + String(i), title: "Format " + String(i), hint: "Save a copy.", symbol: "doc",
                        tint: .blue, key: Character(String(i + 1))) { performed.append(i) }
        }
        let sample = try PanelSample.create()
        defer { try? FileManager.default.removeItem(at: sample.deletingLastPathComponent()) }
        let window = ConversionWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let host = NSHostingView(rootView: PetalMenu(files: [sample], actions: actions))
        window.contentView = host
        host.frame = bounds
        window.makeKeyAndOrderFront(nil)
        window.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(350))

        func key(_ character: String, code: UInt16, flags: NSEvent.ModifierFlags = []) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                characters: character, charactersIgnoringModifiers: character, isARepeat: false, keyCode: code))
            window.sendEvent(event)
        }
        try key(String(UnicodeScalar(NSUpArrowFunctionKey)!), code: 126, flags: [.numericPad, .function])
        try key("\r", code: 36)
        XCTAssertEqual(performed, [0])
        performed.removeAll()

        func drag(through points: [CGPoint]) async throws {
            for (i, point) in points.enumerated() {
                let type: NSEvent.EventType = i == 0 ? .leftMouseDown : i == points.count - 1 ? .leftMouseUp : .leftMouseDragged
                let local = NSPoint(x: point.x, y: bounds.height - point.y)
                let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: local, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: i + 1, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
                window.sendEvent(event)
                try await Task.sleep(for: .milliseconds(45))
            }
        }
        let toward = CGPoint(x: layout.center.x, y: layout.center.y - 40)
        try await drag(through: [layout.center, toward, layout.center, layout.center])
        XCTAssertTrue(performed.isEmpty)
        try await drag(through: [layout.center, toward, layout.position(0), layout.position(0)])
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(performed, [0])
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
        let rect = CGRect(x: 0, y: 0, width: 580, height: 480)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)

        window.isReleasedWhenClosed = false
        window.setFrameOrigin(CGPoint(x: 40, y: 60))
        window.hasShadow = false
        defer { window.close() }

        func press(_ character: String, code: UInt16) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, characters: character, charactersIgnoringModifiers: character, isARepeat: false, keyCode: code))
            XCTAssertTrue(window.performKeyEquivalent(with: event))
        }

        func capture(_ name: String, _ scheme: ColorScheme, appearance: NSAppearance.Name? = nil,
                     afterOpening: () throws -> Void = {}) async throws {
            let backdrop = scheme == .dark
                ? [Color(red: 0.14, green: 0.19, blue: 0.21), Color(red: 0.11, green: 0.12, blue: 0.15)]
                : [Color(red: 0.76, green: 0.85, blue: 0.84), Color(red: 0.89, green: 0.91, blue: 0.92)]
            let view = NSHostingView(rootView: ZStack {
                LinearGradient(colors: backdrop, startPoint: .topLeading, endPoint: .bottomTrailing)
                PanelView(model: model)
            }.environment(\.colorScheme, scheme).frame(width: rect.width, height: rect.height))
            window.appearance = NSAppearance(named: appearance ?? (scheme == .dark ? .darkAqua : .aqua))
            window.contentView = view
            view.frame = rect
            view.layoutSubtreeIfNeeded()
            window.orderFront(nil)
            window.displayIfNeeded()
            try await Task.sleep(for: .milliseconds(380))
            try afterOpening()
            try await Task.sleep(for: .milliseconds(220))
            let bitmap: NSBitmapImageRep
            if #available(macOS 14.4, *) {
                let image = try await Self.captureWindow(number: window.windowNumber, size: rect.size)
                bitmap = NSBitmapImageRep(cgImage: image)
            } else {
                bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
                view.cacheDisplay(in: view.bounds, to: bitmap)
            }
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
        try await capture("compact-light", .light) { try press("m", code: 46) }
        try await capture("targets-high-contrast", .light, appearance: .accessibilityHighContrastAqua)
        try await capture("targets-dark", .dark)
        try press("1", code: 18)
        try await settle()
        XCTAssertEqual(model.phase, .done)
        let output = try XCTUnwrap(model.outputs.first)
        XCTAssertTrue(FileManager.default.fileExists(atPath: output.path))
        try await capture("result-light", .light)
    }
}
