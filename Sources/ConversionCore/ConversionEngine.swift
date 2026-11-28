import CoreGraphics
import Darwin
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

public enum OutputFormat: String, CaseIterable, Codable, Sendable {
    case jpeg, png, pdf, markdown, pptx, opml

    fileprivate var type: UTType {
        switch self {
        case .jpeg: return .jpeg
        case .png: return .png
        case .pdf: return .pdf
        case .markdown, .pptx, .opml: return UTType(filenameExtension: pathExtension) ?? .data
        }
    }
    public var pathExtension: String {
        switch self {
        case .jpeg: "jpg"
        case .markdown: "md"
        default: rawValue
        }
    }

    public var isContent: Bool {
        switch self {
        case .markdown, .pptx, .opml: true
        case .jpeg, .png, .pdf: false
        }
    }
}

enum ConversionError: LocalizedError {
    case file, unsupported, damaged, size, pages, locked, encoding, validation, delivery(Int32)
    var errorDescription: String? {
        switch self {
        case .file: return "Choose a readable local file. Folders and symbolic links cannot be converted."
        case .unsupported: return "This file cannot be converted to the selected format."
        case .damaged: return "This file is incomplete or could not be decoded."
        case .size: return "This file exceeds the conversion limits (128 MiB, 50 megapixels or 32,000 pixels per side)."
        case .pages: return "Choose a single-page PDF or a still image for this format."
        case .locked: return "This PDF is protected. Choose an unlocked copy with copying allowed."
        case .encoding: return "The output could not be written. Check the destination folder and available space."
        case .validation: return "The exported file could not be verified. No copy was saved."
        case .delivery(EACCES), .delivery(EPERM):
            return "The destination folder denied write access. Check its permissions, then retry."
        case .delivery(EROFS):
            return "This volume is read-only. Choose a writable destination folder."
        case .delivery(ENOSPC), .delivery(EDQUOT):
            return "The destination has too little space for this copy. Free up space, then retry."
        case let .delivery(code):
            return "Could not save the copy (system error \(code)). Choose a writable destination folder."
        }
    }
}

public protocol FileConverting: Sendable {
    func targets(for input: URL) throws -> [OutputFormat]
    func convert(_ input: URL, to format: OutputFormat) throws -> URL
}

public struct ConversionEngine: FileConverting {
    public init() {}

    public func targets(for input: URL) throws -> [OutputFormat] {
        try source(for: input).targets
    }

    /// Blocking. Run off the main thread and cancel the task to stop before publication.
    public func convert(_ input: URL, to format: OutputFormat) throws -> URL {
        try convert(input, to: format, directory: nil)
    }

    public func convert(_ input: URL, to format: OutputFormat, directory: URL?, jpegQuality: Double = 0.9) throws -> URL {
        guard jpegQuality.isFinite, (0...1).contains(jpegQuality) else { throw ConversionError.encoding }
        let source = try source(for: input)
        guard source.targets.contains(format), let encoding = MediaEncoding(rawValue: format.rawValue) else { throw ConversionError.unsupported }
        try Task.checkCancellation()
        let image = try source.pixels()
        try Task.checkCancellation()
        return try LocalFileIO.publish(input: input, directory: directory, fileExtension: format.pathExtension) { staged in
            try Self.encode(image, as: encoding, into: staged, jpegQuality: jpegQuality)
            try Task.checkCancellation()
            try Self.verify(staged, format: encoding, width: image.width, height: image.height)
        }
    }

    func source(for url: URL, pageIndex: Int? = nil) throws -> ConversionSource {
        try source(data: LocalFileIO.read(url), pageIndex: pageIndex)
    }

    func source(data: Data, pageIndex: Int?) throws -> ConversionSource {
        if data.starts(with: "%PDF-".utf8) {
            guard let pdf = PDFDocument(data: data) else { throw ConversionError.damaged }
            guard !pdf.isEncrypted, pdf.allowsCopying else { throw ConversionError.locked }
            guard pdf.pageCount > 0, pdf.pageCount <= 1000, pageIndex != nil || pdf.pageCount == 1 else { throw ConversionError.pages }
            let index = pageIndex ?? 0
            return try Self.page(pdf, index: index)
        }
        guard let image = CGImageSourceCreateWithData(data as CFData, nil),
              let identifier = CGImageSourceGetType(image) as String?,
              [UTType.jpeg, .png, .heic, .webP, .tiff, .gif].contains(where: { $0.identifier == identifier })
        else { throw ConversionError.unsupported }
        guard pageIndex == nil || pageIndex == 0 else { throw ConversionError.pages }
        try ImageIntegrity.validate(data, type: identifier)
        guard CGImageSourceGetCount(image) == 1 else { throw ConversionError.pages }
        guard CGImageSourceGetStatus(image) == .statusComplete,
              let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
              let w = properties[kCGImagePropertyPixelWidth] as? CGFloat,
              let h = properties[kCGImagePropertyPixelHeight] as? CGFloat else { throw ConversionError.damaged }
        return .image(image, identifier, try PixelSize(width: w, height: h))
    }

