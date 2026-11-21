import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import XCTest
import ConversionCore

final class ConversionTests: XCTestCase {
    private let engine = ConversionEngine()

    private func withDirectory(_ body: (URL) throws -> Void) throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("MorphCoreTests-\(UUID())")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        try body(dir)
    }

    private func makeImage(_ type: UTType, at url: URL, orientation: Int = 1) throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 64, height: 32, bitsPerComponent: 8,
                                              bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        let destination = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try XCTUnwrap(context.makeImage()),
                                   [kCGImagePropertyOrientation: orientation] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
    }

    private func makePDF(_ url: URL, size: CGSize = CGSize(width: 32, height: 16), pages: Int = 1, encrypted: Bool = false) throws {
        var box = CGRect(origin: .zero, size: size)
        let protection = [kCGPDFContextUserPassword: "test-reader", kCGPDFContextOwnerPassword: "test-owner"] as CFDictionary
        let ctx = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &box, encrypted ? protection : nil))
        for _ in 0..<pages {
            ctx.beginPDFPage(nil)
            ctx.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: size.width / 2, height: size.height))
            ctx.endPDFPage()
        }
        ctx.closePDF()
    }

    private func readImage(_ url: URL, type: UTType, width: Int = 64, height: Int = 32) throws -> CGImage {
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil))
        XCTAssertEqual(CGImageSourceGetType(source) as String?, type.identifier)
        XCTAssertEqual(CGImageSourceGetCount(source), 1)
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(image.width, width)
        XCTAssertEqual(image.height, height)
        return image
    }

    private func checkPattern(_ image: CGImage) throws {
        let ctx = try XCTUnwrap(CGContext(data: nil, width: 2, height: 1, bitsPerComponent: 8, bytesPerRow: 8,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.interpolationQuality = .none
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: 2, height: 1))
        let p = try XCTUnwrap(ctx.data).assumingMemoryBound(to: UInt8.self)
        XCTAssertGreaterThan(p[0], 210)
        XCTAssertLessThan(p[1], 40)
        XCTAssertLessThan(p[2], 40)
        for i in 4...7 { XCTAssertGreaterThan(p[i], 220, "white matte, RGBA[\(i)]") }
    }

    func testRenamedTransparentPNGToJPEGAndRoundTrip() throws {
        try withDirectory { dir in
            let source = dir.appendingPathComponent("空 格 #.jpg")
            try makeImage(.png, at: source)
            let original = try Data(contentsOf: source)
            XCTAssertEqual(Set(try engine.targets(for: source)), [.jpeg, .pdf])
            let jpeg = try engine.convert(source, to: .jpeg)
            XCTAssertEqual(jpeg.lastPathComponent, "空 格 # (2).jpg")
            let attributes = try FileManager.default.attributesOfItem(atPath: jpeg.path)
            XCTAssertEqual(attributes[.posixPermissions] as? Int, 0o600)
            try checkPattern(readImage(jpeg, type: .jpeg))
            let png = try engine.convert(jpeg, to: .png)
            try checkPattern(readImage(png, type: .png))
            XCTAssertEqual(try Data(contentsOf: source), original)
        }
    }

    func testPDFRasterRoutesAndContent() throws {
        try withDirectory { dir in
            let input = dir.appendingPathComponent("page.unrelated")
            try makePDF(input)
            let original = try Data(contentsOf: input)
            XCTAssertEqual(Set(try engine.targets(for: input)), [.png, .jpeg])
            for (format, type) in [(OutputFormat.png, UTType.png), (.jpeg, .jpeg)] {
                try checkPattern(readImage(engine.convert(input, to: format), type: type))
            }
            XCTAssertEqual(try Data(contentsOf: input), original)
        }
    }

    func testBothImageTypesToPDF() throws {
        try withDirectory { dir in
            for type in [UTType.png, .jpeg] {
                let url = dir.appendingPathComponent("sample.\(type.preferredFilenameExtension!)")
                try makeImage(type, at: url)
                let original = try Data(contentsOf: url)
                let result = try engine.convert(url, to: .pdf)
                let pdf = try XCTUnwrap(CGPDFDocument(result as CFURL))
                XCTAssertEqual(pdf.numberOfPages, 1)
                XCTAssertEqual(pdf.page(at: 1)?.getBoxRect(.mediaBox).size, CGSize(width: 64, height: 32))
                let raster = try engine.convert(result, to: .png)
                let pixels = try readImage(raster, type: .png, width: 128, height: 64)
                if type == .png { try checkPattern(pixels) }
                XCTAssertEqual(try Data(contentsOf: url), original)
            }
        }
    }

    func testTruncatedStreamsAreRejectedBeforeOfferingTargets() throws {
        try withDirectory { dir in
            for type in [UTType.png, .jpeg] {
                let file = dir.appendingPathComponent("partial." + type.preferredFilenameExtension!)
                try makeImage(type, at: file)
                let full = try Data(contentsOf: file)
                try full.dropLast(35).write(to: file)
                XCTAssertThrowsError(try engine.targets(for: file))
                XCTAssertThrowsError(try engine.convert(file, to: .pdf))
                XCTAssertEqual(try Data(contentsOf: file), full.dropLast(35))
                // An appended payload can legitimately follow an intact image stream.
                try (full + Data("trailing".utf8)).write(to: file)
                XCTAssertFalse(try engine.targets(for: file).isEmpty)
            }
            XCTAssertFalse(FileManager.default.fileExists(atPath: dir.appendingPathComponent("partial.pdf").path))
        }
    }

    func testVisibleAnnotationOnRotatedCroppedPageSurvivesExport() throws {
        try withDirectory { dir in
            let file = dir.appendingPathComponent("notes.pdf")
            try makePDF(file, size: CGSize(width: 100, height: 60))
            let pdf = try XCTUnwrap(PDFDocument(url: file))
            let page = try XCTUnwrap(pdf.page(at: 0))
            let crop = CGRect(x: 56, y: 8, width: 40, height: 20)
            page.setBounds(crop, for: .cropBox)
            page.rotation = 90
            let annotation = PDFAnnotation(bounds: crop.insetBy(dx: 6, dy: 4), forType: .square, withProperties: nil)
            annotation.interiorColor = .blue
            annotation.color = .blue
            page.addAnnotation(annotation)
            let annotated = dir.appendingPathComponent("annotated.pdf")
            XCTAssertTrue(pdf.write(to: annotated))
            let image = try readImage(engine.convert(annotated, to: .png), type: .png, width: 40, height: 80)
            let ctx = try XCTUnwrap(CGContext(data: nil, width: 40, height: 80, bitsPerComponent: 8, bytesPerRow: 160,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: 40, height: 80))
            let pixel = try XCTUnwrap(ctx.data).assumingMemoryBound(to: UInt8.self)
            XCTAssertGreaterThan(pixel[0], 235)
            XCTAssertGreaterThan(pixel[1], 235)
            let center = 160 * 40 + 4 * 20
            XCTAssertLessThan(pixel[center], 25)
            XCTAssertLessThan(pixel[center + 1], 25)
            XCTAssertGreaterThan(pixel[center + 2], 230)
        }
    }

    func testOutputSymlinkPreservedDuringDelivery() throws {
        try withDirectory { dir in
            let input = dir.appendingPathComponent("photo.png")
            try makeImage(.png, at: input)
            let keep = Data("do not replace".utf8)
            let existing = dir.appendingPathComponent("existing.txt")
            try keep.write(to: existing)
            let link = dir.appendingPathComponent("photo.jpg")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: existing)
            let newFile = try engine.convert(input, to: .jpeg)
            XCTAssertEqual(newFile.lastPathComponent, "photo (2).jpg")
            XCTAssertEqual(try FileManager.default.destinationOfSymbolicLink(atPath: link.path), existing.path)
            XCTAssertEqual(try Data(contentsOf: existing), keep)
        }
    }

    func testHEICConversions() throws {
        try withDirectory { dir in
            let url = dir.appendingPathComponent("photo.heic")
            let fixture = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
                .deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("fixtures/red-white-64x32.heic")
            try FileManager.default.copyItem(at: fixture, to: url)
            let original = try Data(contentsOf: url)
            XCTAssertEqual(Set(try engine.targets(for: url)), [.png, .jpeg, .pdf])
            for (format, type) in [(OutputFormat.png, UTType.png), (.jpeg, .jpeg)] {
                try checkPattern(readImage(engine.convert(url, to: format), type: type))
            }
            let pdf = try engine.convert(url, to: .pdf)
            XCTAssertEqual(CGPDFDocument(pdf as CFURL)?.numberOfPages, 1)
            XCTAssertEqual(try Data(contentsOf: url), original)
        }
    }

    func testOrientationAppliedOnce() throws {
        try withDirectory { dir in
            let input = dir.appendingPathComponent("rotated.jpeg")
            try makeImage(.jpeg, at: input, orientation: 6)
            _ = try readImage(engine.convert(input, to: .png), type: .png, width: 32, height: 64)
        }
    }

    func testRejectsCorruptFilesMultiPageLinksDirectoriesAndResourceLimit() throws {
        try withDirectory { dir in
            let bad = dir.appendingPathComponent("fake.png")
            try Data([137,80,78,71,13,10,26,10]).write(to: bad)
            let huge = dir.appendingPathComponent("large.pdf")
            try makePDF(huge, size: CGSize(width: 10_000, height: 10_000))
            let multi = dir.appendingPathComponent("many.pdf")
            try makePDF(multi, pages: 2)
            let link = dir.appendingPathComponent("link.pdf")
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: multi)
            let locked = dir.appendingPathComponent("locked.pdf")
            try makePDF(locked, encrypted: true)
            XCTAssertEqual(CGPDFDocument(locked as CFURL)?.isEncrypted, true)
            let sparse = dir.appendingPathComponent("too-large.png")
            try Data().write(to: sparse)
            let handle = try FileHandle(forWritingTo: sparse)
            try handle.truncate(atOffset: 128 * 1024 * 1024 + 1)
            try handle.close()
            let before = try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()
            for rejected in [bad, huge, sparse, locked, multi, link, dir, dir.appendingPathComponent("absent")] {
                XCTAssertThrowsError(try engine.targets(for: rejected))
                XCTAssertThrowsError(try engine.convert(rejected, to: .png))
            }
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted(), before)
        }
    }

    func testReadOnlyDirectoryAndInvalidTargetPreserveSource() throws {
        try withDirectory { dir in
            let input = dir.appendingPathComponent("input.png")
            try makeImage(.png, at: input)
            let original = try Data(contentsOf: input)
            let fm = FileManager.default
            defer { try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path) }
            try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
            XCTAssertThrowsError(try engine.convert(input, to: .jpeg))
            try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
            XCTAssertThrowsError(try engine.convert(input, to: .png))
            XCTAssertEqual(try Data(contentsOf: input), original)
            XCTAssertEqual(try fm.contentsOfDirectory(atPath: dir.path), ["input.png"])
        }
    }

    func testCancelledTaskPublishesNothing() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("input.png")
        try makeImage(.png, at: file)
        let task = Task.detached {
            withUnsafeCurrentTask { $0?.cancel() }
            return try ConversionEngine().convert(file, to: .jpeg)
        }
        do {
            _ = try await task.value
            XCTFail("Expected cancellation")
        } catch is CancellationError {}
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["input.png"])
    }

    func testConcurrentPublicationsRespectPreexistingOutput() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("repeat.png")
        try makeImage(.png, at: file)
        let existing = dir.appendingPathComponent("repeat.jpg")
        let original = Data("keep me".utf8)
        try original.write(to: existing)
        let outputs = try await withThrowingTaskGroup(of: URL.self) { group in
            for _ in 0..<8 { group.addTask { try ConversionEngine().convert(file, to: .jpeg) } }
            var results = Set<URL>()
            for try await url in group { results.insert(url) }
            return results
        }
        XCTAssertEqual(outputs.count, 8)
        for output in outputs { try checkPattern(readImage(output, type: .jpeg)) }
        XCTAssertEqual(try Data(contentsOf: existing), original)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).count, 10)
    }
}
