import AppKit
import ConversionCore
import ImageIO
import PDFKit
import XCTest
@testable import MorphApp

@MainActor
final class InPlaceOverlayTests: XCTestCase {
    private func until(_ ready: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !ready() && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(3)) }
        XCTAssertTrue(ready())
    }

    func testReceiptCopiesPublishedFileURLsAndPreservesClipboardIfOneWasMoved() async throws {
        let screen = try XCTUnwrap(NSScreen.main)
        _ = NSApplication.shared
        let input = try PanelSample.create()
        let folder = input.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: folder) }
        let second = folder.appendingPathComponent("Second.png")
        try FileManager.default.copyItem(at: input, to: second)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let model = PanelModel()
        let overlay = InPlaceOverlay(model: model, filePasteboard: board)
        defer { overlay.dismiss() }

        for run in 1...2 {
            overlay.show([input, second], at: CGPoint(x: screen.frame.midX, y: screen.frame.midY), trigger: .shortcut)
            try await until { overlay.state.formats.contains(.jpeg) }
            overlay.state.select(.jpeg)
            try await until { overlay.state.compactReceipt && overlay.state.outputs.count == 2 }
            let outputs = overlay.state.outputs
            if run == 1 {
                overlay.state.resultAction(.copy)
                let copied = try XCTUnwrap(board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])
                XCTAssertEqual(copied.map(\.standardizedFileURL.path), outputs.map(\.standardizedFileURL.path))
                for file in copied {
                    let image = try XCTUnwrap(CGImageSourceCreateWithURL(file as CFURL, nil))
                    XCTAssertNotNil(CGImageSourceCreateImageAtIndex(image, 0, nil))
                }
                XCTAssertNil(overlay.state.message)
            } else {
                try FileManager.default.moveItem(at: outputs[1], to: folder.appendingPathComponent("Moved.jpg"))
                let previousGeneration = board.changeCount
                overlay.state.resultAction(.copy)
                XCTAssertEqual(board.changeCount, previousGeneration)
                XCTAssertEqual(overlay.state.message, "The saved file is no longer at its original location.")
            }
        }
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
        XCTAssertTrue(overlay.state.compactReceipt)
        XCTAssertEqual(overlay.state.outputs, [output])
        XCTAssertFalse(panel.ignoresMouseEvents)
        XCTAssertEqual(panel.frame.size, InPlaceRingLayout.receiptSize)

        // A completed job switches the existing nonactivating window to a receipt.
        // A second selection must restore its keyboard role without opening the workbench.
        XCTAssertFalse(panel.canBecomeKey)
        XCTAssertFalse(panel.isKeyWindow)
        overlay.show([input], at: edge, trigger: .shortcut)
        try await until { overlay.state.formats.contains(.jpeg) }
        XCTAssertTrue(overlay.panel === panel)
        XCTAssertTrue(panel.canBecomeKey)
        XCTAssertEqual(panel.frame.size, InPlaceRingLayout.size)
        panel.sendEvent(event)
        try await until { model.jobs.count == 2 && model.jobs.allSatisfy { $0.status == .completed } }
        let saved = model.jobs.flatMap(\.outputs)
        XCTAssertEqual(Set(saved).count, 2)
        for item in saved {
            let image = try XCTUnwrap(CGImageSourceCreateWithURL(item as CFURL, nil))
            XCTAssertNotNil(CGImageSourceCreateImageAtIndex(image, 0, nil))
        }
        XCTAssertEqual(try Data(contentsOf: input), bytes)
    }

    func testMixedSelectionExportsOnlySharedFormatThroughTheRing() async throws {
        guard let screen = NSScreen.main else { throw XCTSkip("Requires a WindowServer session.") }
        _ = NSApplication.shared
        let png = try PanelSample.create()
        defer { try? FileManager.default.removeItem(at: png.deletingLastPathComponent()) }
        let jpeg = try ConversionEngine().convert(png, to: .jpeg)
        let originals = try [png, jpeg].map { try Data(contentsOf: $0) }
        let model = PanelModel()
        let overlay = InPlaceOverlay(model: model)
        defer { overlay.dismiss() }
        let point = CGPoint(x: screen.visibleFrame.midX, y: screen.visibleFrame.midY)
        overlay.show([png, jpeg], at: point, trigger: .shortcut)
        try await until { !overlay.state.formats.isEmpty }
        XCTAssertEqual(overlay.state.formats, [.pdf])
        overlay.state.select(.jpeg)
        XCTAssertTrue(model.jobs.isEmpty)
        overlay.state.select(.pdf)
        try await until { model.jobs.first?.status == .completed }
        let outputs = try XCTUnwrap(model.jobs.first?.outputs)
        XCTAssertEqual(Set(outputs).count, 2)
        for url in outputs { XCTAssertEqual(PDFDocument(url: url)?.pageCount, 1) }
        XCTAssertEqual(try [png, jpeg].map { try Data(contentsOf: $0) }, originals)
    }

    func testMediaSelectionWithoutSharedQuickFormatOpensAdvancedWithComma() async throws {
        guard let screen = NSScreen.main else { throw XCTSkip("Requires WindowServer.") }
        let input = try PanelSample.create()
        defer { try? FileManager.default.removeItem(at: input.deletingLastPathComponent()) }
        let onePage = try ConversionEngine().convert(input, to: .pdf)
        let document = try XCTUnwrap(PDFDocument(url: onePage))
        document.insert(try XCTUnwrap(document.page(at: 0)?.copy() as? PDFPage), at: 1)
        let multi = input.deletingLastPathComponent().appendingPathComponent("Two pages.pdf")
        XCTAssertTrue(document.write(to: multi))
        let model = PanelModel()
        let overlay = InPlaceOverlay(model: model)
        defer { overlay.dismiss() }
        var selected: [URL] = []
        overlay.onAdvanced = { urls, _ in selected = urls }
        let point = CGPoint(x: screen.frame.midX, y: screen.frame.midY)
        for comma in [",", "，"] {
            selected = []
            overlay.show([multi, input], at: point, trigger: .shortcut)
            try await until { overlay.state.offersAdvanced }
            XCTAssertTrue(overlay.state.formats.isEmpty)
            let panel = try XCTUnwrap(overlay.panel)
            func event(_ modifiers: NSEvent.ModifierFlags) throws -> NSEvent {
                try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                    timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: comma,
                    charactersIgnoringModifiers: comma, isARepeat: false, keyCode: 43))
            }
            for modifier: NSEvent.ModifierFlags in [.command, .control, .option] {
                XCTAssertFalse(overlay.key(try event(modifier)))
                XCTAssertTrue(selected.isEmpty)
                XCTAssertTrue(panel.isVisible)
            }
            panel.sendEvent(try event([]))
            XCTAssertEqual(selected, [multi, input])
            XCTAssertFalse(panel.isVisible)
        }
        XCTAssertTrue(model.jobs.isEmpty)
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
        let panel = try XCTUnwrap(overlay.panel)
        XCTAssertTrue(panel.canBecomeKey)
        XCTAssertFalse(panel.isKeyWindow, "Showing the drag target alone must preserve key focus.")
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
        XCTAssertFalse(panel.canBecomeKey)
    }
}
