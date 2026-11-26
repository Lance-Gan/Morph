import Foundation
import ImageIO
import UniformTypeIdentifiers

struct ContentPicture {
    let label: String
    let jpeg: Data
    let width, height: Int

    init?(_ data: Data, label: String) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String?,
              [UTType.jpeg.identifier, UTType.png.identifier].contains(type),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int,
              w > 0, h > 0, w <= 32000, h <= 32000, w * h <= 50_000_000 else { return nil }
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 1400,
                                        kCGImageSourceCreateThumbnailWithTransform: true]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        self.init(image: image, label: label)
    }

    init?(image: CGImage, label: String) {
        let buffer = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(buffer, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        let settings: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.85,
                                          kCGImageDestinationBackgroundColor: CGColor(gray: 1, alpha: 1)]
        CGImageDestinationAddImage(destination, image, settings as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        jpeg = buffer as Data; width = image.width; height = image.height
        self.label = label
    }
}

enum WordReader {
    static func mainDocument(_ package: OfficePackage) throws -> XMLDocument {
        let types = try officeXML(package.part("[Content_Types].xml"))
        let matches = try types.nodes(forXPath: "/*/*[@PartName='/word/document.xml' and @ContentType='application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml']")
        guard !matches.isEmpty else { throw ContentError.unsupported }
        let doc = try officeXML(package.part("word/document.xml"))
        guard doc.rootElement()?.localName == "document" else { throw ContentError.package }
        return doc
    }

    static func read(_ package: OfficePackage, title: String) throws -> ContentDocument {
        let document = try mainDocument(package)
        defer { withExtendedLifetime(document) {} }
        guard let body = document.rootElement()?.children?.compactMap({ $0 as? XMLElement }).first(where: { $0.localName == "body" }) else {
            throw ContentError.package
        }
        var relationships = [String: String]()
        if package.entries["word/_rels/document.xml.rels"] != nil {
            let doc = try officeXML(package.part("word/_rels/document.xml.rels"))
            for case let rel as XMLElement in doc.rootElement()?.children ?? [] {
                guard rel.value("TargetMode") != "External", let id = rel.value("Id"), let target = rel.value("Target"),
                      !target.contains(".."), !target.contains(":"), !target.hasPrefix("/") else { continue }
                relationships[id] = "word/" + target
            }
        }
        var sections = [ContentSection]()
        var current = ContentSection(title: title, blocks: [])
        var namedSection = false
        var imageBytes = 0
        func appendSection() {
            if !current.blocks.isEmpty || namedSection { sections.append(current) }
        }
        for node in contentChildren(of: body) {
            try Task.checkCancellation()
            if node.localName == "tbl" {
                var rows = [[String]]()
                for row in contentChildren(of: node) where row.localName == "tr" {
                    var cells = [String]()
                    for cell in contentChildren(of: row) where cell.localName == "tc" {
                        let text = cell.descendants(named: "p").map(paragraph).joined(separator: "\n")
                        let span = cell.descendants(named: "gridSpan").first?.value("val").flatMap(Int.init) ?? 1
                        guard span >= 1, cells.count + min(span, 129) <= 128 else { throw ContentError.limit }
                        cells.append(text)
                        cells += Array(repeating: "", count: span - 1)
                    }
                    guard rows.count < 12000 else { throw ContentError.limit }
                    if !cells.isEmpty { rows.append(cells) }
                }
                if !rows.isEmpty { current.blocks.append(.table(rows)) }
            } else if node.localName == "p" {
                let text = paragraph(node)
                let style = node.descendants(named: "pStyle").first?.value("val")?.lowercased() ?? ""
                if !text.isEmpty {
                    if namedSection, style.hasPrefix("heading"), let level = Int(style.dropFirst(7)), level > 1 {
                        current.blocks.append(.heading(text))
                    } else if style.hasPrefix("heading") || style == "title" {
                        appendSection()
                        current = ContentSection(title: text, blocks: [])
                        namedSection = true
                    } else { current.blocks.append(.text(text)) }
                }
                for ref in node.descendants(named: "chart") {
                    guard let id = ref.value("id"), let path = relationships[id], path.hasPrefix("word/charts/"),
                          package.entries[path] != nil else { continue }
                    if let chart = try ContentChart(part: package.part(path, maxBytes: 2 * 1024 * 1024)) {
                        current.blocks.append(.chart(chart))
                    }
                }
                for ref in node.descendants(named: "blip") {
                    guard let id = ref.value("embed"), let path = relationships[id], package.entries[path] != nil else { continue }
                    let data = try package.part(path, maxBytes: 16 * 1024 * 1024)
                    let label = node.descendants(named: "docPr").first?.value("descr") ?? "Figure"
                    if let picture = ContentPicture(data, label: label) {
                        imageBytes += picture.jpeg.count
                        guard imageBytes <= 16 * 1024 * 1024 else { throw ContentError.limit }
                        current.blocks.append(.picture(picture))
                    }
                }
            }
        }
        appendSection()
        return ContentDocument(title: title, sections: sections)
    }

    // A Word content control can stand in for blocks, rows or cells. Only sdtContent
    // participates in document order; its siblings describe the template control.
    private static func contentChildren(of parent: XMLElement) -> [XMLElement] {
        (parent.children ?? []).compactMap { $0 as? XMLElement }.flatMap { child -> [XMLElement] in
            guard child.localName == "sdt", child.uri == parent.uri else { return [child] }
            let contents = (child.children ?? []).compactMap { $0 as? XMLElement }
            guard let content = contents.first(where: { $0.localName == "sdtContent" && $0.uri == child.uri }) else { return [] }
            return contentChildren(of: content)
        }
    }

    private static func paragraph(_ node: XMLNode) -> String {
        var pieces = [String]()
        func collect(_ node: XMLNode) {
            switch node.localName {
            case "t": pieces.append(node.stringValue ?? "")
            case "tab": pieces.append("\t")
            case "br": pieces.append("\n")
            case "del", "drawing", "pict": return
            default:
                for child in node.children ?? [] where child.kind == .element { collect(child) }
            }
        }
        collect(node)
        return pieces.joined().trimmingCharacters(in: .whitespacesAndNewlines)
    }

}

extension XMLElement {
    func descendants(named name: String) -> [XMLElement] {
        (children ?? []).compactMap { $0 as? XMLElement }.flatMap { child in
            child.localName == name ? [child] : child.descendants(named: name)
        }
    }

    func value(_ local: String) -> String? {
        attributes?.first { $0.localName == local }?.stringValue
    }
}
