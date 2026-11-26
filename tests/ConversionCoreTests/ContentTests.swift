import CoreGraphics
import CoreText
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers
import XCTest
@testable import ConversionCore

final class ContentTests: XCTestCase {
    private var folder: URL!
    private let engine = ContentEngine()
    override func setUpWithError() throws {
        let root = ProcessInfo.processInfo.environment["MORPH_CONTENT_CAPTURE_DIR"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.temporaryDirectory
        folder = root.appendingPathComponent("Content-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws {
        if ProcessInfo.processInfo.environment["MORPH_CONTENT_CAPTURE_DIR"] == nil { try FileManager.default.removeItem(at: folder) }
        else { print("Synthetic content fixtures: \(folder.path)") }
    }

    func testSelectableMultipageReportAndMultilingualMarkdown() throws {
        let source = try makePDF(scanned: false)
        let before = try Data(contentsOf: source)
        XCTAssertEqual(try engine.targets(for: source), [.pptx, .markdown, .opml])
        let outline = try engine.outline(for: source)
        XCTAssertEqual(outline.count, 3)
        XCTAssertTrue(outline.contains("Field observations"))
        let markdown = try String(contentsOf: engine.convert(source, to: .markdown), encoding: .utf8)
        XCTAssertTrue(markdown.contains("reduced by 18 percent"))
        XCTAssertTrue(markdown.contains("Lumière"))
        let url = try engine.convert(source, to: .pptx)
        let zip = try OfficePackage(Data(contentsOf: url))
        let xml = try String(decoding: zip.part("ppt/slides/slide1.xml"), as: UTF8.self)
        XCTAssertTrue(xml.contains("<a:t>Field observations</a:t>"))
        XCTAssertTrue(xml.contains("reduced by 18 percent"))
        XCTAssertEqual(try Data(contentsOf: source), before)
        let renamed = folder.appendingPathComponent("Field notes.unknown")
        try FileManager.default.copyItem(at: source, to: renamed)
        XCTAssertEqual(try engine.targets(for: renamed), [.pptx, .markdown, .opml])
        let opml = try officeXML(Data(contentsOf: engine.convert(source, to: .opml)))
        XCTAssertEqual(try opml.nodes(forXPath: "/opml/body/outline").count, 3)
    }

    func testScannedPDFUsesLocalOCR() throws {
        let source = try makePDF(scanned: true)
        let doc = try XCTUnwrap(PDFDocument(url: source))
        XCTAssertTrue((doc.page(at: 0)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        let markdown = try String(contentsOf: engine.convert(source, to: .markdown), encoding: .utf8)
        XCTAssertTrue(markdown.localizedCaseInsensitiveContains("Field observations"), markdown)
        XCTAssertTrue(markdown.contains("18"), markdown)
    }

    func testWordExportsEditableTablePicturesAndAllSections() throws {
        let source = try makeWord()
        let before = try Data(contentsOf: source)
        let headings = try engine.outline(for: source)
        XCTAssertEqual(headings, ["Quarterly findings", "Measurements", "Résultats"])
        let deck = try engine.convert(source, to: .pptx, options: .init(style: .paper, density: .concise))
        let package = try OfficePackage(Data(contentsOf: deck))
        let paths = package.entries.keys.filter { $0.hasPrefix("ppt/slides/slide") && $0.hasSuffix(".xml") }
        let pages = try paths.map { try officeXML(package.part($0)) }
        func descendants(_ root: XMLNode, named: String) -> [XMLNode] {
            (root.children ?? []).flatMap { child -> [XMLNode] in
                child.localName == named ? [child] : descendants(child, named: named)
            }
        }
        let cells = pages.compactMap { $0.rootElement() }.flatMap { descendants($0, named: "graphicData") }
            .compactMap { $0 as? XMLElement }.filter { $0.attribute(forName: "uri")?.stringValue == "http://schemas.openxmlformats.org/drawingml/2006/table" }
            .flatMap { descendants($0, named: "tc") }.map { descendants($0, named: "t").compactMap(\.stringValue).joined() }
        XCTAssertEqual(cells, ["Station", "Salinity", "Date", "Lagoon", "18.4", "May 10", "Tidal basin", "19.3", "May 11"])
        XCTAssertTrue(cells.contains("18.4"))
        XCTAssertTrue(cells.contains("Lagoon"))
        XCTAssertTrue(cells.contains("Tidal basin"))
        let chartPart = try XCTUnwrap(package.entries.keys.first { $0.hasPrefix("ppt/charts/chart") && $0.hasSuffix(".xml") })
        let chart = try officeXML(package.part(chartPart))
        XCTAssertEqual(try chart.nodes(forXPath: "//*[local-name()='numCache']//*[local-name()='v']").map(\.stringValue), ["18.4", "19.3"])
        let dataPart = try XCTUnwrap(package.entries.keys.first { $0.hasPrefix("ppt/embeddings/") })
        let workbook = try OfficePackage(package.part(dataPart))
        let sheet = try officeXML(workbook.part("xl/worksheets/sheet1.xml"))
        XCTAssertEqual(try sheet.nodes(forXPath: "//*[@r='B3']/*[local-name()='v']").first?.stringValue, "19.3")
        let runs = try pages.flatMap { try $0.nodes(forXPath: "//*[local-name()='sp']//*[local-name()='t']").compactMap(\.stringValue) }
        XCTAssertTrue(runs.contains("Quarterly findings"))
        XCTAssertTrue(runs.contains(where: { $0.contains("海岸") }))
        XCTAssertEqual(try pages.flatMap { try $0.nodes(forXPath: "//*[local-name()='pic']") }.count, 1)
        XCTAssertTrue(package.entries.keys.contains(where: { $0.hasPrefix("ppt/media/figure") }))
        let md = try String(contentsOf: engine.convert(source, to: .markdown), encoding: .utf8)
        XCTAssertTrue(md.contains("Lagoon | 18.4"))
        XCTAssertTrue(md.contains("data:image/jpeg;base64,"))
        let second = try engine.convert(source, to: .pptx)
        XCTAssertNotEqual(second, deck)
        XCTAssertEqual(try Data(contentsOf: source), before)
    }

    func testWordContentControlsPreserveVisibleSectionsRowsAndCells() throws {
        func paragraph(_ text: String, heading: Bool = false) -> String {
            let style = heading ? "<w:pPr><w:pStyle w:val=\"Heading1\"/></w:pPr>" : ""
            return "<w:p>\(style)<w:r><w:t>\(text)</w:t></w:r></w:p>"
        }
        func control(_ content: String) -> String {
            "<w:sdt><w:sdtPr><w:alias w:val=\"Template metadata\"/></w:sdtPr><w:sdtContent>\(content)</w:sdtContent></w:sdt>"
        }
        func cell(_ text: String) -> String { "<w:tc>\(paragraph(text))</w:tc>" }
        let section = control(paragraph("Intake results", heading: true) + control(paragraph("Sample collected at dawn.")))
        let header = "<w:tr>\(control(cell("Station")))\(cell("Reading"))</w:tr>"
        let data = control("<w:tr>\(cell("Estuary"))\(control(cell("18.4")))</w:tr>")
        let table = "<w:tbl><w:tblPr/><w:tblGrid><w:gridCol/><w:gridCol/></w:tblGrid>\(header)\(data)</w:tbl>"
        let source = try makeWord(bodyXML: paragraph("Survey", heading: true) + section + table + paragraph("Closing notes.", heading: true))
        let original = try Data(contentsOf: source)
        XCTAssertEqual(try engine.outline(for: source), ["Survey", "Intake results", "Closing notes."])
        let markdown = try String(contentsOf: engine.convert(source, to: .markdown), encoding: .utf8)
        XCTAssertTrue(markdown.contains("Sample collected at dawn."))
        XCTAssertTrue(markdown.contains("| Station | Reading |"))
        XCTAssertTrue(markdown.contains("| Estuary | 18.4 |"))
        XCTAssertFalse(markdown.contains("Template metadata"))
        let deck = try OfficePackage(Data(contentsOf: engine.convert(source, to: .pptx)))
        let slides = deck.entries.keys.filter { $0.hasPrefix("ppt/slides/slide") && $0.hasSuffix(".xml") }
        let cells = try slides.flatMap { name in
            try officeXML(deck.part(name)).rootElement()?.descendants(named: "tbl").flatMap { table in
                table.descendants(named: "tc").map { $0.descendants(named: "t").compactMap(\.stringValue).joined() }
            } ?? []
        }
        XCTAssertEqual(cells, ["Station", "Reading", "Estuary", "18.4"])
        XCTAssertEqual(try Data(contentsOf: source), original)
    }

    func testWideTableReflowsAcrossSlidesWithoutLosingMergedCellAlignment() throws {
        let source = try makeWord()
        let original = try OfficePackage(Data(contentsOf: source))
        var parts: [String: Data] = [:]
        for name in original.entries.keys where !name.hasSuffix("/") { parts[name] = try original.part(name) }
        let originalXML = String(decoding: try XCTUnwrap(parts["word/document.xml"]), as: UTF8.self)
        func cell(_ text: String, span: Int = 1) -> String {
            "<w:tc><w:tcPr><w:gridSpan w:val=\"\(span)\"/></w:tcPr><w:p><w:r><w:t>\(text)</w:t></w:r></w:p></w:tc>"
        }
        let header = "<w:tr>" + cell("Area", span: 2) + cell("Stations", span: 5) + "</w:tr>"
        let rows = (1...24).map { i in "<w:tr>" + (1...7).map { j in cell("R\(i)C\(j)") }.joined() + "</w:tr>" }.joined()
        let range = try XCTUnwrap(originalXML.range(of: "<w:tbl>.*?</w:tbl>", options: .regularExpression))
        parts["word/document.xml"] = Data(originalXML.replacingCharacters(in: range, with: "<w:tbl>\(header)\(rows)</w:tbl>").utf8)
        let wide = folder.appendingPathComponent("Survey matrix.docx")
        try OfficePackage.encode(parts).write(to: wide)
        let markdown = try String(contentsOf: engine.convert(wide, to: .markdown), encoding: .utf8)
        XCTAssertTrue(markdown.contains("| Area |  | Stations |  |  |  |  |"))
        let pptx = try OfficePackage(Data(contentsOf: engine.convert(wide, to: .pptx)))
        let slideNames = pptx.entries.keys.filter { $0.hasPrefix("ppt/slides/slide") && $0.hasSuffix(".xml") }
        let tableTexts = try slideNames.flatMap { name in
            try officeXML(pptx.part(name)).rootElement()?.descendants(named: "tbl").flatMap { table in
                table.descendants(named: "tc").map { $0.descendants(named: "t").compactMap(\.stringValue).joined() }
            } ?? []
        }
        for i in 1...24 {
            for j in 1...7 {
                XCTAssertEqual(tableTexts.filter { $0 == "R\(i)C\(j)" }.count, 1)
            }
        }
    }

    func testNonDocumentZipAndInvalidXMLCannotPublish() throws {
        let generic = folder.appendingPathComponent("Archive.docx")
        try OfficePackage.encode(["notes.txt": Data("test".utf8)]).write(to: generic)
        XCTAssertTrue(try engine.targets(for: generic).isEmpty)
        XCTAssertThrowsError(try engine.convert(generic, to: .pptx))
        XCTAssertThrowsError(try officeXML(Data("<!DOCTYPE example><example/>".utf8)))
        let source = folder.appendingPathComponent("Blank.pdf")
        var bounds = CGRect(x: 0, y: 0, width: 160, height: 120)
        let ctx = try XCTUnwrap(CGContext(source as CFURL, mediaBox: &bounds, nil))
        ctx.beginPDFPage(nil); ctx.endPDFPage(); ctx.closePDF()
        XCTAssertThrowsError(try engine.convert(source, to: .markdown))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("Blank.md").path))
    }

    func testMixedScanWithSelectableFolioReadsBodyAndKeepsFolioOnce() throws {
        let url = folder.appendingPathComponent("Mixed scan.pdf")
        var bounds = CGRect(x: 0, y: 0, width: 600, height: 500)
        let page = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &bounds, nil))
        page.beginPDFPage(nil)
        let image = try bitmap(width: 1200, height: 1000)
        image.scaleBy(x: 2, y: 2)
        plate(image, index: 0)
        page.draw(try XCTUnwrap(image.makeImage()), in: bounds)
        text("Folio 37", at: CGPoint(x: 240, y: 25), size: 14, in: page)
        page.endPDFPage()
        page.closePDF()
        let native = PDFDocument(url: url)?.page(at: 0)?.string ?? ""
        XCTAssertEqual(native.trimmingCharacters(in: .whitespacesAndNewlines), "Folio 37")
        let original = try Data(contentsOf: url)
        let exported = try String(contentsOf: engine.convert(url, to: .markdown), encoding: .utf8)
        XCTAssertTrue(exported.localizedCaseInsensitiveContains("Field observations"))
        XCTAssertTrue(exported.localizedCaseInsensitiveContains("18 percent"))
        XCTAssertEqual(exported.components(separatedBy: "Folio 37").count, 2, exported)
        XCTAssertFalse(exported.contains("data:image"))
        XCTAssertEqual(try Data(contentsOf: url), original)
    }

