import AppKit
import CoreText
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import XCTest
import ConversionCore

final class MediaTests: XCTestCase {
    let engine = MediaEngine()
    var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("Morph-media-tests-\(UUID())", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    }

    override func tearDownWithError() throws { try FileManager.default.removeItem(at: directory) }

    private func image(_ name: String, size: CGSize, type: UTType = .png, frames: Int = 1) throws -> URL {
        let url = directory.appendingPathComponent(name)
        let ctx = try XCTUnwrap(CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, frames, nil))
        for i in 0..<frames {
            ctx.setFillColor(gray: CGFloat(i % 2), alpha: 1)
            ctx.fill(CGRect(origin: .zero, size: size))
            ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            for x in stride(from: 0, to: Int(size.width), by: 3) {
                ctx.fill(CGRect(x: x, y: 0, width: 1, height: Int(size.height)))
            }
            CGImageDestinationAddImage(destination, try XCTUnwrap(ctx.makeImage()), nil)
        }
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        return url
    }

    private func pdf(_ name: String, labels: [String]) throws -> URL {
        let url = directory.appendingPathComponent(name)
        var bounds = CGRect(x: 0, y: 0, width: 480, height: 160)
        let ctx = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &bounds, nil))
        for label in labels {
            ctx.beginPDFPage(nil)
            ctx.setFillColor(gray: 1, alpha: 1)
            ctx.fill(bounds)
            let text = NSAttributedString(string: label, attributes: [.font: NSFont.systemFont(ofSize: 29), .foregroundColor: NSColor.black])
            ctx.textPosition = CGPoint(x: 16, y: 50)
            CTLineDraw(CTLineCreateWithAttributedString(text), ctx)
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return url
    }

    private func labels(_ url: URL) throws -> [String] {
        let doc = try XCTUnwrap(PDFDocument(url: url))
        return (0..<doc.pageCount).map { doc.page(at: $0)?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
    }

    func testOrderedImageMergeAndPageSizing() throws {
        let a = try image("tall.png", size: CGSize(width: 100, height: 200))
        let b = try image("wide.png", size: CGSize(width: 300, height: 100))
        let sources = try [b, a].map { try Data(contentsOf: $0) }
        for paper in MediaPaper.allCases {
            let recipe = MediaRecipe(mode: .merge, encoding: .pdf, paper: paper)
            let combined = try engine.deliver([b, a], recipe: recipe, outputIndex: 0, directory: nil)
            let doc = try XCTUnwrap(PDFDocument(url: combined))
            XCTAssertEqual(doc.pageCount, 2)
            let box1 = try XCTUnwrap(doc.page(at: 0)).bounds(for: .cropBox)
            let box2 = try XCTUnwrap(doc.page(at: 1)).bounds(for: .cropBox)
            if paper == .original {
                XCTAssertEqual(box1.size, CGSize(width: 300, height: 100))
                XCTAssertEqual(box2.size, CGSize(width: 100, height: 200))
            } else {
                XCTAssertEqual(box1, box2)
                XCTAssertEqual(box1.width, paper == .letter ? 612 : 595.276, accuracy: 0.01)
            }
            let preview = try engine.preview([b,a], recipe: recipe, index: 1)
            XCTAssertGreaterThan(preview.byteCount, 100)
            XCTAssertEqual(preview.originalWidth, 100)
        }
        XCTAssertEqual(try [b,a].map { try Data(contentsOf: $0) }, sources)
    }

    func testPDFMergeSelectAndSplitKeepTextAndOrder() throws {
        let a = try pdf("one.pdf", labels: ["Page A", "Page B"])
        let b = try pdf("two.pdf", labels: ["Page C"])
        let originals = try [a,b].map { try Data(contentsOf: $0) }
        let merged = try engine.deliver([b,a], recipe: .init(mode: .merge, encoding: .pdf), outputIndex: 0, directory: nil)
        XCTAssertEqual(try labels(merged), ["Page C", "Page A", "Page B"])
        let pages = try MediaRecipe.selectedPages("3, 1–2", count: 3)
        let extract = try engine.deliver([merged], recipe: .init(mode: .extract, encoding: .pdf, pageCount: 3, pages: pages), outputIndex: 0, directory: nil)
        XCTAssertEqual(try labels(extract), ["Page B", "Page C", "Page A"])
        for encoding in [MediaEncoding.png, .jpeg, .pdf] {
            let recipe = MediaRecipe(mode: .pages, encoding: encoding, pageCount: 3, pages: [3,1])
            XCTAssertEqual(recipe.outputCount(for: [merged]), 2)
            for i in 0..<2 {
                let out = try engine.deliver([merged], recipe: recipe, outputIndex: i, directory: nil)
                XCTAssertTrue(out.lastPathComponent.contains(i == 0 ? "003" : "001"))
                let preview = try engine.preview([merged], recipe: recipe, index: i)
                if encoding == .pdf {
                    XCTAssertEqual(try labels(out), [i == 0 ? "Page B" : "Page C"])
                } else {
                    let src = try XCTUnwrap(CGImageSourceCreateWithURL(out as CFURL, nil))
                    let img = try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil))
                    XCTAssertEqual(img.width, 960)
                    XCTAssertEqual(img.height, 320)
                    XCTAssertEqual(try Data(contentsOf: out).count, preview.byteCount)
                }
            }
        }
        XCTAssertEqual(try [a,b].map { try Data(contentsOf: $0) }, originals)
    }

    func testPreviewCompressAndResizeUseActualCodec() throws {
        let source = try image("client.jpg", size: CGSize(width: 800, height: 200), type: .jpeg)
        let original = try Data(contentsOf: source)
        let recipe = MediaRecipe(encoding: .jpeg, longEdge: 240, quality: 0.5)
        let before = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        let preview = try engine.preview([source], recipe: recipe, index: 0)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path), before)
        XCTAssertEqual([preview.originalWidth, preview.originalHeight, preview.width, preview.height], [800,200,240,60])
        let out = try engine.deliver([source], recipe: recipe, outputIndex: 0, directory: nil)
        XCTAssertEqual(out.lastPathComponent, "client (2).jpg")
        let encoded = try Data(contentsOf: out)
        XCTAssertEqual(encoded.count, preview.byteCount)
        XCTAssertEqual(preview.after.width, 240)
        XCTAssertLessThan(encoded.count, original.count)
        XCTAssertEqual(try Data(contentsOf: source), original)
    }

    func testQuickOCRReadsScannedPixelsAndNativePDF() throws {
        let doc = try pdf("notes.pdf", labels: ["Coastal Field Observations"])
        let raster = try engine.deliver([doc], recipe: .init(mode: .pages, encoding: .png), outputIndex: 0, directory: nil)
        let expectedFiles = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
        let text = try engine.recognizedText([raster, doc])
        XCTAssertEqual(text.lowercased().components(separatedBy: "coastal field observations").count, 3, text)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted(), expectedFiles)
    }

    func testSystemCodecsAndAnimationBoundaries() throws {
        // Two synthetic 32 × 16 solid-color fixtures encoded with Pillow/libwebp on the development Mac.
        let stillWebP = "UklGRhwAAABXRUJQVlA4TA8AAAAvH8ADAAcQ/Y/+ByKi/wEA"
        let animatedWebP = "UklGRoQAAABXRUJQVlA4WAoAAAACAAAAHwAADwAAQU5JTQYAAAAAAAAAAABBTk1GKAAAAAAAAAAAAB8AAA8AAPQBAAJWUDhMDwAAAC8fwAMABxD9j/4HIqL/AQBBTk1GKAAAAAAAAAAAAB8AAA8AAPQBAABWUDhMDwAAAC8fwAMABxDR//4HIqL/AQA="
        let web = directory.appendingPathComponent("pixel.unknown")
        try XCTUnwrap(Data(base64Encoded: stillWebP)).write(to: web)
        XCTAssertEqual(try engine.inspect(web).format, "WEBP")
        for format in [MediaEncoding.tiff, .gif] {
            let output = try engine.deliver([web], recipe: .init(encoding: format), outputIndex: 0, directory: nil)
            XCTAssertFalse(try engine.inspect(output).isPDF)
            let back = try ConversionEngine().convert(output, to: .png)
            let pixels = try XCTUnwrap(CGImageSourceCreateWithURL(back as CFURL, nil))
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(pixels, 0, nil))
            XCTAssertEqual([image.width, image.height], [32,16])
        }
        try XCTUnwrap(Data(base64Encoded: animatedWebP)).write(to: web)
        XCTAssertThrowsError(try engine.inspect(web))
        let multiTIFF = try image("two.tiff", size: CGSize(width: 100, height: 50), type: .tiff, frames: 2)
        XCTAssertThrowsError(try engine.inspect(multiTIFF))
        try XCTUnwrap(Data(base64Encoded: stillWebP)).dropLast(4).write(to: web)
        XCTAssertThrowsError(try engine.inspect(web))
    }

    func testPartialMergeAndCancellationLeaveNoOutput() throws {
        let source = try image("first.png", size: CGSize(width: 128, height: 64))
        let broken = directory.appendingPathComponent("bad.pdf")
        try Data("%PDF-broken".utf8).write(to: broken)
        let before = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
        XCTAssertThrowsError(try engine.deliver([source,broken], recipe: .init(mode: .merge, encoding: .pdf), outputIndex: 0, directory: nil))
        XCTAssertThrowsError(try LocalFileIO.$willPublish.withValue({ _,_ in throw CancellationError() }) {
            try engine.deliver([source], recipe: .init(encoding: .jpeg), outputIndex: 0, directory: nil)
        })
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted(), before)
    }

    func testRejectsInvalidRequestsAndAnimatedGIF() throws {
        for range in ["3,", "2-1", "1,1", "0", "4", "1--2", "1, 2-3,3"] {
            XCTAssertThrowsError(try MediaRecipe.selectedPages(range, count: 3))
        }
        XCTAssertEqual(try MediaRecipe.selectedPages("", count: 3), [1,2,3])
        let animated = try image("animated.gif", size: CGSize(width: 80, height: 60), type: .gif, frames: 2)
        XCTAssertThrowsError(try engine.inspect(animated))
        let doc = try pdf("doc.pdf", labels: ["One","Two"])
        let before = try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
        let invalid = [
            MediaRecipe(mode: .pages, encoding: .jpeg, pageCount: 1),
            MediaRecipe(mode: .extract, encoding: .pdf, pageCount: 2, pages: [3]),
            MediaRecipe(mode: .extract, encoding: .pdf, name: "../invalid", pageCount: 2),
            MediaRecipe(mode: .pages, encoding: .jpeg, quality: .nan, pageCount: 2)
        ]
        for recipe in invalid {
            XCTAssertThrowsError(try engine.deliver([doc], recipe: recipe, outputIndex: 0, directory: nil))
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted(), before)
    }
}
