import CoreText
import Foundation

private enum SlideContent {
    case text([String])
    case table([[String]])
    case picture(ContentPicture)
    case chart(ContentChart)
}
private struct Slide {
    var title: String
    var content: SlideContent
}

/// Write a 16:9 presentation with native text shapes, DrawingML tables and pictures.
/// All coordinates are expressed in points here and converted to EMUs at the boundary.
struct EditablePresentation {
    private let slides: [Slide]
    private let style: SlideStyle
    private var ink: String { style == .studio ? "F0F4F3" : "182D32" }
    private var paper: String { style == .studio ? "153A40" : "F9F7EF" }
    private var accent: String { style == .studio ? "83D2C2" : "087C70" }
    private let a = "http://schemas.openxmlformats.org/drawingml/2006/main"
    private let p = "http://schemas.openxmlformats.org/presentationml/2006/main"
    private let r = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
    private let group = "<p:nvGrpSpPr><p:cNvPr id=\"1\" name=\"\"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"0\" cy=\"0\"/><a:chOff x=\"0\" y=\"0\"/><a:chExt cx=\"0\" cy=\"0\"/></a:xfrm></p:grpSpPr>"
    private var ns: String { "xmlns:a=\"\(a)\" xmlns:p=\"\(p)\" xmlns:r=\"\(r)\"" }
    private let colorMap = "bg1=\"lt1\" tx1=\"dk1\" bg2=\"lt2\" tx2=\"dk2\" accent1=\"accent1\" accent2=\"accent2\" accent3=\"accent3\" accent4=\"accent4\" accent5=\"accent5\" accent6=\"accent6\" hlink=\"hlink\" folHlink=\"folHlink\""

    init(_ document: ContentDocument, options: ContentOptions) throws {
        style = options.style
        var planned = [Slide]()
        let maxLines = options.density == .concise ? 6 : 10
        for section in document.sections {
            try Task.checkCancellation()
            let titleLines = Self.lines(section.title, width: 816, size: 31)
            let title = titleLines.count <= 2 ? titleLines.joined(separator: "\n") : titleLines[0] + "…"
            var pending = titleLines.count > 2 ? Self.lines(section.title, width: 812, size: 20) : []
            func flush() {
                var i = 0
                while i < pending.count {
                    let end = min(i + maxLines, pending.count)
                    planned.append(Slide(title: title, content: .text(Array(pending[i..<end]))))
                    i = end
                }
                pending.removeAll()
            }
            if section.blocks.isEmpty && pending.isEmpty { planned.append(Slide(title: title, content: .text([]))) }
            for block in section.blocks {
                try Task.checkCancellation()
                switch block {
                case let .text(text):
                    pending += Self.lines(text, width: 810, size: 20)
                case let .table(rows):
                    flush()
                    let maxColumns = rows.map(\.count).max() ?? 0
                    for groupStart in stride(from: 0, to: maxColumns, by: 5) {
                        let count = min(5, maxColumns - groupStart)
                        let width = 820 / Double(count) - 17
                        var page = [[String]](), used = 0
                        for row in rows {
                            let cells = (groupStart..<groupStart+count).map { index in
                                Self.lines(index < row.count ? row[index] : "", width: width, size: 15)
                            }
                            let longest = max(1, cells.map(\.count).max() ?? 1)
                            for offset in stride(from: 0, to: longest, by: 7) {
                                let segment = cells.map { $0.dropFirst(offset).prefix(7).joined(separator: "\n") }
                                let cost = min(7, longest - offset) * 21 + 16
                                if used + cost > 314, !page.isEmpty {
                                    planned.append(Slide(title: title, content: .table(page)))
                                    page = []; used = 0
                                }
                                page.append(segment); used += cost
                            }
                        }
                        if !page.isEmpty { planned.append(Slide(title: title, content: .table(page))) }
                    }
                case let .chart(chart):
                    flush(); planned.append(Slide(title: title, content: .chart(chart)))
                case let .picture(image):
                    flush(); planned.append(Slide(title: title, content: .picture(image)))
                }
                guard planned.count <= 512 else { throw ContentError.limit }
            }
            flush()
            guard planned.count <= 512 else { throw ContentError.limit }
        }
        guard !planned.isEmpty else { throw ContentError.noText }
        slides = planned
    }

