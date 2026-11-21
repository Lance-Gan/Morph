import AppKit
import PDFKit
import Vision

enum PDFContentReader {
    static func read(_ pdf: PDFDocument, title: String) throws -> ContentDocument {
        var sections: [ContentSection] = []
        var imageBytes = 0, characterCount = 0
        for index in 0..<pdf.pageCount {
            try Task.checkCancellation()
            let section: ContentSection = try autoreleasepool {
                guard let page = pdf.page(at: index) else { throw ContentError.package }
                let embedded = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let raw = embedded.isEmpty ? try recognize(page) : embedded
                characterCount += raw.utf8.count
                guard characterCount <= 2_000_000 else { throw ContentError.limit }
                var lines = raw.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                let pageLabel = "Page \(index + 1)"
                let heading = lines.first.flatMap { line in line.count <= 84 && !line.contains("\t") ? line : nil }
                if heading != nil { lines.removeFirst() }
                var blocks = contentBlocks(lines)
                if !embedded.isEmpty || lines.isEmpty && heading == nil {
                    for image in try pictures(on: page, remaining: 16 * 1024 * 1024 - imageBytes) {
                        imageBytes += image.jpeg.count
                        blocks.append(.picture(image))
                    }
                }
                return ContentSection(title: heading ?? pageLabel, blocks: blocks)
            }
            // Keep the page reference for unreadable or blank pages inside an otherwise usable report.
            sections.append(section)
        }
        guard sections.enumerated().contains(where: { !$0.element.blocks.isEmpty || $0.element.title != "Page \($0.offset + 1)" }) else {
            throw ContentError.noText
        }
        return ContentDocument(title: title, sections: sections)
    }

    private static func contentBlocks(_ lines: [String]) -> [ContentBlock] {
        var blocks = [ContentBlock](), rows = [[String]](), paragraph = [String]()
        func flushParagraph() {
            if !paragraph.isEmpty { blocks.append(.text(paragraph.joined(separator: " "))); paragraph.removeAll() }
        }
        func flushTable() {
            if rows.count >= 2, Set(rows.map(\.count)).count == 1 { blocks.append(.table(rows)) }
            else { blocks.append(contentsOf: rows.map { .text($0.joined(separator: "    ")) }) }
            rows.removeAll()
        }
        for line in lines {
            let cells = line.split(separator: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
            if cells.count >= 2 { flushParagraph(); rows.append(cells) }
            else {
                flushTable()
                paragraph.append(line)
                if ".!?。！？".contains(line.last ?? " ") || paragraph.count >= 4 { flushParagraph() }
            }
        }
        flushTable(); flushParagraph()
        return blocks
    }

    private static func recognize(_ page: PDFPage) throws -> String {
        guard let ref = page.pageRef else { throw ContentError.package }
        let bounds = page.bounds(for: .cropBox)
        let rotated = abs(page.rotation) % 180 != 0
        let w = rotated ? bounds.height : bounds.width
        let h = rotated ? bounds.width : bounds.height
        guard w.isFinite, h.isFinite, w > 0, h > 0 else { throw ContentError.package }
        let scale = min(3, 2200 / max(w, h))
        let width = max(1, Int(ceil(w * scale))), height = max(1, Int(ceil(h * scale)))
        let canvas = CGRect(x: 0, y: 0, width: width, height: height)
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw ContentError.limit }
        context.setFillColor(CGColor(gray: 1, alpha: 1)); context.fill(canvas)
        context.concatenate(ref.getDrawingTransform(.cropBox, rect: canvas, rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(ref)
        guard let image = context.makeImage() else { throw ContentError.package }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        try Task.checkCancellation()
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    // Preserve direct JPEG image XObjects on text pages as independent slide pictures.
    // Other filter chains, masks and vector drawings need a richer document model.
    private static func pictures(on page: PDFPage, remaining: Int) throws -> [ContentPicture] {
        guard let dictionary = page.pageRef?.dictionary else { return [] }
        var resources: CGPDFDictionaryRef?, objects: CGPDFDictionaryRef?
        guard CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources), let resources,
              CGPDFDictionaryGetDictionary(resources, "XObject", &objects), let objects else { return [] }
        var result = [ContentPicture](), budget = remaining, tooLarge = false
        CGPDFDictionaryApplyBlock(objects, { _, value, _ in
            var stream: CGPDFStreamRef?
            guard CGPDFObjectGetValue(value, .stream, &stream), let stream,
                  let dict = CGPDFStreamGetDictionary(stream) else { return true }
            var name: UnsafePointer<CChar>?, filter: UnsafePointer<CChar>?
            var length: CGPDFInteger = 0
            guard CGPDFDictionaryGetName(dict, "Subtype", &name), let name, String(cString: name) == "Image",
                  CGPDFDictionaryGetName(dict, "Filter", &filter), let filter, String(cString: filter) == "DCTDecode",
                  CGPDFDictionaryGetInteger(dict, "Length", &length), length > 0, length <= 16 * 1024 * 1024 else { return true }
            var format = CGPDFDataFormat.raw
            if let data = CGPDFStreamCopyData(stream, &format) as Data?, format == .jpegEncoded,
               let picture = ContentPicture(data, label: "Figure \(result.count + 1)") {
                budget -= picture.jpeg.count
                if budget < 0 { tooLarge = true; return false }
                result.append(picture)
            }
            return !Task.isCancelled
        }, nil)
        try Task.checkCancellation()
        if tooLarge { throw ContentError.limit }
        return result
    }
}
