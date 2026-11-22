import AppKit
import Carbon
import XCTest
@testable import MorphApp

final class FinderShortcutTests: XCTestCase {
    func testReadsOnlySelectionAndSelectedItemURLsInFinderOrder() throws {
        let first = URL(fileURLWithPath: "/tmp/Morph Sample 01.png")
        let second = URL(fileURLWithPath: "/tmp/Morph-% #海.jpg")
        let selection = NSAppleEventDescriptor.list()
        selection.insert(.init(fileURL: first), at: 1)
        let item = NSAppleEventDescriptor.record()
        item.setDescriptor(.init(typeCode: OSType(cFile)), forKeyword: AEKeyword(keyAEDesiredClass))
        selection.insert(try XCTUnwrap(item.coerce(toDescriptorType: typeObjectSpecifier)), at: 2)
        var queried = [OSType]()
        let urls = try FinderSelectionReader.selectedURLs { object in
            XCTAssertEqual(object.descriptorType, typeObjectSpecifier)
            XCTAssertEqual(object.forKeyword(AEKeyword(keyAEKeyForm))?.enumCodeValue, OSType(formPropertyID))
            let property = try XCTUnwrap(object.forKeyword(AEKeyword(keyAEKeyData))?.typeCodeValue)
            queried.append(property)
            let container = try XCTUnwrap(object.forKeyword(AEKeyword(keyAEContainer)))
            if property == 0x73656C65 {
                XCTAssertEqual(container.descriptorType, typeNull)
                return selection
            }
            XCTAssertEqual(container.descriptorType, typeObjectSpecifier)
            return .init(string: second.absoluteString)
        }
        XCTAssertEqual(queried, [0x73656C65, 0x7055524C])
        XCTAssertEqual(urls, [first, second])
    }

    func testRejectsEmptySelectionAndAnUnresolvableMemberWithoutPartialDelivery() {
        XCTAssertThrowsError(try FinderSelectionReader.selectedURLs { _ in .list() }) { error in
            XCTAssertTrue(error.localizedDescription.contains("Select a file"))
        }
        let selection = NSAppleEventDescriptor.list()
        selection.insert(.init(fileURL: URL(fileURLWithPath: "/tmp/Synthetic.pdf")), at: 1)
        selection.insert(.null(), at: 2)
        XCTAssertThrowsError(try FinderSelectionReader.selectedURLs { object in
            object.forKeyword(AEKeyword(keyAEKeyData))?.typeCodeValue == 0x73656C65
                ? selection : .init(string: "https://example.invalid/Synthetic.pdf")
        })
        XCTAssertNil(FinderSelectionReader.localURL(in: .init(string: "file://remote.invalid/path")))
        XCTAssertNil(FinderSelectionReader.localURL(in: .init(string: "relative/path")))
        XCTAssertNil(FinderSelectionReader.localURL(in: .init(string: "file://user@localhost/not-selected")))
        XCTAssertNil(FinderSelectionReader.localURL(in: .init(string: "file:///tmp/file?other")))
    }
}
