import AppKit
import PDFKit
import Vision

enum PDFContentReader {
    static func read(_ pdf: PDFDocument, title: String) throws -> ContentDocument {
        var sections: [ContentSection] = []
        var imageBytes = 0, characterCount = 0
        var references = false
        var marginGraphics = Set<Data>()
        for index in 0..<pdf.pageCount {
            try Task.checkCancellation()
            let section: ContentSection = try autoreleasepool {
                guard let page = pdf.page(at: index) else { throw ContentError.package }
                let bounds = page.bounds(for: .cropBox)
                guard page.numberOfCharacters <= 500_000 else { throw ContentError.limit }
                var lines = nativeLines(on: page)
                let regions = try ImageRegions.on(page)
                let body = bounds.insetBy(dx: 0, dy: bounds.height * 0.15)
                let hasBodyText = lines.contains { body.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
                let hasLargeImage = regions.contains { $0.width * $0.height > bounds.width * bounds.height * 0.30 }
                var recoveredBodyLines = 0
                if lines.isEmpty || !hasBodyText || (lines.count < 4 && hasLargeImage) {
                    let indexed = lines
                    let recovered = try recognize(page).filter { observation in
                        !indexed.contains { $0.overlaps(observation) }
                    }
                    recoveredBodyLines = recovered.filter { $0.frame.intersects(body) && $0.text.count >= 8 }.count
                    lines += recovered
                }
                lines = ordered(lines, in: bounds)
                characterCount += lines.reduce(0) { $0 + $1.text.utf8.count }
                guard characterCount <= 2_000_000 else { throw ContentError.limit }
                let label = "Page \(index + 1)"
                let title = heading(in: &lines) ?? (references ? "References (continued)" : label)
                var blocks = structuredBlocks(lines)
                if title.lowercased() == "references" || blocks.contains(where: {
                    if case let .heading(text) = $0 { text.lowercased() == "references" } else { false }
                }) { references = true }
                let captions = lines.filter { $0.text.range(of: #"^(Fig(ure)?\.?|Table)\s*\d+"#, options: [.regularExpression, .caseInsensitive]) != nil }
                for (ordinal, region) in regions.enumerated() {
                    // Recover readable OCR from full-page scans without embedding the same page twice.
                    if recoveredBodyLines >= 2 && region.width * region.height > bounds.width * bounds.height * 0.60 { continue }
                    let caption = captions.filter { abs($0.frame.midY - region.minY) < 45 && $0.frame.maxX > region.minX && $0.frame.minX < region.maxX }
                        .min { abs($0.frame.midY - region.minY) < abs($1.frame.midY - region.minY) }
                    let name = caption?.text ?? "Figure \(ordinal + 1) · \(label)"
                    let cgImage = try render(page, region: region, maxDimension: 1400).image
                    guard let image = ContentPicture(image: cgImage, label: name) else { throw ContentError.package }
                    let margin = region.maxY < bounds.minY + bounds.height * 0.16 || region.minY > bounds.maxY - bounds.height * 0.16
                    if margin && region.width * region.height < bounds.width * bounds.height * 0.04,
                       !marginGraphics.insert(image.jpeg).inserted { continue }
                    imageBytes += image.jpeg.count
                    guard imageBytes <= 16 * 1024 * 1024 else { throw ContentError.limit }
                    if let caption, let offset = blocks.firstIndex(where: { if case let .text(t) = $0 { t.contains(caption.text) } else { false } }) {
                        blocks.insert(.picture(image), at: offset)
                    } else { blocks.append(.picture(image)) }
                }
                return ContentSection(title: title, blocks: blocks)
            }
            // Keep the page reference for unreadable or blank pages inside an otherwise usable report.
            sections.append(section)
        }
        guard sections.enumerated().contains(where: { !$0.element.blocks.isEmpty || $0.element.title != "Page \($0.offset + 1)" }) else {
            throw ContentError.noText
        }
        return ContentDocument(title: title, sections: sections)
    }

    private static func structuredBlocks(_ lines: [Line]) -> [ContentBlock] {
        guard !lines.isEmpty else { return [] }
        let median = lines.map(\.frame.height).sorted()[lines.count / 2]
        var result = [ContentBlock](), body = [String]()
        for line in lines {
            let known = ["references", "bibliography", "acknowledgements", "summary", "conclusions", "methods", "results", "discussion"]
            let isHeading = known.contains(line.text.lowercased()) ||
                (line.frame.height > median * 1.22 && line.text.count <= 70 && line.text.contains(where: \.isLetter) &&
                 !line.text.contains(":") && !".,;".contains(line.text.last ?? " "))
            if isHeading {
                result += contentBlocks(body)
                body.removeAll(keepingCapacity: true)
                result.append(.heading(line.text))
            } else { body.append(line.text) }
        }
        return result + contentBlocks(body)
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

    private struct Line {
        let text: String
        let frame: CGRect

        func overlaps(_ other: Line) -> Bool {
            let common = frame.intersection(other.frame)
            guard !common.isNull else { return false }
            let area = common.width * common.height
            let samePosition = area > 0.58 * min(frame.width * frame.height, other.frame.width * other.frame.height)
            let native = text.filter(\.isLetter).lowercased()
            let ocr = other.text.filter(\.isLetter).lowercased()
            return samePosition && (native == ocr || (!native.isEmpty && ocr.hasPrefix(native) && native.count * 4 > ocr.count * 3))
        }
    }

    private static func nativeLines(on page: PDFPage) -> [Line] {
        guard page.numberOfCharacters > 0,
              let selection = page.selection(for: NSRange(location: 0, length: page.numberOfCharacters)) else { return [] }
        let center = page.bounds(for: .cropBox).midX
        return selection.selectionsByLine().flatMap { row -> [Line] in
            guard let text = row.string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return [] }
            let bounds = row.bounds(for: page)
            let intact = [Line(text: text, frame: bounds)]
            let gutter = max(8, bounds.height * 0.7)
            guard bounds.minX < center - gutter, bounds.maxX > center + gutter else { return intact }
            func sample(_ x: CGFloat, _ end: CGFloat) -> String {
                let probe = CGRect(x: x, y: bounds.midY - 1, width: end - x, height: 2)
                return page.selection(for: probe)?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            }
            guard sample(center - gutter, center + gutter).isEmpty else { return intact }
            let left = sample(bounds.minX, center - gutter), right = sample(center + gutter, bounds.maxX)
            guard !left.isEmpty, !right.isEmpty,
                  (left + right).filter({ !$0.isWhitespace }) == text.filter({ !$0.isWhitespace }) else { return intact }
            return [Line(text: left, frame: CGRect(x: bounds.minX, y: bounds.minY, width: center - gutter - bounds.minX, height: bounds.height)),
                    Line(text: right, frame: CGRect(x: center + gutter, y: bounds.minY, width: bounds.maxX - center - gutter, height: bounds.height))]
        }
    }

    // Read parallel columns vertically between spanning headings. Requiring a sustained
    // empty gutter keeps short lines, tables and ordinary indents in source order.
    private static func ordered(_ lines: [Line], in bounds: CGRect) -> [Line] {
        guard lines.count >= 4 else { return lines.sorted { $0.frame.midY > $1.frame.midY } }
        let split = bounds.midX
        let left = lines.filter { $0.frame.maxX < split }
        let right = lines.filter { $0.frame.minX >= split }
        guard left.count >= 2, right.count >= 2,
              left.contains(where: { l in right.contains { abs($0.frame.midY - l.frame.midY) < 1.5 * max(l.frame.height, $0.frame.height) } }) else {
            return lines
        }
        var result = [Line](), band = [Line]()
        func flush() {
            result += band.filter { $0.frame.maxX < split }
            result += band.filter { $0.frame.minX >= split }
            band.removeAll(keepingCapacity: true)
        }
        let topToBottom = lines.sorted { $0.frame.midY > $1.frame.midY }
        for line in topToBottom {
            if line.frame.minX < split && line.frame.maxX >= split {
                flush()
                result.append(line)
            } else { band.append(line) }
        }
        flush()
        return result
    }

    private static func heading(in lines: inout [Line]) -> String? {
        guard let first = lines.first, first.text.count <= 100, !first.text.contains("\t"),
              first.text.contains(where: \.isLetter) else { return nil }
        let median = lines.map(\.frame.height).sorted()[lines.count / 2]
        let known = ["references", "bibliography", "acknowledgements", "summary", "discussion", "results", "related work", "statement of need"]
        let prominent = first.frame.height > median * 1.13
        guard prominent || known.contains(first.text.lowercased()) || lines.count == 1 && first.text.count < 65 else { return nil }
        var title = lines.removeFirst().text
        if prominent, let next = lines.first, abs(next.frame.height - first.frame.height) < 1,
           abs(first.frame.minX - next.frame.minX) < 8, first.frame.minY - next.frame.maxY < first.frame.height,
           title.count + next.text.count < 160 {
            title += " " + lines.removeFirst().text
        }
        return title
    }

    private static func render(_ page: PDFPage, region: CGRect? = nil, maxDimension: CGFloat) throws -> (image: CGImage, transform: CGAffineTransform) {
        guard let ref = page.pageRef else { throw ContentError.package }
        let bounds = page.bounds(for: .cropBox)
        let rotated = abs(page.rotation) % 180 != 0
        let w = rotated ? bounds.height : bounds.width, h = rotated ? bounds.width : bounds.height
        guard w.isFinite, h.isFinite, w > 0, h > 0 else { throw ContentError.package }
        let natural = CGRect(x: 0, y: 0, width: w, height: h)
        let transform = ref.getDrawingTransform(.cropBox, rect: natural, rotate: 0, preserveAspectRatio: true)
        let crop = region.map { $0.applying(transform).intersection(natural) } ?? natural
        guard !crop.isNull, crop.width.isFinite, crop.height.isFinite, crop.width > 0, crop.height > 0 else { throw ContentError.package }
        let scale = min(4, maxDimension / max(crop.width, crop.height))
        let width = max(1, Int(ceil(crop.width * scale))), height = max(1, Int(ceil(crop.height * scale)))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw ContentError.limit }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -crop.minX, y: -crop.minY)
        context.concatenate(transform)
        let mapping = context.ctm
        context.drawPDFPage(ref)
        guard let image = context.makeImage() else { throw ContentError.package }
        return (image, mapping)
    }

    static func visualPages(_ document: PDFDocument) throws -> [ContentPicture] {
        var pictures = [ContentPicture](), bytes = 0
        for index in 0..<document.pageCount {
            try Task.checkCancellation()
            let image = try autoreleasepool {
                guard let page = document.page(at: index),
                      let picture = try ContentPicture(image: render(page, maxDimension: 1800).image, label: "Page \(index + 1)") else { throw ContentError.package }
                return picture
            }
            bytes += image.jpeg.count
            guard bytes <= 32 * 1024 * 1024 else { throw ContentError.limit }
            pictures.append(image)
        }
        return pictures
    }

    private static func recognize(_ page: PDFPage) throws -> [Line] {
        let (image, transform) = try render(page, maxDimension: 2200)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        try Task.checkCancellation()
        return (request.results ?? []).compactMap {
            guard let string = $0.topCandidates(1).first?.string else { return nil }
            let pixels = VNImageRectForNormalizedRect($0.boundingBox, image.width, image.height)
            return Line(text: string, frame: pixels.applying(transform.inverted()))
        }
    }
}

// Recover drawn image placements, including nested forms. Quartz paints the visible
// crop with its original filters, masks, colour space and orientation.
private final class ImageRegions {
    var matrix = CGAffineTransform.identity
    var stack = [CGAffineTransform]()
    var frames = [CGRect]()
    var depth = 0
    var limited = false
    var visits = 0

