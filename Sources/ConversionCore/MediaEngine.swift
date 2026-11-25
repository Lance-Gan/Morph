import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import Vision

public enum MediaEncoding: String, CaseIterable, Codable, Sendable {
    case jpeg, png, tiff, gif, webp, pdf

    var type: UTType {
        switch self {
        case .jpeg: .jpeg
        case .png: .png
        case .tiff: .tiff
        case .gif: .gif
        case .webp: .webP
        case .pdf: .pdf
        }
    }

    public var label: String { self == .webp ? "WebP" : rawValue.uppercased() }
    public var pathExtension: String { self == .jpeg ? "jpg" : rawValue }
    public static var available: [Self] {
        let types = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        return allCases.filter { $0 == .pdf || types.contains($0.type.identifier) }
    }
}

public enum MediaMode: String, Codable, Sendable { case individual, merge, pages, extract }

public enum MediaPaper: String, Codable, CaseIterable, Sendable {
    case original, a4, letter

    func bounds(for image: CGImage) -> CGRect {
        let size: CGSize
        switch self {
        case .original: size = CGSize(width: image.width, height: image.height)
        case .a4: size = CGSize(width: 595.276, height: 841.890)
        case .letter: size = CGSize(width: 612, height: 792)
        }
        return CGRect(origin: .zero, size: size)
    }
}

public struct MediaRecipe: Codable, Equatable, Sendable {
    public var mode: MediaMode
    public var encoding: MediaEncoding
    public var longEdge: Int?
    public var quality: Double
    public var name: String?
    public var pageCount: Int
    /// One-based PDF page numbers in the requested export order.
    public var pages: [Int]?
    public var paper: MediaPaper

    public init(mode: MediaMode = .individual, encoding: MediaEncoding = .jpeg, longEdge: Int? = nil,
                quality: Double = 0.9, name: String? = nil, pageCount: Int = 1, pages: [Int]? = nil, paper: MediaPaper = .original) {
        self.mode = mode
        self.encoding = encoding
        self.longEdge = longEdge
        self.quality = quality
        self.name = name
        self.pageCount = pageCount
        self.pages = pages
        self.paper = paper
    }

    /// Commas preserve explicit order. A range expands inclusively; overlapping pages are rejected.
    public static func selectedPages(_ range: String, count: Int) throws -> [Int] {
        guard (1...MediaEngine.maximumPDFPages).contains(count) else { throw MediaError.range }
        if range.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return Array(1...count) }
        var result = [Int]()
        var seen = Set<Int>()
        for token in range.components(separatedBy: ",") {
            let ends = token.replacingOccurrences(of: "–", with: "-").components(separatedBy: "-")
            let numbers = ends.compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            guard ends.count <= 2, numbers.count == ends.count, let first = numbers.first, let last = numbers.last,
                  first >= 1, first <= last, last <= count else { throw MediaError.range }
            for page in first...last {
                guard seen.insert(page).inserted else { throw MediaError.range }
                result.append(page)
            }
        }
        return result
    }

    public func outputCount(for inputs: [URL]) -> Int {
        switch mode {
        case .individual: inputs.count
        case .merge, .extract: inputs.isEmpty ? 0 : 1
        case .pages: (inputs.count == 1 && (1...MediaEngine.maximumPDFPages).contains(pageCount)) ? (pages?.count ?? pageCount) : 0
        }
    }
    public func inputIndex(forOutput index: Int) -> Int { mode == .individual ? index : 0 }
    public var displayName: String {
        switch mode {
        case .merge: "Combined PDF"
        case .extract: "Selected pages"
        case .pages: encoding.label + " pages"
        case .individual: encoding.label
        }
    }

    func outputBase(_ inputs: [URL], index: Int) -> String {
        let original = inputs[inputIndex(forOutput: index)].deletingPathExtension().lastPathComponent
        switch mode {
        case .individual:
            guard let name else { return original }
            return inputs.count == 1 ? name : name + String(format: " %03d", index + 1)
        case .extract: return name ?? (original + " selection")
        case .merge: return name ?? (original + " combined")
        case .pages: return (name ?? original) + String(format: " — page %03d", pages?[index] ?? (index + 1))
        }
    }
}

public struct MediaInfo: Sendable {
    public let quickFormats: [OutputFormat]
    public let format: String
    public let isPDF: Bool
    public let pageCount: Int
}

public struct MediaPreview: Sendable {
    public let before, after: CGImage
    public let originalWidth, originalHeight, width, height, byteCount: Int
    public let sourceColor, outputColor: String
    public let hasAlpha: Bool
}

