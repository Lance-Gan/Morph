import AppKit
import CoreText
import XCTest
@testable import MorphApp

final class RecognizedTextClipboardTests: XCTestCase {
    @MainActor func testCopiesCompletedSelectionAndLeavesPreviousTextOnFailureOrDismissal() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Morph-OCR-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = folder.appendingPathComponent("Survey.pdf")
        let lines = ["Coastal field survey", "Marsh water levels"]
        var bounds = CGRect(x: 0, y: 0, width: 520, height: 140)
        let context = try XCTUnwrap(CGContext(source as CFURL, mediaBox: &bounds, nil))
        for line in lines {
            context.beginPDFPage(nil)
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(bounds)
            let label = NSAttributedString(string: line, attributes: [.font: NSFont.systemFont(ofSize: 32), .foregroundColor: NSColor.black])
            context.textPosition = CGPoint(x: 24, y: 58)
            CTLineDraw(CTLineCreateWithAttributedString(label), context)
            context.endPDFPage()
        }
        context.closePDF()
        let original = try Data(contentsOf: source)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        XCTAssertTrue(board.setString("Earlier copy", forType: .string))
        let previousGeneration = board.changeCount

        // A failed batch or a dismissed inspector must leave the last copy available.
        do {
            _ = try await copyRecognizedText([source, folder.appendingPathComponent("missing.pdf")], to: board) { true }
            XCTFail("A selection with a missing file should fail.")
        } catch {
            XCTAssertEqual(board.changeCount, previousGeneration)
        }
        do {
            _ = try await copyRecognizedText([source], to: board) { false }
            XCTFail("A dismissed request should cancel.")
        } catch is CancellationError {
            XCTAssertEqual(board.changeCount, previousGeneration)
        }
        XCTAssertEqual(board.string(forType: .string), "Earlier copy")

        let copied = try await copyRecognizedText([source], to: board) { true }
        XCTAssertTrue(copied)
        XCTAssertEqual(board.string(forType: .string)?.lowercased(), lines.joined(separator: "\n\n").lowercased())
        XCTAssertEqual(try Data(contentsOf: source), original)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["Survey.pdf"])
    }
}
