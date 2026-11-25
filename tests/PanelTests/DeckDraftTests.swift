import ConversionCore
import CoreGraphics
import CoreText
import Foundation
import XCTest
@testable import MorphApp

final class DeckDraftTests: XCTestCase {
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
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        task.arguments = ["-p", url.path, "ppt/slides/slide1.xml"]
        let pipe = Pipe()
        task.standardOutput = pipe
        try task.run()
        let xml = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        task.waitUntilExit()
        XCTAssertEqual(task.terminationStatus, 0)
        XCTAssertTrue(xml.contains("<a:t>Revised marsh survey</a:t>"))
        draft = nil
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path))
        XCTAssertEqual(try Data(contentsOf: source), bytes)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [source.lastPathComponent])
    }
}
