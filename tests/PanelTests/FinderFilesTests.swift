import AppKit
import XCTest
@testable import MorphApp

final class FinderFilesTests: XCTestCase {
    @MainActor func testPasteboardPreservesOrderedSelectionAndRejectsWebLinks() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let files = ["Two words", "辰 & star"].map { URL(fileURLWithPath: "/tmp/" + $0) }
        XCTAssertTrue(board.writeObjects(files as [NSURL]))
        XCTAssertEqual(FinderFiles.urls(from: board), files)
        board.clearContents()
        XCTAssertTrue(board.writeObjects([NSURL(string: "https://example.org/")!]))
        XCTAssertTrue(FinderFiles.urls(from: board).isEmpty)
    }
}
