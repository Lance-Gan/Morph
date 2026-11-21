import Foundation
import PDFKit

public enum SlideStyle: String, CaseIterable, Codable, Sendable { case studio, paper }
public enum SlideDensity: String, CaseIterable, Codable, Sendable { case concise, standard }
public struct ContentOptions: Codable, Equatable, Sendable {
    public var style: SlideStyle
    public var density: SlideDensity
    public init(style: SlideStyle = .studio, density: SlideDensity = .standard) {
        self.style = style
        self.density = density
    }
}

enum ContentError: LocalizedError {
    case unsupported, package, noText, locked, limit, verification
    var errorDescription: String? {
        switch self {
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
        let data = try LocalFileIO.read(input, limit: fileLimit)
        if data.starts(with: "%PDF-".utf8) {
            _ = try checkedPDF(data)
        } else if data.starts(with: [0x50, 0x4b, 0x03, 0x04]) {
            let package = try OfficePackage(data)
            guard package.entries["word/document.xml"] != nil else { return [] }
            _ = try WordReader.mainDocument(package)
        } else { return [] }
        return [.pptx, .markdown, .opml]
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
        let document = try read(input)
        return try LocalFileIO.publish(input: input, directory: directory, fileExtension: ext) { staged in
            switch format {
            case .pptx:
                let presentation = try EditablePresentation(document, options: options)
                try presentation.data().write(to: staged)
                try presentation.verify(Data(contentsOf: staged))
            case .markdown:
                let markdown = document.markdown
                try Data(markdown.utf8).write(to: staged)
                guard try String(contentsOf: staged, encoding: .utf8) == markdown else { throw ContentError.verification }
            case .opml:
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
    var markdown: String {
        var lines = ["# " + markdownText(title)]
        for section in sections {
            lines.append("## " + markdownText(section.title))
            for block in section.blocks {
                switch block {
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
            let leaves = section.blocks.flatMap { block -> [String] in
                switch block {
                case let .text(text): return [text]
                case let .picture(picture): return [picture.label]
                case let .chart(chart): return chart.rows.map { $0.joined(separator: " · ") }
                case let .table(rows): return rows.map { $0.joined(separator: " · ") }
                }
            }.map { "<outline text=\"\(xmlText($0))\"/>" }.joined()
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
