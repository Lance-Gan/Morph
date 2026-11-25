import Foundation
import PDFKit

public enum SlideStyle: String, CaseIterable, Codable, Sendable { case studio, paper }
public enum SlideDensity: String, CaseIterable, Codable, Sendable { case concise, standard }
public enum SlideMode: String, CaseIterable, Codable, Sendable { case faithful, presentation, visualCopy }
public enum SlideAudience: String, CaseIterable, Codable, Sendable { case general, technical }
public enum SlidePurpose: String, CaseIterable, Codable, Sendable { case briefing, evidenceReview }

public struct ContentOptions: Codable, Equatable, Sendable {
    public var style: SlideStyle
    public var density: SlideDensity
    public var mode: SlideMode
    public var audience: SlideAudience
    public var purpose: SlidePurpose
    public var targetSlides: Int
    public var editedTitles: [String]

    public init(style: SlideStyle = .studio, density: SlideDensity = .standard, mode: SlideMode = .faithful,
                audience: SlideAudience = .general, purpose: SlidePurpose = .briefing,
                targetSlides: Int = 6, editedTitles: [String] = []) {
        self.style = style
        self.density = density
        self.mode = mode
        self.audience = audience
        self.purpose = purpose
        self.targetSlides = targetSlides
        self.editedTitles = editedTitles
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(style: try c.decodeIfPresent(SlideStyle.self, forKey: .style) ?? .studio,
                  density: try c.decodeIfPresent(SlideDensity.self, forKey: .density) ?? .standard,
                  mode: try c.decodeIfPresent(SlideMode.self, forKey: .mode) ?? .faithful,
                  audience: try c.decodeIfPresent(SlideAudience.self, forKey: .audience) ?? .general,
                  purpose: try c.decodeIfPresent(SlidePurpose.self, forKey: .purpose) ?? .briefing,
                  targetSlides: try c.decodeIfPresent(Int.self, forKey: .targetSlides) ?? 6,
                  editedTitles: try c.decodeIfPresent([String].self, forKey: .editedTitles) ?? [])
    }
}

enum ContentError: LocalizedError {
    case staleOutline, unsupported, package, noText, locked, limit, verification
    var errorDescription: String? {
        switch self {
        case .staleOutline: "The slide plan changed. Review the outline again before exporting."
        case .unsupported: "Choose a PDF or a Word document (.docx)."
        case .package: "This document is damaged, encrypted, or uses an unsupported package format."
        case .noText: "No readable content was found. Try a higher-resolution scan or a document with selectable text."
        case .locked: "The PDF restricts copying or requires a password."
        case .limit: "This document exceeds the local processing limit. Split it into smaller sections and try again."
        case .verification: "Morph could not verify the exported document."
        }
    }
}

enum ContentBlock {
    case heading(String)
    case text(String)
    case table([[String]])
    case picture(ContentPicture)
    case chart(ContentChart)
}
struct ContentSection {
    var title: String
    var blocks: [ContentBlock]
}
struct ContentDocument {
    let title: String
    var sections: [ContentSection]
}

public struct ContentEngine: Sendable {
    public init() {}
    private let fileLimit = 48 * 1024 * 1024

    public func targets(for input: URL) throws -> [OutputFormat] {
        try inspect(input).formats
    }

    public func inspect(_ input: URL) throws -> (isPDF: Bool, formats: [OutputFormat]) {
        let data = try LocalFileIO.read(input, limit: fileLimit)
        let isPDF = data.starts(with: "%PDF-".utf8)
        if isPDF {
            _ = try checkedPDF(data)
        } else if data.starts(with: [0x50, 0x4b, 0x03, 0x04]) {
            let package = try OfficePackage(data)
            guard package.entries["word/document.xml"] != nil else { return (false, []) }
            _ = try WordReader.mainDocument(package)
        } else { return (false, []) }
        return (isPDF, [.pptx, .markdown, .opml])
    }

    public func presentationModes(for input: URL) throws -> [SlideMode] {
        guard try targets(for: input).contains(.pptx) else { return [] }
        return try LocalFileIO.read(input, limit: fileLimit).starts(with: "%PDF-".utf8)
            ? [.faithful, .presentation, .visualCopy] : [.faithful, .presentation]
    }

    public func slideOutline(for input: URL, options: ContentOptions) throws -> [String] {
        try presentation(for: input, options: options).titles
    }

    private func presentation(for input: URL, options: ContentOptions) throws -> EditablePresentation {
        if options.mode == .visualCopy {
            let data = try LocalFileIO.read(input, limit: fileLimit)
            guard data.starts(with: "%PDF-".utf8) else { throw ContentError.unsupported }
            return try EditablePresentation(pageImages: PDFContentReader.visualPages(checkedPDF(data)), options: options)
        }
        return try EditablePresentation(read(input), options: options)
    }

    public func outline(for input: URL) throws -> [String] {
        try read(input).sections.map(\.title)
    }