    func testMarginFolioKeepsFigureAndFindsSmallScannedBody() throws {
        let url = folder.appendingPathComponent("Illustrated log.pdf")
        var box = CGRect(x: 0, y: 0, width: 600, height: 500)
        let page = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &box, nil))
        let illustration = try bitmap(width: 270, height: 150)
        illustration.setFillColor(CGColor(gray: 0.9, alpha: 1))
        illustration.fill(CGRect(x: 0, y: 0, width: 270, height: 150))
        illustration.setFillColor(CGColor(gray: 0.25, alpha: 1))
        illustration.fillEllipse(in: CGRect(x: 52, y: 62, width: 97, height: 74))
        page.beginPDFPage(nil)
        page.draw(try XCTUnwrap(illustration.makeImage()), in: box)
        text("Folio 37", at: CGPoint(x: 250, y: 24), size: 14, in: page)
        page.endPDFPage()
        page.beginPDFPage(nil)
        text("Field station log", at: CGPoint(x: 10, y: 15), size: 22, in: illustration)
        page.draw(try XCTUnwrap(illustration.makeImage()), in: CGRect(x: 35, y: 220, width: 270, height: 150))
        text("Folio 38", at: CGPoint(x: 250, y: 24), size: 14, in: page)
        page.endPDFPage()
        page.closePDF()
        let result = try String(contentsOf: engine.convert(url, to: .markdown), encoding: .utf8)
        XCTAssertTrue(result.localizedCaseInsensitiveContains("Field station log"))
        let parts = result.components(separatedBy: "Folio 38")
        XCTAssertEqual(parts.count, 2)
        let sections = result.components(separatedBy: "\n## ")
        XCTAssertEqual(sections.count, 3)
        XCTAssertTrue(sections[1].contains("data:image/jpeg;base64,"))
    }

    func testTwoColumnBodyReadsDownEachColumnAndRejectsCitationAsHeading() throws {
        let url = folder.appendingPathComponent("Column sample.pdf")
        var bounds = CGRect(x: 0, y: 0, width: 600, height: 500)
        let context = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &bounds, nil))
        context.beginPDFPage(nil)
        for (row, terms) in [["Cedar", "Quartz"], ["Alder", "Opal"], ["Elm", "Ruby"]].enumerated() {
            let y = 400 - 32 * row
            text(terms[0], at: CGPoint(x: 70, y: y), size: 15, in: context)
            text(terms[1], at: CGPoint(x: 340, y: y), size: 15, in: context)
        }
        context.endPDFPage()
        context.beginPDFPage(nil)
        text("3327189", at: CGPoint(x: 60, y: 400), size: 16, in: context)
        text("Source publication entry", at: CGPoint(x: 60, y: 360), size: 16, in: context)
        context.endPDFPage()
        context.closePDF()
        let result = try String(contentsOf: engine.convert(url, to: .markdown), encoding: .utf8)
        let offsets = try ["Cedar", "Alder", "Elm", "Quartz", "Opal", "Ruby"].map { term in
            try XCTUnwrap(result.range(of: term)).lowerBound
        }
        XCTAssertEqual(offsets, offsets.sorted(), result)
        XCTAssertEqual(try engine.outline(for: url).last, "Page 2")
    }

    func testPlannedAndVisualDecksFollowReviewedOutlineAndKeepLegacyOptions() throws {
        let pdf = try makePDF(scanned: false)
        let docx = try makeWord()
        XCTAssertEqual(try engine.presentationModes(for: docx), [.faithful, .presentation])
        XCTAssertEqual(try engine.presentationModes(for: pdf), [.faithful, .presentation, .visualCopy])
        let old = try JSONDecoder().decode(ContentOptions.self, from: Data(#"{"style":"paper","density":"concise"}"#.utf8))
        XCTAssertEqual(old.mode, .faithful)
        var options = ContentOptions(mode: .presentation, audience: .technical, purpose: .evidenceReview, targetSlides: 2)
        var titles = try engine.slideOutline(for: docx, options: options)
        XCTAssertEqual(titles.count, 2)
        titles[0] = "Coastal evidence"
        options.editedTitles = titles
        let planned = try OfficePackage(Data(contentsOf: engine.convert(docx, to: .pptx, options: options)))
        let slide = try officeXML(planned.part("ppt/slides/slide1.xml"))
        XCTAssertTrue(try slide.nodes(forXPath: "//*[local-name()='t']").contains { $0.stringValue == "Coastal evidence" })
        options.editedTitles.append("Stale edit")
        XCTAssertThrowsError(try engine.convert(docx, to: .pptx, options: options))
        let visual = ContentOptions(mode: .visualCopy)
        XCTAssertThrowsError(try engine.convert(docx, to: .pptx, options: visual))
        let copy = try OfficePackage(Data(contentsOf: engine.convert(pdf, to: .pptx, options: visual)))
        XCTAssertEqual(try engine.slideOutline(for: pdf, options: visual), ["Page 1", "Page 2", "Page 3"])
        for page in 1...3 {
            let xml = try officeXML(copy.part("ppt/slides/slide\(page).xml"))
            XCTAssertEqual(try xml.nodes(forXPath: "//*[local-name()='pic']").count, 1)
            XCTAssertTrue(try xml.nodes(forXPath: "//*[local-name()='t']").isEmpty)
        }
    }

    private func text(_ string: String, at point: CGPoint, size: CGFloat, in context: CGContext) {
        let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let attributes = [NSAttributedString.Key(kCTFontAttributeName as String): font]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes))
        context.setFillColor(CGColor(gray: 0.1, alpha: 1))
        context.textPosition = point
        CTLineDraw(line, context)
    }

    private func plate(_ ctx: CGContext, index: Int) {
        ctx.setFillColor(CGColor(gray: 1, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: 600, height: 500))
        let titles = ["Field observations", "Sampling method", "Discussion"]
        text(titles[index], at: CGPoint(x: 36, y: 405), size: 26, in: ctx)
        text("Water loss was reduced by 18 percent.", at: CGPoint(x: 36, y: 354), size: 18, in: ctx)
        text("Lumière and surface temperature were measured.", at: CGPoint(x: 36, y: 312), size: 16, in: ctx)
    }

    private func bitmap(width: Int, height: Int) throws -> CGContext {
        try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    }

    private func makePDF(scanned: Bool) throws -> URL {
        let url = folder.appendingPathComponent(scanned ? "Archive scan.pdf" : "Coastal field report.pdf")
        var bounds = CGRect(x: 0, y: 0, width: 600, height: 500)
        let pdf = try XCTUnwrap(CGContext(url as CFURL, mediaBox: &bounds, nil))
        for index in 0..<(scanned ? 1 : 3) {
            pdf.beginPDFPage(nil)
            if scanned {
                let image = try bitmap(width: 1200, height: 1000)
                image.scaleBy(x: 2, y: 2)
                plate(image, index: index)
                pdf.draw(try XCTUnwrap(image.makeImage()), in: bounds)
            } else {
                plate(pdf, index: index)
                if index == 1 {
                    let jpeg = try makeFigure()
                    let provider = try XCTUnwrap(CGDataProvider(data: jpeg as CFData))
                    let image = try XCTUnwrap(CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent))
                    pdf.draw(image, in: CGRect(x: 40, y: 64, width: 320, height: 180))
                }
            }
            pdf.endPDFPage()
        }
        pdf.closePDF()
        return url
    }

    private func makeFigure() throws -> Data {
        let image = try bitmap(width: 320, height: 180)
        image.setFillColor(CGColor(srgbRed: 0.78, green: 0.90, blue: 0.87, alpha: 1)); image.fill(CGRect(x: 0, y: 0, width: 320, height: 180))
        image.setFillColor(CGColor(srgbRed: 0.10, green: 0.46, blue: 0.43, alpha: 1))
        for (i, h) in [72,110,92,136].enumerated() { image.fill(CGRect(x: 40 + i * 65, y: 16, width: 32, height: h)) }
        let jpeg = NSMutableData()
        let writer = try XCTUnwrap(CGImageDestinationCreateWithData(jpeg, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(writer, try XCTUnwrap(image.makeImage()), nil)
        XCTAssertTrue(CGImageDestinationFinalize(writer))
        return jpeg as Data
    }

    private func makeWord(bodyXML: String? = nil) throws -> URL {
        let rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let w = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
        func para(_ s: String, heading: Bool = false) -> String {
            "<w:p>\(heading ? "<w:pPr><w:pStyle w:val=\"Heading1\"/></w:pPr>" : "")<w:r><w:t>\(s)</w:t></w:r></w:p>"
        }
        let rows = [["Station","Salinity","Date"],["Lagoon","18.4","May 10"],["Tidal basin","19.3","May 11"]]
        let table = "<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w=\"2800\"/><w:gridCol w=\"2000\"/><w:gridCol w=\"2000\"/></w:tblGrid>" + rows.map { row in
            "<w:tr>" + row.map { "<w:tc>\(para($0))</w:tc>" }.joined() + "</w:tr>"
        }.joined() + "</w:tbl>"
        let picture = """
        <w:p><w:r><w:drawing><wp:inline xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"><wp:extent cx="3000000" cy="1687500"/><wp:docPr id="2" name="Figure" descr="Coastal measurements"/><a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"><pic:nvPicPr><pic:cNvPr id="1" name="Figure"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip r:embed="rId1"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="3000000" cy="1687500"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>
        """
        let chartPart = """
        <c:chartSpace xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart"><c:chart><c:plotArea><c:barChart><c:barDir val="col"/><c:grouping val="clustered"/><c:ser><c:idx val="0"/><c:order val="0"/><c:tx><c:v>Salinity</c:v></c:tx><c:cat><c:strLit><c:ptCount val="2"/><c:pt idx="0"><c:v>Lagoon</c:v></c:pt><c:pt idx="1"><c:v>Tidal basin</c:v></c:pt></c:strLit></c:cat><c:val><c:numLit><c:formatCode>General</c:formatCode><c:ptCount val="2"/><c:pt idx="0"><c:v>18.4</c:v></c:pt><c:pt idx="1"><c:v>19.3</c:v></c:pt></c:numLit></c:val></c:ser><c:axId val="1"/><c:axId val="2"/></c:barChart><c:catAx><c:axId val="1"/><c:scaling/><c:axPos val="b"/><c:crossAx val="2"/></c:catAx><c:valAx><c:axId val="2"/><c:scaling/><c:axPos val="l"/><c:crossAx val="1"/></c:valAx></c:plotArea></c:chart></c:chartSpace>
        """
        let chartObject = """
        <w:p><w:r><w:drawing><wp:inline xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"><wp:extent cx="3600000" cy="2200000"/><wp:docPr id="3" name="Salinity chart"/><a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/chart"><c:chart xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" r:id="rId2"/></a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>
        """
        let body = [para("Quarterly findings", heading: true), para("The monitoring team studied tidal pools along the coast."),
                    para("Measurements", heading: true), table, picture, chartObject,
                    para("Résultats", heading: true), para("La salinité varie avec la marée. 海岸の観測記録。")].joined()
        let parts = [
            "[Content_Types].xml": "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Override PartName=\"/word/charts/chart1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.drawingml.chart+xml\"/><Default Extension=\"jpeg\" ContentType=\"image/jpeg\"/><Override PartName=\"/word/document.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml\"/></Types>",
            "_rels/.rels": "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"\(rel)/officeDocument\" Target=\"word/document.xml\"/></Relationships>",
            "word/_rels/document.xml.rels": "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"\(rel)/image\" Target=\"media/figure.jpeg\"/><Relationship Id=\"rId2\" Type=\"\(rel)/chart\" Target=\"charts/chart1.xml\"/></Relationships>",
            "word/charts/chart1.xml": chartPart,
            "word/document.xml": "<w:document xmlns:w=\"\(w)\" xmlns:r=\"\(rel)\"><w:body>\(bodyXML ?? body)<w:sectPr/></w:body></w:document>"
        ]
        var bytes = parts.mapValues { Data($0.utf8) }
        bytes["word/media/figure.jpeg"] = try makeFigure()
        let staging = folder.appendingPathComponent("Synthesized parts")
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        for (key, value) in bytes {
            let url = staging.appendingPathComponent(key)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try value.write(to: url)
        }
        let url = folder.appendingPathComponent("Coastal measurements.docx")
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zip.arguments = ["-q", "-r", url.path, "."]
        zip.currentDirectoryURL = staging
        try zip.run(); zip.waitUntilExit()
        XCTAssertEqual(zip.terminationStatus, 0)
        return url
    }
}
