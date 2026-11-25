import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import XCTest
import ConversionCore

final class MediaPreviewPixelTests: XCTestCase {
    private let engine = MediaEngine()
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("Morph-pixel-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    private func bitmap(width: Int, height: Int) throws -> CGContext {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let flags = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        return try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                       bytesPerRow: width * 4, space: space, bitmapInfo: flags))
    }

    private func pixels(_ image: CGImage) throws -> Data {
        let context = try bitmap(width: image.width, height: image.height)
        context.setBlendMode(.copy)
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return Data(bytes: try XCTUnwrap(context.data), count: context.bytesPerRow * image.height)
    }

    private func checkPixel(_ data: Data, width: Int, x: Int, y: Int, expected: [Int],
                            tolerance: Int, file: StaticString = #filePath, line: UInt = #line) {
        let offset = 4 * (y * width + x)
        let actual = data[offset..<(offset + 4)].map(Int.init)
        for (value, target) in zip(actual, expected) {
            XCTAssertLessThanOrEqual(abs(value - target), tolerance,
                                     "Pixel (\(x), \(y)): expected \(expected), received \(actual)", file: file, line: line)
        }
    }

    private func comparePreview(_ preview: MediaPreview, with output: URL, encoding: MediaEncoding) throws -> Data {
        let stream = try XCTUnwrap(CGImageSourceCreateWithURL(output as CFURL, nil))
        XCTAssertEqual(CGImageSourceGetType(stream) as String?, (encoding == .png ? UTType.png : .jpeg).identifier)
        let delivered = try XCTUnwrap(CGImageSourceCreateImageAtIndex(stream, 0, nil))
        XCTAssertEqual([delivered.width, delivered.height], [preview.width, preview.height])
        // Both fixtures are smaller than the 1100 px preview cap. Compare every pixel at native size.
        XCTAssertEqual([delivered.width, delivered.height], [preview.after.width, preview.after.height])
        XCTAssertEqual(try output.resourceValues(forKeys: [.fileSizeKey]).fileSize, preview.byteCount)
        let rgba = try pixels(delivered)
        XCTAssertEqual(try pixels(preview.after), rgba, "Displayed pixels differ from the independently decoded output")
        return rgba
    }

    func testReorderedPDFPagePreviewsMatchPublishedRasterContent() throws {
        let input = folder.appendingPathComponent("Three colors.pdf")
        var bounds = CGRect(x: 0, y: 0, width: 64, height: 40)
        let pdf = try XCTUnwrap(CGContext(input as CFURL, mediaBox: &bounds, nil))
        let colors = [CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1),
                      CGColor(srgbRed: 0, green: 1, blue: 0, alpha: 1),
                      CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1)]
        for color in colors {
            pdf.beginPDFPage(nil)
            pdf.setFillColor(color)
            pdf.fill(bounds)
            pdf.setFillColor(CGColor(gray: 1, alpha: 1))
            pdf.fill(CGRect(x: 0, y: 0, width: 16, height: 40))
            pdf.endPDFPage()
        }
        pdf.closePDF()
        let original = try Data(contentsOf: input)
        var files = Set([input.lastPathComponent])
        for encoding in [MediaEncoding.png, .jpeg] {
            let recipe = MediaRecipe(mode: .pages, encoding: encoding, pageCount: 3, pages: [3, 1])
            for (index, page) in [3, 1].enumerated() {
                let preview = try engine.preview([input], recipe: recipe, index: index)
                XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)), files)
                XCTAssertEqual([preview.width, preview.height], [128, 80])
                let output = try engine.deliver([input], recipe: recipe, outputIndex: index, directory: folder)
                XCTAssertEqual(output.lastPathComponent, String(format: "Three colors — page %03d.", page) + encoding.pathExtension)
                let rgba = try comparePreview(preview, with: output, encoding: encoding)
                let expected = page == 3 ? [0, 0, 255, 255] : [255, 0, 0, 255]
                checkPixel(rgba, width: 128, x: 8, y: 32, expected: [255, 255, 255, 255], tolerance: 3)
                checkPixel(rgba, width: 128, x: 96, y: 32, expected: expected, tolerance: 3)
                files.insert(output.lastPathComponent)
            }
        }
        XCTAssertEqual(try Data(contentsOf: input), original)
        XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)), files)
    }

    func testTransparentPNGAndWhiteMatteJPEGPreviewsMatchPublishedPixels() throws {
        let input = folder.appendingPathComponent("Transparent.png")
        let canvas = try bitmap(width: 64, height: 32)
        canvas.clear(CGRect(x: 0, y: 0, width: 64, height: 32))
        canvas.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        canvas.fill(CGRect(x: 32, y: 0, width: 32, height: 32))
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(input as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(canvas.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        let original = try Data(contentsOf: input)
        var files = Set([input.lastPathComponent])
        for encoding in [MediaEncoding.png, .jpeg] {
            let recipe = MediaRecipe(encoding: encoding)
            let preview = try engine.preview([input], recipe: recipe, index: 0)
            XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)), files)
            XCTAssertEqual([preview.width, preview.height], [64, 32])
            XCTAssertEqual(preview.hasAlpha, encoding == .png)
            let output = try engine.deliver([input], recipe: recipe, outputIndex: 0, directory: folder)
            let rgba = try comparePreview(preview, with: output, encoding: encoding)
            let background = encoding == .png ? [0, 0, 0, 0] : [255, 255, 255, 255]
            checkPixel(rgba, width: 64, x: 8, y: 16, expected: background, tolerance: encoding == .png ? 0 : 3)
            checkPixel(rgba, width: 64, x: 56, y: 16, expected: [255, 0, 0, 255], tolerance: encoding == .png ? 0 : 3)
            files.insert(output.lastPathComponent)
        }
        XCTAssertEqual(try Data(contentsOf: input), original)
        XCTAssertEqual(Set(try FileManager.default.contentsOfDirectory(atPath: folder.path)), files)
    }
}