enum MediaError: LocalizedError {
    case selection, changedPages, name, range, limit
    var errorDescription: String? {
        switch self {
        case .selection: "Choose supported still images or one unlocked PDF for this operation."
        case .changedPages: "The number of pages in this PDF changed. Select it again before exporting."
        case .range: "Enter distinct page numbers or ascending ranges, for example 3, 1-2."
        case .limit: "This operation exceeds the local processing limit. Select fewer or smaller files."
        case .name: "Choose a filename without slashes, control characters, or a leading period."
        }
    }
}

public struct MediaEngine: Sendable {
    public static let maximumInputCount = 160
    public static let maximumOCRPages = 160
    public static let maximumPDFPages = 1000

    public init() {}
    public func inspect(_ input: URL) throws -> MediaInfo {
        let source = try ConversionEngine().source(for: input, pageIndex: 0)
        switch source {
        case let .page(pdf, _, _): return MediaInfo(quickFormats: pdf.pageCount == 1 ? source.targets : [], format: "PDF", isPDF: true, pageCount: pdf.pageCount)
        case let .image(_, id, _):
            return MediaInfo(quickFormats: source.targets, format: UTType(id)?.preferredFilenameExtension?.uppercased() ?? "Image", isPDF: false, pageCount: 1)
        }
    }

    private func validate(_ inputs: [URL], _ recipe: MediaRecipe, _ index: Int) throws {
        guard (1...Self.maximumInputCount).contains(inputs.count), (0..<recipe.outputCount(for: inputs)).contains(index),
              recipe.quality.isFinite, (0...1).contains(recipe.quality),
              recipe.longEdge.map({ (1...32000).contains($0) }) ?? true,
              MediaEncoding.available.contains(recipe.encoding) else { throw MediaError.selection }
        if let name = recipe.name {
            guard !name.isEmpty, !name.hasPrefix("."), !name.contains("/"), !name.contains(":"),
                  name.utf8.count <= 180, name.rangeOfCharacter(from: .controlCharacters) == nil else { throw MediaError.name }
        }
        switch recipe.mode {
        case .individual:
            guard recipe.pages == nil, recipe.paper == .original else { throw MediaError.selection }
        case .merge:
            guard inputs.count >= 2, recipe.encoding == .pdf, recipe.pages == nil else { throw MediaError.selection }
        case .pages, .extract:
            guard inputs.count == 1, (1...MediaEngine.maximumPDFPages).contains(recipe.pageCount), recipe.paper == .original,
                  [.png, .jpeg, .pdf].contains(recipe.encoding),
                  recipe.mode != .extract || recipe.encoding == .pdf else { throw MediaError.selection }
            if let pages = recipe.pages {
                guard !pages.isEmpty, pages.count <= recipe.pageCount, Set(pages).count == pages.count,
                      pages.allSatisfy({ (1...recipe.pageCount).contains($0) }) else { throw MediaError.range }
            }
            if recipe.encoding == .pdf && recipe.longEdge != nil { throw MediaError.selection }
        }
    }

    public func deliver(_ inputs: [URL], recipe: MediaRecipe, outputIndex index: Int, directory: URL?) throws -> URL {
        try validate(inputs, recipe, index)
        return try LocalFileIO.publish(input: inputs[recipe.inputIndex(forOutput: index)], directory: directory,
                                       fileExtension: recipe.encoding.pathExtension, baseName: recipe.outputBase(inputs, index: index)) { staged in
            _ = try write(inputs, recipe: recipe, index: index, to: staged, previewPage: nil)
        }
    }