    static func on(_ page: PDFPage) throws -> [CGRect] {
        guard let pageRef = page.pageRef else { return [] }
        let state = ImageRegions()
        let stream = CGPDFContentStreamCreateWithPage(pageRef)
        defer { CGPDFContentStreamRelease(stream) }
        state.scan(stream)
        try Task.checkCancellation()
        guard !state.limited else { throw ContentError.limit }
        let bounds = page.bounds(for: .cropBox)
        return state.frames.map { $0.intersection(bounds) }.filter { !$0.isNull && $0.width >= 32 && $0.height >= 24 }
    }

    private static func context(_ info: UnsafeMutableRawPointer?) -> ImageRegions {
        Unmanaged<ImageRegions>.fromOpaque(info!).takeUnretainedValue()
    }

    private func scan(_ stream: CGPDFContentStreamRef) {
        guard let table = CGPDFOperatorTableCreate() else { limited = true; return }
        defer { CGPDFOperatorTableRelease(table) }
        CGPDFOperatorTableSetCallback(table, "q") { scanner, info in
            let s = ImageRegions.context(info)
            guard s.stack.count < 1024 else { s.limited = true; CGPDFScannerStop(scanner); return }
            s.stack.append(s.matrix)
        }
        CGPDFOperatorTableSetCallback(table, "Q") { _, info in
            let s = ImageRegions.context(info)
            if let matrix = s.stack.popLast() { s.matrix = matrix }
        }
        CGPDFOperatorTableSetCallback(table, "cm") { scanner, info in
            var values = [CGFloat](repeating: 0, count: 6)
            for i in values.indices.reversed() { guard CGPDFScannerPopNumber(scanner, &values[i]) else { return } }
            let s = ImageRegions.context(info)
            s.matrix = CGAffineTransform(a: values[0], b: values[1], c: values[2], d: values[3], tx: values[4], ty: values[5]).concatenating(s.matrix)
        }
        CGPDFOperatorTableSetCallback(table, "Do") { scanner, info in
            let state = ImageRegions.context(info)
            state.visits += 1
            guard state.visits <= 2048, state.depth < 12, !Task.isCancelled else {
                state.limited = true; CGPDFScannerStop(scanner); return
            }
            var name: UnsafePointer<CChar>?
            let parent = CGPDFScannerGetContentStream(scanner)
            guard CGPDFScannerPopName(scanner, &name), let name,
                  let object = CGPDFContentStreamGetResource(parent, "XObject", name) else { return }
            var child: CGPDFStreamRef?, subtype: UnsafePointer<CChar>?
            guard CGPDFObjectGetValue(object, .stream, &child), let child,
                  let dict = CGPDFStreamGetDictionary(child), CGPDFDictionaryGetName(dict, "Subtype", &subtype), let subtype else { return }
            switch String(cString: subtype) {
            case "Image":
                state.frames.append(CGRect(x: 0, y: 0, width: 1, height: 1).applying(state.matrix))
            case "Form":
                var resources: CGPDFDictionaryRef?
                guard CGPDFDictionaryGetDictionary(dict, "Resources", &resources), let resources else { return }
                let childStream = CGPDFContentStreamCreateWithStream(child, resources, parent)
                defer { CGPDFContentStreamRelease(childStream) }
                let matrix = state.matrix, stack = state.stack
                var elements: CGPDFArrayRef?
                if CGPDFDictionaryGetArray(dict, "Matrix", &elements), let elements, CGPDFArrayGetCount(elements) == 6 {
                    var v = [CGFloat](repeating: 0, count: 6)
                    for i in v.indices { guard CGPDFArrayGetNumber(elements, i, &v[i]) else { return } }
                    state.matrix = CGAffineTransform(a: v[0], b: v[1], c: v[2], d: v[3], tx: v[4], ty: v[5]).concatenating(matrix)
                }
                state.stack = []
                state.depth += 1
                state.scan(childStream)
                state.depth -= 1
                state.matrix = matrix
                state.stack = stack
            default: break
            }
        }
        let scanner = CGPDFScannerCreate(stream, table, Unmanaged.passUnretained(self).toOpaque())
        defer { CGPDFScannerRelease(scanner) }
        _ = CGPDFScannerScan(scanner)
    }
}