    private static func lines(_ value: String, width: Double, size: CGFloat) -> [String] {
        let font = CTFontCreateWithName("Arial" as CFString, size, nil)
        var result = [String]()
        for paragraph in value.components(separatedBy: .newlines) {
            let text = paragraph as NSString
            let attr = NSAttributedString(string: paragraph, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
            let setter = CTTypesetterCreateWithAttributedString(attr)
            var offset = 0
            while offset < text.length {
                let length = max(1, CTTypesetterSuggestLineBreak(setter, offset, width))
                result.append(text.substring(with: NSRange(location: offset, length: length)).trimmingCharacters(in: .whitespaces))
                offset += length
            }
        }
        return result
    }

    private func emu(_ points: Double) -> Int { Int((points * 12700).rounded()) }
    private func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> String {
        "<a:xfrm><a:off x=\"\(emu(x))\" y=\"\(emu(y))\"/><a:ext cx=\"\(emu(w))\" cy=\"\(emu(h))\"/></a:xfrm>"
    }
    private func paragraphs(_ lines: [String], size: Int, color: String, bold: Bool = false) -> String {
        (lines.isEmpty ? [""] : lines).map { text in
            """
            <a:p><a:pPr><a:lnSpc><a:spcPct val="110000"/></a:lnSpc></a:pPr><a:r><a:rPr sz="\(size * 100)" b="\(bold ? 1 : 0)"><a:solidFill><a:srgbClr val="\(color)"/></a:solidFill><a:latin typeface="Arial"/><a:ea typeface="PingFang SC"/></a:rPr><a:t>\(xmlText(text))</a:t></a:r></a:p>
            """
        }.joined()
    }
    private func shape(_ id: Int, _ name: String, frame: String, _ paragraphs: String) -> String {
        """
        <p:sp><p:nvSpPr><p:cNvPr id="\(id)" name="\(name)"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr><p:spPr>\(frame)<a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></p:spPr><p:txBody><a:bodyPr wrap="none" lIns="0" rIns="0" tIns="0" bIns="0"/><a:lstStyle/>\(paragraphs)</p:txBody></p:sp>
        """
    }

    private func table(_ rows: [[String]]) -> String {
        let columns = rows[0].count
        let grid = String(repeating: "<a:gridCol w=\"\(emu(820 / Double(columns)))\"/>", count: columns)
        let body = rows.enumerated().map { index, cells in
            let height = (cells.map { $0.components(separatedBy: "\n").count }.max() ?? 1) * 21 + 16
            let tds = cells.map { cell in
                let fill = index == 0 ? "22685F" : (index.isMultiple(of: 2) ? "DCEEE7" : "F3F7F3")
                let content = paragraphs(cell.components(separatedBy: "\n"), size: 15,
                                         color: index == 0 ? "FFFFFF" : "12322D", bold: index == 0)
                return "<a:tc><a:txBody><a:bodyPr/><a:lstStyle/>\(content)</a:txBody><a:tcPr marL=\"63500\" marR=\"63500\" marT=\"38100\" marB=\"38100\"><a:solidFill><a:srgbClr val=\"\(fill)\"/></a:solidFill></a:tcPr></a:tc>"
            }.joined()
            return "<a:tr h=\"\(emu(Double(height)))\">\(tds)</a:tr>"
        }.joined()
        let totalHeight = rows.reduce(0) { total, cells in total + (cells.map { $0.components(separatedBy: "\n").count }.max() ?? 1) * 21 + 16 }
        return """
        <p:graphicFrame><p:nvGraphicFramePr><p:cNvPr id="3" name="Editable table"/><p:cNvGraphicFramePr/><p:nvPr/></p:nvGraphicFramePr><p:xfrm><a:off x="\(emu(70))" y="\(emu(138))"/><a:ext cx="\(emu(820))" cy="\(emu(Double(totalHeight)))"/></p:xfrm><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/table"><a:tbl><a:tblPr/><a:tblGrid>\(grid)</a:tblGrid>\(body)</a:tbl></a:graphicData></a:graphic></p:graphicFrame>
        """
    }

    private func slideXML(_ slide: Slide, number: Int) -> String {
        let heading = shape(2, "Section title", frame: rect(68, 40, 824, 87), paragraphs(slide.title.components(separatedBy: "\n"), size: 31, color: ink, bold: true))
        let content: String
        switch slide.content {
        case let .text(lines): content = shape(3, "Editable text", frame: rect(70, 144, 820, 312), paragraphs(lines, size: 20, color: ink))
        case let .table(rows): content = table(rows)
        case .chart:
            content = """
            <p:graphicFrame><p:nvGraphicFramePr><p:cNvPr id="3" name="Editable chart"/><p:cNvGraphicFramePr/><p:nvPr/></p:nvGraphicFramePr><p:xfrm><a:off x="889000" y="1676400"/><a:ext cx="10414000" cy="4191000"/></p:xfrm><a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/chart"><c:chart xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" r:id="rId2"/></a:graphicData></a:graphic></p:graphicFrame>
            """
        case let .picture(image):
            let factor = min(820 / Double(image.width), 304 / Double(image.height))
            let w = Double(image.width) * factor, h = Double(image.height) * factor
            content = """
            <p:pic><p:nvPicPr><p:cNvPr id="3" name="Figure" descr="\(xmlText(image.label))"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr><p:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></p:blipFill><p:spPr>\(rect((960-w)/2, 140+(304-h)/2, w, h))<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic>
            """
        }
        let footer = shape(4, "Slide number", frame: rect(70, 484, 820, 22), paragraphs(["\(number)  /  \(slides.count)"], size: 13, color: accent))
        return """
        <p:sld \(ns)><p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="\(paper)"/></a:solidFill><a:effectLst/></p:bgPr></p:bg><p:spTree>\(group)\(heading)\(content)\(footer)</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>
        """
    }

    private func rels(_ relations: [(String, String)]) -> String {
        let body = relations.enumerated().map { index, entry in
            "<Relationship Id=\"rId\(index+1)\" Type=\"\(r)/\(entry.0)\" Target=\"\(entry.1)\"/>"
        }.joined()
        return "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">\(body)</Relationships>"
    }

    func data() throws -> Data {
        let common = "<p:spTree>\(group)</p:spTree>"
        var xml: [String: String] = [
            "_rels/.rels": rels([("officeDocument", "ppt/presentation.xml")]),
            "ppt/slideMasters/slideMaster1.xml": "<p:sldMaster \(ns)><p:cSld>\(common)</p:cSld><p:clrMap \(colorMap)/><p:sldLayoutIdLst><p:sldLayoutId id=\"2147483649\" r:id=\"rId1\"/></p:sldLayoutIdLst><p:txStyles><p:titleStyle/><p:bodyStyle/><p:otherStyle/></p:txStyles></p:sldMaster>",
            "ppt/slideMasters/_rels/slideMaster1.xml.rels": rels([("slideLayout", "../slideLayouts/slideLayout1.xml"), ("theme", "../theme/theme1.xml")]),
            "ppt/slideLayouts/slideLayout1.xml": "<p:sldLayout \(ns) type=\"blank\" preserve=\"1\"><p:cSld name=\"Blank\">\(common)</p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>",
            "ppt/slideLayouts/_rels/slideLayout1.xml.rels": rels([("slideMaster", "../slideMasters/slideMaster1.xml")]),
            "ppt/theme/theme1.xml": theme()
        ]
        let numbers = Array(1...slides.count)
        let slideIDs = numbers.map { "<p:sldId id=\"\(255+$0)\" r:id=\"rId\($0+1)\"/>" }.joined()
        xml["ppt/presentation.xml"] = "<p:presentation \(ns)><p:sldMasterIdLst><p:sldMasterId id=\"2147483648\" r:id=\"rId1\"/></p:sldMasterIdLst><p:sldIdLst>\(slideIDs)</p:sldIdLst><p:sldSz cx=\"12192000\" cy=\"6858000\"/><p:notesSz cx=\"6858000\" cy=\"9144000\"/></p:presentation>"
        xml["ppt/_rels/presentation.xml.rels"] = rels([("slideMaster", "slideMasters/slideMaster1.xml")] + numbers.map { ("slide", "slides/slide\($0).xml") })
        var parts = [String: Data]()
        var chartTypes = ""
        var overrides = [("ppt/presentation.xml", "presentation.main"), ("ppt/slideMasters/slideMaster1.xml", "slideMaster"), ("ppt/slideLayouts/slideLayout1.xml", "slideLayout")]
        for (index, slide) in slides.enumerated() {
            try Task.checkCancellation()
            let number = index + 1
            let path = "ppt/slides/slide\(number).xml"
            overrides.append((path, "slide"))
            xml[path] = slideXML(slide, number: number)
            var relations = [("slideLayout", "../slideLayouts/slideLayout1.xml")]
            if case let .picture(image) = slide.content {
                parts["ppt/media/figure\(number).jpeg"] = image.jpeg
                relations.append(("image", "../media/figure\(number).jpeg"))
            }
            if case let .chart(chart) = slide.content {
                let path = "ppt/charts/chart\(number).xml"
                xml[path] = chart.chartXML()
                parts["ppt/embeddings/data\(number).xlsx"] = try chart.workbook()
                xml["ppt/charts/_rels/chart\(number).xml.rels"] = rels([("package", "../embeddings/data\(number).xlsx")])
                relations.append(("chart", "../charts/chart\(number).xml"))
                chartTypes += "<Override PartName=\"/\(path)\" ContentType=\"application/vnd.openxmlformats-officedocument.drawingml.chart+xml\"/>"
            }
            xml["ppt/slides/_rels/slide\(number).xml.rels"] = rels(relations)
        }
        let types = overrides.map { "<Override PartName=\"/\($0.0)\" ContentType=\"application/vnd.openxmlformats-officedocument.presentationml.\($0.1)+xml\"/>" }.joined()
        xml["[Content_Types].xml"] = "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"xml\" ContentType=\"application/xml\"/><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xlsx\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet\"/><Default Extension=\"jpeg\" ContentType=\"image/jpeg\"/><Override PartName=\"/ppt/theme/theme1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.theme+xml\"/>\(chartTypes)\(types)</Types>"
        for (path, part) in xml { parts[path] = Data(part.utf8) }
        return try OfficePackage.encode(parts)
    }

    private func theme() -> String {
        let colors = [("dk1","142B30"),("lt1","FFFFFF"),("dk2","153A40"),("lt2","F9F7EF"),("accent1","087C70"),("accent2","478E9D"),("accent3","DBA76F"),("accent4","746298"),("accent5","9CA76A"),("accent6","CC8469"),("hlink","1171AB"),("folHlink","745493")]
        let palette = colors.map { "<a:\($0.0)><a:srgbClr val=\"\($0.1)\"/></a:\($0.0)>" }.joined()
        let font = "<a:latin typeface=\"Arial\"/><a:ea typeface=\"\"/><a:cs typeface=\"\"/>"
        let fill = "<a:solidFill><a:schemeClr val=\"phClr\"/></a:solidFill>"
        let line = "<a:ln w=\"12700\">\(fill)<a:prstDash val=\"solid\"/></a:ln>"
        return "<a:theme xmlns:a=\"\(a)\" name=\"Morph\"><a:themeElements><a:clrScheme name=\"Morph\">\(palette)</a:clrScheme><a:fontScheme name=\"Morph\"><a:majorFont>\(font)</a:majorFont><a:minorFont>\(font)</a:minorFont></a:fontScheme><a:fmtScheme name=\"Morph\"><a:fillStyleLst>\(String(repeating: fill, count: 3))</a:fillStyleLst><a:lnStyleLst>\(String(repeating: line, count: 3))</a:lnStyleLst><a:effectStyleLst>\(String(repeating: "<a:effectStyle><a:effectLst/></a:effectStyle>", count: 3))</a:effectStyleLst><a:bgFillStyleLst>\(String(repeating: fill, count: 3))</a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>"
    }

    func verify(_ data: Data) throws {
        let package = try OfficePackage(data)
        let presentation = try officeXML(package.part("ppt/presentation.xml"))
        guard try presentation.nodes(forXPath: "//*[local-name()='sldId']").count == slides.count else { throw ContentError.verification }
        for i in 1...slides.count {
            try Task.checkCancellation()
            let page = try officeXML(package.part("ppt/slides/slide\(i).xml"))
            guard page.rootElement()?.localName == "sld",
                  try !page.nodes(forXPath: "//*[local-name()='sp']//*[local-name()='t']").isEmpty else { throw ContentError.verification }
            if case .table = slides[i-1].content {
                guard try !page.nodes(forXPath: "//*[local-name()='graphicData' and @uri='http://schemas.openxmlformats.org/drawingml/2006/table']/*[local-name()='tbl']").isEmpty else { throw ContentError.verification }
            }
            if case .chart = slides[i-1].content {
                let chart = try officeXML(package.part("ppt/charts/chart\(i).xml"))
                let workbook = try OfficePackage(package.part("ppt/embeddings/data\(i).xlsx"))
                guard try !chart.nodes(forXPath: "//*[local-name()='ser']").isEmpty,
                      try !workbook.part("xl/worksheets/sheet1.xml").isEmpty else { throw ContentError.verification }
            }
            if case .picture = slides[i-1].content {
                guard try !package.part("ppt/media/figure\(i).jpeg").isEmpty else { throw ContentError.verification }
            }
        }
    }
}
