import Foundation

/// Rebuild simple category charts from their saved Office data caches.
/// No external workbooks or network relationships are followed.
struct ContentChart {
    struct Series {
        let name: String
        let values: [Double]
    }
    let kind: String
    let categories: [String]
    let series: [Series]

    init?(part: Data) throws {
        let xml = try officeXML(part)
        let plots = try xml.nodes(forXPath: "//*[local-name()='plotArea']/*[local-name()='barChart' or local-name()='lineChart']")
        guard plots.count == 1, let plot = plots.first, let name = plot.localName else { return nil }
        let nodes = try plot.nodes(forXPath: "./*[local-name()='ser']")
        guard !nodes.isEmpty, nodes.count <= 8 else { return nil }
        var labels = [String](), sets = [Series]()
        for node in nodes {
            let category = try Self.points(in: node, axis: "cat")
            let values = try Self.points(in: node, axis: "val")
            guard !category.isEmpty, category.count == values.count, category.count <= 32 else { return nil }
            if labels.isEmpty { labels = category }
            guard labels == category else { return nil }
            let numbers = values.compactMap(Double.init)
            guard numbers.count == values.count, numbers.allSatisfy(\.isFinite) else { return nil }
            let label = try node.nodes(forXPath: "./*[local-name()='tx']//*[local-name()='v']").first?.stringValue
            sets.append(Series(name: label ?? "Series \(sets.count + 1)", values: numbers))
        }
        self.kind = name
        categories = labels
        series = sets
    }

    private static func points(in node: XMLNode, axis: String) throws -> [String] {
        let path = "./*[local-name()='\(axis)']//*[local-name()='pt']"
        let points = try node.nodes(forXPath: path).compactMap { n -> (Int, String)? in
            guard let item = n as? XMLElement, let index = item.value("idx").flatMap(Int.init),
                  let value = try n.nodes(forXPath: "./*[local-name()='v']").first?.stringValue else { return nil }
            return (index, value)
        }.sorted { $0.0 < $1.0 }
        guard points.enumerated().allSatisfy({ $0.offset == $0.element.0 }) else { return [] }
        return points.map(\.1)
    }

    var rows: [[String]] {
        [["Category"] + series.map(\.name)] + categories.enumerated().map { index, label in
            [label] + series.map { String($0.values[index]) }
        }
    }

    func workbook() throws -> Data {
        let sheet = rows.enumerated().map { row, cells in
            let content = cells.enumerated().map { column, value -> String in
                let ref = columnLetter(column) + String(row + 1)
                if column == 0 || row == 0 { return "<c r=\"\(ref)\" t=\"inlineStr\"><is><t>\(xmlText(value))</t></is></c>" }
                return "<c r=\"\(ref)\"><v>\(value)</v></c>"
            }.joined()
            return "<row r=\"\(row+1)\">\(content)</row>"
        }.joined()
        let r = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let s = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
        let pkg = "http://schemas.openxmlformats.org/package/2006/relationships"
        let parts = [
            "[Content_Types].xml": "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/><Override PartName=\"/xl/worksheets/sheet1.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/></Types>",
            "_rels/.rels": "<Relationships xmlns=\"\(pkg)\"><Relationship Id=\"rId1\" Type=\"\(r)/officeDocument\" Target=\"xl/workbook.xml\"/></Relationships>",
            "xl/workbook.xml": "<workbook xmlns=\"\(s)\" xmlns:r=\"\(r)\"><sheets><sheet name=\"Data\" sheetId=\"1\" r:id=\"rId1\"/></sheets></workbook>",
            "xl/_rels/workbook.xml.rels": "<Relationships xmlns=\"\(pkg)\"><Relationship Id=\"rId1\" Type=\"\(r)/worksheet\" Target=\"worksheets/sheet1.xml\"/></Relationships>",
            "xl/worksheets/sheet1.xml": "<worksheet xmlns=\"\(s)\"><sheetData>\(sheet)</sheetData></worksheet>"
        ]
        return try OfficePackage.encode(parts.mapValues { Data($0.utf8) })
    }

    private func columnLetter(_ index: Int) -> String { String(UnicodeScalar(65 + index)!) }

    func chartXML() -> String {
        func cache(_ values: [String]) -> String {
            "<c:ptCount val=\"\(values.count)\"/>" + values.enumerated().map {
                "<c:pt idx=\"\($0.offset)\"><c:v>\(xmlText($0.element))</c:v></c:pt>"
            }.joined()
        }
        let last = categories.count + 1
        let data = series.enumerated().map { i, set in
            let col = columnLetter(i + 1)
            let name = "<c:tx><c:strRef><c:f>Data!$\(col)$1</c:f><c:strCache>\(cache([set.name]))</c:strCache></c:strRef></c:tx>"
            let categories = "<c:cat><c:strRef><c:f>Data!$A$2:$A$\(last)</c:f><c:strCache>\(cache(self.categories))</c:strCache></c:strRef></c:cat>"
            let values = "<c:val><c:numRef><c:f>Data!$\(col)$2:$\(col)$\(last)</c:f><c:numCache><c:formatCode>General</c:formatCode>\(cache(set.values.map { String($0) }))</c:numCache></c:numRef></c:val>"
            return "<c:ser><c:idx val=\"\(i)\"/><c:order val=\"\(i)\"/>\(name)\(categories)\(values)</c:ser>"
        }.joined()
        let grouping = kind == "lineChart" ? "<c:grouping val=\"standard\"/>" : "<c:barDir val=\"col\"/><c:grouping val=\"clustered\"/>"
        let catAxis = "<c:catAx><c:axId val=\"1\"/><c:scaling><c:orientation val=\"minMax\"/></c:scaling><c:axPos val=\"b\"/><c:tickLblPos val=\"nextTo\"/><c:crossAx val=\"2\"/><c:crosses val=\"autoZero\"/><c:auto val=\"1\"/><c:lblAlgn val=\"ctr\"/></c:catAx>"
        let valAxis = "<c:valAx><c:axId val=\"2\"/><c:scaling><c:orientation val=\"minMax\"/></c:scaling><c:axPos val=\"l\"/><c:majorGridlines/><c:numFmt formatCode=\"General\" sourceLinked=\"1\"/><c:tickLblPos val=\"nextTo\"/><c:crossAx val=\"1\"/><c:crosses val=\"autoZero\"/></c:valAx>"
        return """
        <c:chartSpace xmlns:c="http://schemas.openxmlformats.org/drawingml/2006/chart" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><c:chart><c:autoTitleDeleted val="1"/><c:plotArea><c:layout/><c:\(kind)>\(grouping)\(data)<c:axId val="1"/><c:axId val="2"/></c:\(kind)>\(catAxis)\(valAxis)</c:plotArea><c:legend><c:legendPos val="b"/><c:layout/></c:legend><c:plotVisOnly val="1"/></c:chart><c:spPr><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill></c:spPr><c:externalData r:id="rId1"><c:autoUpdate val="0"/></c:externalData></c:chartSpace>
        """
    }
}