    public func convert(_ input: URL, to format: OutputFormat, directory: URL? = nil,
                        options: ContentOptions = .init()) throws -> URL {
        let ext: String
        switch format {
        case .pptx: ext = "pptx"
        case .markdown: ext = "md"
        case .opml: ext = "opml"
        default: throw ContentError.unsupported
        }
        return try LocalFileIO.publish(input: input, directory: directory, fileExtension: ext) { staged in
            switch format {
            case .pptx:
                let presentation = try presentation(for: input, options: options)
                try presentation.data().write(to: staged)
                try presentation.verify(Data(contentsOf: staged))
            case .markdown:
                let markdown = try read(input).markdown
                try Data(markdown.utf8).write(to: staged)
                guard try String(contentsOf: staged, encoding: .utf8) == markdown else { throw ContentError.verification }
            case .opml:
                let document = try read(input)
                try Data(document.opml.utf8).write(to: staged)
                let xml = try officeXML(Data(contentsOf: staged))
                guard xml.rootElement()?.name == "opml",
                      try xml.nodes(forXPath: "/opml/body/outline").count == document.sections.count else { throw ContentError.verification }
            default: throw ContentError.unsupported
            }
        }
    }

    private func read(_ input: URL) throws -> ContentDocument {
        let data = try LocalFileIO.read(input, limit: fileLimit)
        let title = input.deletingPathExtension().lastPathComponent
        let document: ContentDocument
        if data.starts(with: "%PDF-".utf8) {
            document = try PDFContentReader.read(checkedPDF(data), title: title)
        } else {
            document = try WordReader.read(OfficePackage(data), title: title)
        }
        guard !document.sections.isEmpty else { throw ContentError.noText }
        return document
    }

    private func checkedPDF(_ data: Data) throws -> PDFDocument {
        guard let pdf = PDFDocument(data: data), pdf.pageCount > 0 else { throw ContentError.package }
        guard !pdf.isEncrypted && pdf.allowsCopying else { throw ContentError.locked }
        guard pdf.pageCount <= 160 else { throw ContentError.limit }
        return pdf
    }
}

func xmlText(_ text: String) -> String {
    let clean = String(text.unicodeScalars.filter { $0.value >= 32 || [9, 10, 13].contains($0.value) })
    return clean.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
}

func officeXML(_ data: Data) throws -> XMLDocument {
    // Accept UTF-8 package parts only; prohibit DTD/entity expansion, external loads and XInclude.
    guard let source = String(data: data, encoding: .utf8), !source.utf8.contains(0),
          !source.contains("<!DOCTYPE"), !source.contains("<!ENTITY") else { throw ContentError.package }
    return try XMLDocument(data: data, options: [.nodeLoadExternalEntitiesNever])
}

extension ContentDocument {
    // Exporters share the same inferred hierarchy and source sequence.
    var slideSections: [ContentSection] {
        sections.flatMap { source -> [ContentSection] in
            var current = ContentSection(title: source.title, blocks: [])
            var groups = [ContentSection]()
            for block in source.blocks {
                if case let .heading(name) = block {
                    if !current.blocks.isEmpty { groups.append(current) }
                    current = ContentSection(title: name, blocks: [])
                } else { current.blocks.append(block) }
            }
            if !current.blocks.isEmpty || groups.isEmpty { groups.append(current) }
            return groups
        }
    }

    var markdown: String {
        var lines = ["# " + markdownText(title)]
        for section in sections {
            lines.append("## " + markdownText(section.title))
            for block in section.blocks {
                switch block {
                case let .heading(title): lines.append("### " + markdownText(title))
                case let .chart(chart): lines.append(markdownTable(chart.rows))
                case let .text(text): lines.append(markdownText(text))
                case let .picture(picture):
                    lines.append("![\(markdownText(picture.label))](data:image/jpeg;base64,\(picture.jpeg.base64EncodedString()))")
                case let .table(rows): lines.append(markdownTable(rows))
                }
            }
        }
        return lines.joined(separator: "\n\n") + "\n"
    }

    var opml: String {
        let sectionsXML = sections.map { section in
            var leaves = "", subheading = false
            for block in section.blocks {
                let content: [String]
                switch block {
                case let .heading(title):
                    if subheading { leaves += "</outline>" }
                    leaves += "<outline text=\"\(xmlText(title))\">"
                    subheading = true
                    continue
                case let .text(text): content = [text]
                case let .picture(picture): content = [picture.label]
                case let .chart(chart): content = chart.rows.map { $0.joined(separator: " · ") }
                case let .table(rows): content = rows.map { $0.joined(separator: " · ") }
                }
                leaves += content.map { "<outline text=\"\(xmlText($0))\"/>" }.joined()
            }
            if subheading { leaves += "</outline>" }
            return "<outline text=\"\(xmlText(section.title))\">\(leaves)</outline>"
        }.joined()
        return "<?xml version=\"1.0\" encoding=\"UTF-8\"?><opml version=\"2.0\"><head><title>\(xmlText(title))</title></head><body>\(sectionsXML)</body></opml>"
    }

    private func markdownTable(_ rows: [[String]]) -> String {
        guard let width = rows.map(\.count).max(), width > 0 else { return "" }
        let rendered = rows.map { row in
            let cells = (0..<width).map { index in
                index < row.count ? markdownText(row[index]).replacingOccurrences(of: "|", with: "\\|")
                    .replacingOccurrences(of: "\n", with: "<br>") : ""
            }
            return "| " + cells.joined(separator: " | ") + " |"
        }
        let divider = "| " + Array(repeating: "---", count: width).joined(separator: " | ") + " |"
        return ([rendered[0], divider] + rendered.dropFirst()).joined(separator: "\n")
    }

    private func markdownText(_ value: String) -> String {
        var text = value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
        for mark in ["\\", "[", "]", "*", "_", "\u{60}", "#", ">"] {
            text = text.replacingOccurrences(of: mark, with: "\\" + mark)
        }
        return text
    }
}
