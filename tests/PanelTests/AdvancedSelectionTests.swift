import ConversionCore
import CoreGraphics
import Foundation
import XCTest
@testable import MorphApp

final class AdvancedSelectionTests: XCTestCase {
    private func pdf(in directory: URL, pages: Int) throws -> URL {
        let url = directory.appendingPathComponent("Generated \(pages).pdf")
        var box = CGRect(x: 0, y: 0, width: 160, height: 80)
        let context = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &box, nil))
        for _ in 0..<pages {
            context.beginPDFPage(nil)
            context.fill(CGRect(x: 10, y: 10, width: 20, height: 20))
            context.endPDFPage()
        }
        context.closePDF()
        return url
    }

    func testInspectedPagesGateOCRAndMergeWithoutHidingValidPDFTools() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let image = try PanelSample.create()
        defer { try? FileManager.default.removeItem(at: image.deletingLastPathComponent()) }
        let short = try pdf(in: directory, pages: 159)
        let limit = try pdf(in: directory, pages: 160)
        let long = try pdf(in: directory, pages: 161)
        let largest = try pdf(in: directory, pages: 1000)

        XCTAssertTrue(try PanelModel.inspectSelection([limit]).operations.contains(.text))
        XCTAssertEqual(try PanelModel.inspectSelection([long]).operations, [.pages, .extract])
        XCTAssertThrowsError(try MediaEngine().recognizedText([long]))
        XCTAssertEqual(try PanelModel.inspectSelection([short, image]).operations, [.merge, .text])
        XCTAssertEqual(try PanelModel.inspectSelection([limit, image]).operations, [.merge])

        let mixed = try PanelModel.inspectSelection([largest, image])
        XCTAssertFalse(mixed.hasAdvanced)
        XCTAssertTrue(mixed.formats.isEmpty)
        let largestSingle = try PanelModel.inspectSelection([largest])
        XCTAssertEqual(largestSingle.operations, [.pages, .extract])
    }

    @MainActor
    func testOversizedImageSelectionKeepsQuickFormatWithoutApplyingResizePin() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = try PanelSample.create()
        defer { try? FileManager.default.removeItem(at: source.deletingLastPathComponent()) }
        let inputs = try (0...160).map { index in
            let url = directory.appendingPathComponent("Image \(index).png")
            try FileManager.default.linkItem(at: source, to: url)
            return url
        }
        let capabilities = try PanelModel.inspectSelection(inputs)
        XCTAssertEqual(capabilities.scope, .images)
        XCTAssertTrue(capabilities.formats.contains(.jpeg))
        XCTAssertFalse(capabilities.hasAdvanced)
        let model = PanelModel()
        let overlay = InPlaceOverlay(model: model)
        overlay.state.formats = capabilities.formats
        overlay.state.offersAdvanced = capabilities.hasAdvanced
        let jpegIndex = try XCTUnwrap(capabilities.formats.firstIndex(of: .jpeg))
        let count = InPlaceRingLayout.visibleCount(capabilities.formats)
        XCTAssertEqual(overlay.dropTarget(at: InPlaceRingLayout.position(for: jpegIndex, count: count)), .format(jpegIndex))
        let advanced = InPlaceRingLayout.advancedZone(for: count)
        XCTAssertNil(overlay.dropTarget(at: CGPoint(x: advanced.midX, y: advanced.midY)))
        XCTAssertNil(overlay.dropTarget(at: InPlaceRingLayout.center))
        model.setQueuePaused(true)
        model.saveImagePreset(name: "Tiny JPEG", recipe: MediaRecipe(encoding: .jpeg, longEdge: 100), directory: nil)
        XCTAssertEqual(model.ringTitle(for: .jpeg, scope: .images, inputCount: 160), "Tiny JPEG")
        XCTAssertEqual(model.ringTitle(for: .jpeg, scope: .images, inputCount: inputs.count), OutputFormat.jpeg.panelTitle)
        XCTAssertTrue(model.ringFormats(capabilities.formats, scope: .images, inputCount: inputs.count).contains(.jpeg))
        _ = try XCTUnwrap(model.enqueueOverlay(inputs, format: .jpeg, scope: .images))
        let job = try XCTUnwrap(model.jobs.first)
        XCTAssertNil(job.media)
        XCTAssertEqual(job.inputs, inputs)
        await model.finishForTermination()
    }
}