    /// Encodes with the delivery settings; the byte count covers the whole encoded output.
    /// The page index addresses an output file for individual/page jobs, or a page of a combined/selected PDF.
    public func preview(_ inputs: [URL], recipe: MediaRecipe, index: Int) throws -> MediaPreview {
        let combined = recipe.mode == .merge || recipe.mode == .extract
        let unit = combined ? 0 : index
        let page = combined ? index : 0
        try validate(inputs, recipe, unit)
        guard page >= 0 else { throw MediaError.range }
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("Morph-preview-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: scratch) }
        let staged = scratch.appendingPathComponent("Preview." + recipe.encoding.pathExtension)
        guard let original = try write(inputs, recipe: recipe, index: unit, to: staged, previewPage: page) else { throw MediaError.range }
        try Task.checkCancellation()
        let after: CGImage
        let width: Int
        let height: Int
        if recipe.encoding == .pdf {
            guard let doc = PDFDocument(url: staged) else { throw ConversionError.validation }
            guard let pdfPage = doc.page(at: page) else { throw ConversionError.validation }
            let bounds = pdfPage.bounds(for: .cropBox)
            let rotated = pdfPage.rotation % 180 != 0
            let w = rotated ? bounds.height : bounds.width
            let h = rotated ? bounds.width : bounds.height
            guard w.isFinite, h.isFinite, w > 0, h > 0, max(w, h) <= 32000 else { throw ConversionError.size }
            // Report 144-dpi dimensions but allocate only the thumbnail, even for large native-size image pages.
            width = Int(ceil(w * 2))
            height = Int(ceil(h * 2))
            let scale = min(2, 1100 / max(w, h))
            let columns = max(1, Int((w * scale).rounded()))
            let rows = max(1, Int((h * scale).rounded()))
            guard let context = PixelSize.bitmap(width: columns, height: rows) else { throw ConversionError.validation }
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: columns, height: rows))
            context.scaleBy(x: CGFloat(columns) / w, y: CGFloat(rows) / h)
            pdfPage.draw(with: .cropBox, to: context)
            guard let image = context.makeImage() else { throw ConversionError.validation }
            after = image
        } else {
            guard let stream = CGImageSourceCreateWithURL(staged as CFURL, nil),
                  let props = CGImageSourceCopyPropertiesAtIndex(stream, 0, nil) as? [CFString: Any],
                  let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int
            else { throw ConversionError.validation }
            width = w
            height = h
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                            kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: 1100]
            guard let image = CGImageSourceCreateThumbnailAtIndex(stream, 0, options as CFDictionary) else { throw ConversionError.validation }
            after = image
        }
        guard let bytes = try staged.resourceValues(forKeys: [.fileSizeKey]).fileSize, bytes > 0 else { throw ConversionError.validation }
        return MediaPreview(before: original.thumbnail, after: after, originalWidth: original.width, originalHeight: original.height,
                            width: width, height: height, byteCount: bytes, sourceColor: original.thumbnail.colorSpace?.name as String? ?? "Unspecified",
                            outputColor: after.colorSpace?.name as String? ?? "Unspecified",
                            hasAlpha: [.first, .last, .premultipliedFirst, .premultipliedLast].contains(after.alphaInfo))
    }

    private struct Sample {
        let thumbnail: CGImage
        let width, height: Int

        init(_ source: ConversionSource) throws {
            thumbnail = try source.pixels(longEdge: 1100)
            (width, height) = source.displaySize
        }
    }

    private func write(_ inputs: [URL], recipe: MediaRecipe, index: Int, to staged: URL, previewPage: Int?) throws -> Sample? {
        if recipe.mode == .merge || recipe.mode == .extract || (recipe.mode == .pages && recipe.encoding == .pdf) {
            return try writePDF(inputs, recipe: recipe, index: index, to: staged, previewPage: previewPage)
        }
        let input = inputs[recipe.inputIndex(forOutput: index)]
        let pageIndex = recipe.mode == .pages ? (recipe.pages?[index] ?? (index + 1)) - 1 : nil
        let source = try ConversionEngine().source(for: input, pageIndex: pageIndex)
        if recipe.mode == .pages {
            guard case let .page(pdf, _, _) = source else { throw MediaError.selection }
            guard recipe.pageCount == pdf.pageCount else { throw MediaError.changedPages }
        }
        let image = try source.pixels(longEdge: recipe.longEdge)
        try Task.checkCancellation()
        try ConversionEngine.encode(image, as: recipe.encoding, into: staged, jpegQuality: recipe.quality)
        try Task.checkCancellation()
        try ConversionEngine.verify(staged, format: recipe.encoding, width: image.width, height: image.height)
        return previewPage == nil ? nil : try Sample(source)
    }

    /// Insert real PDF pages to retain selectable text, rotation and page annotations.
    private func writePDF(_ inputs: [URL], recipe: MediaRecipe, index: Int, to staged: URL, previewPage: Int?) throws -> Sample? {
        let output = PDFDocument()
        var sample: Sample?
        var totalBytes = 0
        var combinedPixels = 0
        var expected = [CGRect]()
        for input in inputs {
            try Task.checkCancellation()
            try autoreleasepool {
                let bytes = try LocalFileIO.read(input)
                totalBytes += bytes.count
                guard totalBytes <= 256 * 1024 * 1024 else { throw MediaError.limit }
                let first = try ConversionEngine().source(data: bytes, pageIndex: 0)
                switch first {
                case let .page(doc, _, _):
                    guard recipe.paper == .original, recipe.longEdge == nil else { throw MediaError.selection }
                    guard recipe.mode == .merge || recipe.pageCount == doc.pageCount else { throw MediaError.changedPages }
                    let numbers: [Int]
                    switch recipe.mode {
                    case .pages: numbers = [recipe.pages?[index] ?? (index + 1)]
                    case .extract: numbers = recipe.pages ?? Array(1...doc.pageCount)
                    case .merge: numbers = Array(1...doc.pageCount)
                    case .individual: throw MediaError.selection
                    }
                    guard expected.count + numbers.count <= Self.maximumPDFPages else { throw MediaError.limit }
                    for number in numbers {
                        try Task.checkCancellation()
                        let source = try ConversionEngine.page(doc, index: number - 1)
                        guard let page = doc.page(at: number - 1)?.copy() as? PDFPage else { throw ConversionError.damaged }
                        if expected.count == previewPage { sample = try Sample(source) }
                        expected.append(page.bounds(for: .cropBox))
                        output.insert(page, at: output.pageCount)
                    }
                case .image:
                    guard recipe.mode == .merge else { throw MediaError.selection }
                    let image = try first.pixels(longEdge: recipe.longEdge)
                    combinedPixels += image.width * image.height
                    guard combinedPixels <= 100_000_000 else { throw MediaError.limit }
                    let page = try imagePage(image, paper: recipe.paper)
                    if expected.count == previewPage { sample = try Sample(first) }
                    expected.append(page.bounds(for: .cropBox))
                    guard expected.count <= Self.maximumPDFPages else { throw MediaError.limit }
                    output.insert(page, at: output.pageCount)
                }
            }
        }
        if let previewPage, !expected.indices.contains(previewPage) { throw MediaError.range }
        try Task.checkCancellation()
        guard output.write(to: staged), let checked = CGPDFDocument(staged as CFURL), checked.numberOfPages == expected.count
        else { throw ConversionError.validation }
        for (i, bounds) in expected.enumerated() {
            try Task.checkCancellation()
            guard let page = checked.page(at: i + 1), let context = PixelSize.bitmap(width: 24, height: 24) else { throw ConversionError.validation }
            let box = page.getBoxRect(.cropBox)
            guard abs(box.width - bounds.width) < 0.01, abs(box.height - bounds.height) < 0.01 else { throw ConversionError.validation }
            context.concatenate(page.getDrawingTransform(.cropBox, rect: CGRect(x: 0, y: 0, width: 24, height: 24), rotate: 0, preserveAspectRatio: true))
            context.drawPDFPage(page)
            guard context.makeImage() != nil else { throw ConversionError.validation }
        }
        return sample
    }

    private func imagePage(_ image: CGImage, paper: MediaPaper) throws -> PDFPage {
        let data = NSMutableData()
        var box = paper.bounds(for: image)
        guard let consumer = CGDataConsumer(data: data), let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { throw ConversionError.encoding }
        context.beginPDFPage(nil)
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(box)
        let scale = min(box.width / CGFloat(image.width), box.height / CGFloat(image.height))
        let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        let frame = CGRect(x: (box.width - size.width) / 2, y: (box.height - size.height) / 2, width: size.width, height: size.height)
        context.draw(image, in: frame)
        context.endPDFPage()
        context.closePDF()
        guard let page = PDFDocument(data: data as Data)?.page(at: 0) else { throw ConversionError.encoding }
        return page
    }

    /// Performs on-device recognition on the rendered page, including images with sparse native text layers.
    public func recognizedText(_ inputs: [URL]) throws -> String {
        guard (1...Self.maximumInputCount).contains(inputs.count) else { throw MediaError.limit }
        var text = [String]()
        var characters = 0
        var pageCount = 0
        for input in inputs {
            let first = try ConversionEngine().source(for: input, pageIndex: 0)
            let doc: PDFDocument?
            if case let .page(pdf, _, _) = first { doc = pdf } else { doc = nil }
            let count = doc?.pageCount ?? 1
            pageCount += count
            guard pageCount <= Self.maximumOCRPages else { throw MediaError.limit }
            for page in 0..<count {
                try Task.checkCancellation()
                let result = try autoreleasepool {
                    let source = try doc.map { try ConversionEngine.page($0, index: page) } ?? first
                    let image = try source.pixels(longEdge: 2800)
                    let request = VNRecognizeTextRequest()
                    request.recognitionLevel = .accurate
                    request.automaticallyDetectsLanguage = true
                    request.usesLanguageCorrection = true
                    try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
                    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
                }
                try Task.checkCancellation()
                characters += result.utf8.count
                guard characters <= 2_000_000 else { throw MediaError.limit }
                if !result.isEmpty { text.append(result) }
            }
        }
        guard !text.isEmpty else { throw ContentError.noText }
        return text.joined(separator: "\n\n")
    }
}

private extension ConversionSource {
    var displaySize: (width: Int, height: Int) {
        switch self {
        case let .page(_, _, size): return (size.width, size.height)
        case let .image(image, _, size):
            let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any]
            let orientation = properties?[kCGImagePropertyOrientation] as? Int ?? 1
            return (5...8).contains(orientation) ? (size.height, size.width) : (size.width, size.height)
        }
    }
}
