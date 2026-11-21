import CoreGraphics
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum OutputFormat: String, CaseIterable, Sendable {
    case jpeg, png, pdf

    fileprivate var type: UTType {
        switch self {
        case .jpeg: return .jpeg
        case .png: return .png
        case .pdf: return .pdf
        }
    }
    fileprivate var pathExtension: String { self == .jpeg ? "jpg" : rawValue }
}

enum ConversionError: LocalizedError {
    case file, unsupported, damaged, size, pages, locked, encoding, validation, delivery(Int32)
    var errorDescription: String? {
        switch self {
        case .file: return "请选择可读取的本地普通文件。符号链接和文件夹无法转换。"
        case .unsupported: return "支持 PNG、JPEG、HEIC 和单页 PDF。请选择其他文件或目标格式。"
        case .damaged: return "文件不完整，或系统无法解码其内容。"
        case .size: return "文件超出转换限制（128 MiB、5000 万像素或单边 32000 像素）。"
        case .pages: return "请选择单页 PDF 或静态图片；多页和多帧文件需先拆分。"
        case .locked: return "PDF 受密码或复制权限保护。"
        case .encoding: return "无法写入完整输出。请检查目录写入权限和剩余空间。"
        case .validation: return "生成文件未通过重新打开验证。"
        case let .delivery(code):
            return "无法在原目录安全保存（\(String(cString: strerror(code)))）。请将文件移至可写入的本地文件夹。"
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
        let source = try source(for: input)
        guard source.targets.contains(format) else { throw ConversionError.unsupported }
        try Task.checkCancellation()
        let image = try source.pixels()
        try Task.checkCancellation()
        let directory = input.deletingLastPathComponent()
        let scratch = directory.appendingPathComponent(".morph-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false,
                                               attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: scratch) }
        let staged = scratch.appendingPathComponent("render.\(format.pathExtension)")
        try Self.encode(image, as: format, into: staged)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: staged.path)
        try Task.checkCancellation()
        try Self.verify(staged, format: format, width: image.width, height: image.height)
        return try Self.publish(staged, beside: input, as: format)
    }

    private func source(for url: URL) throws -> ConversionSource {
        try Task.checkCancellation()
        // Pin the opened file. A renamed input, directory, FIFO or link cannot redirect decoding.
        guard url.isFileURL, url.host(percentEncoded: false).map({ $0.isEmpty || $0 == "localhost" }) ?? true,
              !url.path.contains("\0") else { throw ConversionError.file }
        let fd = open(url.path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw ConversionError.file }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? handle.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { throw ConversionError.file }
        let limit = 128 * 1024 * 1024
        guard info.st_size <= limit else { throw ConversionError.size }
        guard info.st_size > 0 else { throw ConversionError.damaged }
        var data = Data()
        while let chunk = try handle.read(upToCount: 1024 * 1024), !chunk.isEmpty {
            try Task.checkCancellation()
            guard data.count + chunk.count <= limit else { throw ConversionError.size }
            data.append(chunk)
        }
        if data.starts(with: "%PDF-".utf8) {
            guard let provider = CGDataProvider(data: data as CFData),
                  let pdf = CGPDFDocument(provider) else { throw ConversionError.damaged }
            guard !pdf.isEncrypted, pdf.allowsCopying else { throw ConversionError.locked }
            guard pdf.numberOfPages == 1 else { throw ConversionError.pages }
            guard let page = pdf.page(at: 1) else { throw ConversionError.damaged }
            let box = page.getBoxRect(.cropBox).intersection(page.getBoxRect(.mediaBox))
            let rotated = page.rotationAngle % 180 != 0
            // Two pixels per point (144 dpi).
            let size = try PixelSize(width: ceil((rotated ? box.height : box.width) * 2),
                                     height: ceil((rotated ? box.width : box.height) * 2))
            return .page(pdf, size)
        }
        guard let image = CGImageSourceCreateWithData(data as CFData, nil),
              let identifier = CGImageSourceGetType(image) as String?,
              [UTType.jpeg.identifier, UTType.png.identifier, UTType.heic.identifier].contains(identifier)
        else { throw ConversionError.unsupported }
        guard CGImageSourceGetCount(image) == 1 else { throw ConversionError.pages }
        guard CGImageSourceGetStatus(image) == .statusComplete,
              let properties = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
              let w = properties[kCGImagePropertyPixelWidth] as? CGFloat,
              let h = properties[kCGImagePropertyPixelHeight] as? CGFloat else { throw ConversionError.damaged }
        return .image(image, identifier, try PixelSize(width: w, height: h))
    }

    private static func encode(_ image: CGImage, as format: OutputFormat, into url: URL) throws {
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
            options[kCGImageDestinationLossyCompressionQuality] = 0.90
            options[kCGImageDestinationBackgroundColor] = CGColor(gray: 1, alpha: 1)
        }
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ConversionError.encoding }
    }

    private static func verify(_ url: URL, format: OutputFormat, width: Int, height: Int) throws {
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

    private static func publish(_ staged: URL, beside input: URL, as format: OutputFormat) throws -> URL {
        let directory = input.deletingLastPathComponent()
        let base = input.deletingPathExtension().lastPathComponent
        for index in 1...10_000 {
            try Task.checkCancellation()
            let suffix = (index == 1 ? "" : " (\(index))") + "." + format.pathExtension
            var stem = base
            while stem.utf8.count + suffix.utf8.count > 255 { stem.removeLast() }
            let url = directory.appendingPathComponent((stem.isEmpty ? "Morph" : stem) + suffix)
            if renamex_np(staged.path, url.path, UInt32(RENAME_EXCL)) == 0 { return url }
            let failure = errno
            guard failure == EEXIST else { throw ConversionError.delivery(failure) }
        }
        throw ConversionError.delivery(EEXIST)
    }
}

private struct PixelSize {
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

private enum ConversionSource {
    case image(CGImageSource, String, PixelSize)
    case page(CGPDFDocument, PixelSize)

    var targets: [OutputFormat] {
        let writable = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        let candidates: [OutputFormat]
        switch self {
        case let .image(_, identifier, _):
            candidates = OutputFormat.allCases.filter { $0.type.identifier != identifier }
        case .page: candidates = [.png, .jpeg]
        }
        return candidates.filter { $0 == .pdf || writable.contains($0.type.identifier) }
    }

    func pixels() throws -> CGImage {
        switch self {
        case let .image(source, _, size):
            let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                            kCGImageSourceCreateThumbnailWithTransform: true,
                                            kCGImageSourceShouldCacheImmediately: true,
                                            kCGImageSourceThumbnailMaxPixelSize: max(size.width, size.height)]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
                  CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else { throw ConversionError.damaged }
            return image
        case let .page(document, size):
            guard let page = document.page(at: 1),
                  let context = PixelSize.bitmap(width: size.width, height: size.height) else { throw ConversionError.damaged }
            let bounds = CGRect(x: 0, y: 0, width: size.width, height: size.height)
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(bounds)
            context.concatenate(page.getDrawingTransform(.cropBox, rect: bounds, rotate: 0, preserveAspectRatio: true))
            context.clip(to: page.getBoxRect(.cropBox))
            context.drawPDFPage(page)
            guard let image = context.makeImage() else { throw ConversionError.damaged }
            return image
        }
    }
}
