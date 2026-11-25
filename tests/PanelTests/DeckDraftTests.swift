import ConversionCore
import CoreGraphics
import CoreText
import Foundation
import XCTest
@testable import MorphApp

final class DeckDraftTests: XCTestCase {
    private func firstSlideXML(in url: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-p", url.path, "ppt/slides/slide1.xml"]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let xml = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        return xml
    }

    @MainActor
    func testChangingSlideStyleKeepsReviewedTitlesAndRendersNewPalette() throws {
        let source = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("fixtures/advanced/Coastal measurements.docx")
        let original = try Data(contentsOf: source)
        var settings = ContentOptions(style: .studio, mode: .presentation)
        let request = PresentationEditor.OutlineRequest(files: [source], options: settings)
        settings.editedTitles = try ContentEngine().slideOutline(for: source, options: request.options)
        guard !settings.editedTitles.isEmpty else { return XCTFail("Expected an editable outline.") }
        settings.editedTitles[0] = "Coastal field briefing"
        let first = try DeckDraft(input: source, options: settings)
        let studioXML = try firstSlideXML(in: first.url)

        settings.style = .paper
        XCTAssertEqual(PresentationEditor.OutlineRequest(files: [source], options: settings), request)
        let second = try DeckDraft(input: source, options: settings)
        let paperXML = try firstSlideXML(in: second.url)
        XCTAssertTrue(studioXML.contains("<a:t>Coastal field briefing</a:t>"))
        XCTAssertTrue(paperXML.contains("<a:t>Coastal field briefing</a:t>"))
        XCTAssertTrue(studioXML.contains("<a:srgbClr val=\"153A40\"/>"))
        XCTAssertTrue(paperXML.contains("<a:srgbClr val=\"F9F7EF\"/>"))
        XCTAssertFalse(paperXML.contains("<a:srgbClr val=\"153A40\"/>"))
        XCTAssertEqual(try Data(contentsOf: source), original)

        settings.targetSlides += 1
        XCTAssertNotEqual(PresentationEditor.OutlineRequest(files: [source], options: settings), request)
        settings.mode = .faithful
        let faithful = PresentationEditor.OutlineRequest(files: [source], options: settings)
        settings.targetSlides += 1
        XCTAssertEqual(PresentationEditor.OutlineRequest(files: [source], options: settings), faithful)
        settings.density = .concise
        XCTAssertNotEqual(PresentationEditor.OutlineRequest(files: [source], options: settings), faithful)
    }

    func testValidatedEditablePreviewLivesOnlyAsLongAsItsOwner() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Morph-Draft-Test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("Field report.pdf")
        var rect = CGRect(x: 0, y: 0, width: 640, height: 400)
        let context = try XCTUnwrap(CGContext(source as CFURL, mediaBox: &rect, nil))
        context.beginPDFPage(nil)
        for (line, y, size) in [("Marsh monitoring", 360, 24), ("Reeds occupied three of four plots.", 300, 12)] {
            let font = CTFontCreateWithName("Helvetica" as CFString, CGFloat(size), nil)
            let string = NSAttributedString(string: line, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
            context.textPosition = CGPoint(x: 40, y: y)
            CTLineDraw(CTLineCreateWithAttributedString(string), context)
        }
        context.endPDFPage()
        context.closePDF()
        let bytes = try Data(contentsOf: source)
        var options = ContentOptions()
        options.editedTitles = try ContentEngine().slideOutline(for: source, options: options)
        XCTAssertFalse(options.editedTitles.isEmpty)
        options.editedTitles[0] = "Revised marsh survey"
        var draft: DeckDraft? = try DeckDraft(input: source, options: options)
        let url = try XCTUnwrap(draft?.url)
        XCTAssertNotEqual(url.deletingLastPathComponent(), folder)
        XCTAssertEqual(draft?.byteCount, Int64(try Data(contentsOf: url).count))
        let xml = try firstSlideXML(in: url)
        XCTAssertTrue(xml.contains("<a:t>Revised marsh survey</a:t>"))
        draft = nil
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path))
        XCTAssertEqual(try Data(contentsOf: source), bytes)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [source.lastPathComponent])
    }
}