    static func page(_ pdf: PDFDocument, index: Int) throws -> ConversionSource {
        guard index >= 0 && index < pdf.pageCount, let page = pdf.page(at: index) else { throw ConversionError.damaged }
        let box = page.bounds(for: .cropBox)
        let rotated = page.rotation % 180 != 0
        // Two pixels per point (144 dpi).
        let size = try PixelSize(width: ceil((rotated ? box.height : box.width) * 2),
                                 height: ceil((rotated ? box.width : box.height) * 2))
        return .page(pdf, index, size)
    }

    static func encode(_ image: CGImage, as format: MediaEncoding, into url: URL, jpegQuality: Double) throws {
        var bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        if format == .pdf {
            guard let context = CGContext(url as CFURL, mediaBox: &bounds, nil) else { throw ConversionError.encoding }
            context.beginPDFPage(nil)
            context.draw(image, in: bounds)
            context.endPDFPage()
            context.closePDF()
            return
        }
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, format.type.identifier as CFString, 1, nil)
        else { throw ConversionError.encoding }
        var options = [CFString: Any]()
        if format == .jpeg {
            options[kCGImageDestinationLossyCompressionQuality] = jpegQuality
            options[kCGImageDestinationBackgroundColor] = CGColor(gray: 1, alpha: 1)
        }
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ConversionError.encoding }
    }

    static func verify(_ url: URL, format: MediaEncoding, width: Int, height: Int) throws {
        if format == .pdf {
            guard let document = CGPDFDocument(url as CFURL), document.numberOfPages == 1,
                  let page = document.page(at: 1),
                  page.getBoxRect(.mediaBox).size == CGSize(width: width, height: height),
                  let context = PixelSize.bitmap(width: 16, height: 16) else { throw ConversionError.validation }
            let preview = CGRect(x: 0, y: 0, width: 16, height: 16)
            context.concatenate(page.getDrawingTransform(.mediaBox, rect: preview, rotate: 0, preserveAspectRatio: true))
            context.drawPDFPage(page)
            guard context.makeImage() != nil else { throw ConversionError.validation }
        } else {
            let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  CGImageSourceGetType(source) as String? == format.type.identifier,
                  let image = CGImageSourceCreateImageAtIndex(source, 0, options),
                  CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete,
                  image.width == width, image.height == height else { throw ConversionError.validation }
        }
    }


}

struct PixelSize {
    let width: Int
    let height: Int
    init(width: CGFloat, height: CGFloat) throws {
        guard width.isFinite, height.isFinite, width > 0, height > 0,
              width <= 32_000, height <= 32_000, width * height <= 50_000_000 else { throw ConversionError.size }
        self.width = Int(width)
        self.height = Int(height)
    }
    static func bitmap(width: Int, height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
}

enum ConversionSource {
    case image(CGImageSource, String, PixelSize)
    case page(PDFDocument, Int, PixelSize)

    var targets: [OutputFormat] {
        let writable = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        let candidates: [OutputFormat]
        switch self {
        case let .image(_, identifier, _):
            candidates = [OutputFormat.jpeg, .png, .pdf].filter { $0.type.identifier != identifier }
        case .page: candidates = [.png, .jpeg]
        }
        return candidates.filter { $0 == .pdf || writable.contains($0.type.identifier) }
    }

    func pixels(longEdge: Int? = nil) throws -> CGImage {
        guard longEdge.map({ (1...32000).contains($0) }) ?? true else { throw ConversionError.size }
        switch self {
        case let .image(source, _, size):
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                            kCGImageSourceCreateThumbnailWithTransform: true,
                                            kCGImageSourceShouldCacheImmediately: true,
                                            kCGImageSourceThumbnailMaxPixelSize: min(longEdge ?? 32000, max(size.width, size.height))]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                  CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else { throw ConversionError.damaged }
            return image
        case let .page(document, index, naturalSize):
            let scale = min(1, Double(longEdge ?? 32000) / Double(max(naturalSize.width, naturalSize.height)))
            let size = try PixelSize(width: max(1, (Double(naturalSize.width) * scale).rounded()), height: max(1, (Double(naturalSize.height) * scale).rounded()))
            guard let page = document.page(at: index),
                  let context = PixelSize.bitmap(width: size.width, height: size.height) else { throw ConversionError.damaged }
            let bounds = CGRect(x: 0, y: 0, width: size.width, height: size.height)
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(bounds)
            context.scaleBy(x: 2 * Double(size.width) / Double(naturalSize.width), y: 2 * Double(size.height) / Double(naturalSize.height))
            page.displaysAnnotations = true
            page.draw(with: .cropBox, to: context)
            guard let image = context.makeImage() else { throw ConversionError.damaged }
            return image
        }
    }
}
