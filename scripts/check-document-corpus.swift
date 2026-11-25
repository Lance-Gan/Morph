// Run against the attributed publisher PDF described in docs/CONTENT_CONVERSION.md.
import ConversionCore
import CryptoKit
import Foundation
import PDFKit

guard CommandLine.arguments.count == 3 else {
    fatalError("Usage: check-document-corpus anywidget.pdf NEW_OUTPUT_FOLDER")
}
let input = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
func digest(_ url: URL) throws -> String {
    SHA256.hash(data: try Data(contentsOf: url)).map { String(format: "%02x", $0) }.joined()
}
let expected = "c8ddcca5b044bc5e3a4c48cb23fc3059f305b5799749d4c355de35609f854982"
precondition(try! digest(input) == expected, "Supply the published seven-page PDF")
let manager = FileManager.default
try manager.createDirectory(at: destination, withIntermediateDirectories: false)
let engine = ContentEngine()
let sections = try engine.outline(for: input)
precondition(sections.count == 7 && sections[5] != "3327189")
print(sections)
let markdown = try String(contentsOf: engine.convert(input, to: .markdown, directory: destination), encoding: .utf8)
precondition(markdown.contains("Figure 1") && markdown.contains("Figure 2") && markdown.contains("data:image/jpeg;base64,"))
for mode in SlideMode.allCases {
    let folder = destination.appendingPathComponent(mode.rawValue)
    try manager.createDirectory(at: folder, withIntermediateDirectories: false)
    var options = ContentOptions(mode: mode, audience: .technical, purpose: .evidenceReview, targetSlides: 6)
    var outline = try engine.slideOutline(for: input, options: options)
    if mode == .presentation {
        precondition(outline.count == 6)
        outline[0] = "Evidence from anywidget"
        options.editedTitles = outline
    }
    if mode == .visualCopy { precondition(outline.count == 7) }
    let deck = try engine.convert(input, to: .pptx, directory: folder, options: options)
    print("\(mode.rawValue): \(outline.count) slides, \(try Data(contentsOf: deck).count) bytes")
}
precondition(try! digest(input) == expected)
