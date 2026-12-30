import Foundation
import ZIPFoundation

enum XLSXReaderError: LocalizedError {
    case invalidArchive
    case missingPart(String)
    case invalidXML(String)
    case emptyWorkbook

    var errorDescription: String? {
        switch self {
        case .invalidArchive: "这不是有效的 XLSX 文件，或文件已损坏。"
        case .missingPart(let part): "XLSX 缺少必要内容：\(part)"
        case .invalidXML(let part): "XLSX 内容无法解析：\(part)"
        case .emptyWorkbook: "XLSX 中没有可读取的工作表。"
        }
    }
}

/// Minimal, dependency-light XLSX reader for the first worksheet. It supports
/// shared strings, inline strings, formula cached values, boolean cells and the
/// two Excel date systems. Styling beyond date detection is intentionally ignored.
enum XLSXReader {
    static func readRows(from url: URL) throws -> [[String]] {
        let archive: Archive
        do {
            archive = try Archive(url: url, accessMode: .read)
        } catch {
            throw XLSXReaderError.invalidArchive
        }
        guard let workbookData = read("xl/workbook.xml", archive: archive) else {
            throw XLSXReaderError.missingPart("xl/workbook.xml")
        }
        let workbook = WorkbookInfoParser()
        try workbook.parse(workbookData, label: "xl/workbook.xml")
        guard let relationshipId = workbook.firstSheetRelationshipId else {
            throw XLSXReaderError.emptyWorkbook
        }
        let relationshipsData = read("xl/_rels/workbook.xml.rels", archive: archive)
        let relationships = relationshipsData.map { data -> RelationshipsParser in
            let parser = RelationshipsParser()
            try? parser.parse(data, label: "xl/_rels/workbook.xml.rels")
            return parser
        }
        let target = relationships?.targets[relationshipId]
        let sheetPath = resolvedSheetPath(target ?? "worksheets/sheet1.xml")
        guard let sheetData = read(sheetPath, archive: archive) else {
            throw XLSXReaderError.missingPart(sheetPath)
        }

        var sharedStrings: [String] = []
        if let data = read("xl/sharedStrings.xml", archive: archive) {
            let parser = SharedStringsParser()
            parser.parse(data, label: "xl/sharedStrings.xml")
            sharedStrings = parser.strings
        }
        var dateStyles: [Bool] = []
        if let data = read("xl/styles.xml", archive: archive) {
            let parser = StylesParser()
            parser.parse(data, label: "xl/styles.xml")
            dateStyles = parser.dateStyleFlags
        }
        let sheetParser = WorksheetParser(sharedStrings: sharedStrings,
                                          dateStyles: dateStyles,
                                          date1904: workbook.date1904)
        try sheetParser.parse(sheetData, label: sheetPath)
        return sheetParser.matrix()
    }

    private static func read(_ path: String, archive: Archive) -> Data? {
        guard let entry = archive[path], entry.type == .file else { return nil }
        // Avoid unbounded memory usage from malicious archives.
        guard entry.uncompressedSize <= 80 * 1024 * 1024 else { return nil }
        var data = Data()
        do {
            _ = try archive.extract(entry, consumer: { data.append($0) })
        } catch {
            return nil
        }
        return data
    }

    private static func resolvedSheetPath(_ target: String) -> String {
        var path = target.replacingOccurrences(of: "\\", with: "/")
        if path.hasPrefix("/") {
            path.removeFirst()
        } else if path.hasPrefix("xl/") {
            // Already rooted at the package directory.
        } else {
            path = "xl/" + path
        }
        var components: [String] = []
        for part in path.split(separator: "/") {
            if part == "." { continue }
            if part == ".." {
                if !components.isEmpty { components.removeLast() }
            } else {
                components.append(String(part))
            }
        }
        return components.joined(separator: "/")
    }
}

private final class WorkbookInfoParser: NSObject, XMLParserDelegate {
    var firstSheetRelationshipId: String?
    var date1904 = false
    private var parseError: Error?

    func parse(_ data: Data, label: String) throws {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldResolveExternalEntities = false
        guard parser.parse() else {
            throw parseError ?? XLSXReaderError.invalidXML(label)
        }
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        if elementName == "sheet", firstSheetRelationshipId == nil {
            firstSheetRelationshipId = attributeDict["r:id"] ?? attributeDict["id"]
        }
        if elementName == "workbookPr" {
            let value = (attributeDict["date1904"] ?? "").lowercased()
            date1904 = value == "1" || value == "true"
        }
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        self.parseError = parseError
    }
}

private final class RelationshipsParser: NSObject, XMLParserDelegate {
    var targets: [String: String] = [:]

    func parse(_ data: Data, label: String) throws {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldResolveExternalEntities = false
        guard parser.parse() else { throw XLSXReaderError.invalidXML(label) }
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        guard elementName == "Relationship",
              let id = attributeDict["Id"],
              let target = attributeDict["Target"],
              (attributeDict["Type"] ?? "").hasSuffix("/worksheet") else { return }
        targets[id] = target
    }
}

private final class SharedStringsParser: NSObject, XMLParserDelegate {
    var strings: [String] = []
    private var current = ""
    private var inString = false
    private var inText = false

    func parse(_ data: Data, label: String) {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldResolveExternalEntities = false
        _ = parser.parse()
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        if elementName == "si" {
            inString = true
            current = ""
        } else if elementName == "t" && inString {
            inText = true
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inString && inText { current.append(string) }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "t" {
            inText = false
        } else if elementName == "si" {
            strings.append(current)
            inString = false
        }
    }
}

private final class StylesParser: NSObject, XMLParserDelegate {
    private var customFormats: [Int: String] = [:]
    private var formatIds: [Int] = []
    private var inCellXfs = false
    private var inCustomFormats = false

    var dateStyleFlags: [Bool] {
        formatIds.map { id in
            if (14...22).contains(id) || (27...36).contains(id) ||
                (45...47).contains(id) || (50...58).contains(id) { return true }
            guard let code = customFormats[id] else { return false }
            return Self.formatLooksLikeDate(code)
        }
    }

    func parse(_ data: Data, label: String) {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldResolveExternalEntities = false
        _ = parser.parse()
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        switch elementName {
        case "numFmts": inCustomFormats = true
        case "numFmt":
            if inCustomFormats, let id = Int(attributeDict["numFmtId"] ?? ""),
               let code = attributeDict["formatCode"] {
                customFormats[id] = code
            }
        case "cellXfs": inCellXfs = true
        case "xf":
            if inCellXfs, let id = Int(attributeDict["numFmtId"] ?? "") {
                formatIds.append(id)
            }
        default: break
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "numFmts" { inCustomFormats = false }
        if elementName == "cellXfs" { inCellXfs = false }
    }

    private static func formatLooksLikeDate(_ raw: String) -> Bool {
        var code = raw
        code = code.replacingOccurrences(of: "\"[^\"]*\"", with: "", options: .regularExpression)
        code = code.replacingOccurrences(of: "\\[[^\\]]*\\]", with: "", options: .regularExpression)
        code = code.replacingOccurrences(of: "\\\\.", with: "", options: .regularExpression)
        // Strip unquoted 3-letter ISO currency codes (e.g. CNY, USD, JPY, HKD)
        // and General/Standard keywords before inspecting date tokens, so a
        // currency format like `CNY #,##0.00` is never misread as a date serial.
        code = code.replacingOccurrences(of: "\\b[A-Z]{3}\\b", with: "", options: .regularExpression)
        code = code.replacingOccurrences(of: "(?i)\\b(general|standard)\\b", with: "", options: .regularExpression)
        // A numeric format with `#` or `0` placeholders and no date/time separator
        // is a number/currency format, not a date.
        if (code.contains("#") || code.contains("0"))
            && !code.contains("-") && !code.contains("/") && !code.contains(":")
            && !code.contains("年") && !code.contains("月") && !code.contains("日") {
            return false
        }
        let lower = code.lowercased()
        return lower.contains("y") || lower.contains("d") || lower.contains("h") || lower.contains("s")
    }
}

private final class WorksheetParser: NSObject, XMLParserDelegate {
    private struct Cell {
        var column: Int
        var type: String?
        var style: Int
        var value: String
        var inlineValue: String
    }

    private let sharedStrings: [String]
    private let dateStyles: [Bool]
    private let date1904: Bool
    private var rows: [Int: [Int: String]] = [:]
    private var currentCell: Cell?
    private var inValue = false
    private var inInlineText = false
    private var currentRow = 0

    init(sharedStrings: [String], dateStyles: [Bool], date1904: Bool) {
        self.sharedStrings = sharedStrings
        self.dateStyles = dateStyles
        self.date1904 = date1904
    }

    func parse(_ data: Data, label: String) throws {
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldResolveExternalEntities = false
        guard parser.parse() else { throw XLSXReaderError.invalidXML(label) }
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        if elementName == "row" {
            currentRow = Int(attributeDict["r"] ?? "") ?? currentRow + 1
        } else if elementName == "c" {
            let reference = attributeDict["r"] ?? ""
            let col = Self.columnIndex(reference)
            if let rowNumber = Self.rowNumber(reference) { currentRow = rowNumber }
            currentCell = Cell(column: col, type: attributeDict["t"],
                               style: Int(attributeDict["s"] ?? "") ?? 0,
                               value: "", inlineValue: "")
        } else if elementName == "v" && currentCell != nil {
            inValue = true
        } else if elementName == "t" && currentCell != nil {
            inInlineText = true
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if currentCell == nil { return }
        if inValue { currentCell?.value.append(string) }
        if inInlineText { currentCell?.inlineValue.append(string) }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        if elementName == "v" {
            inValue = false
        } else if elementName == "t" {
            inInlineText = false
        } else if elementName == "c", let cell = currentCell {
            let result = resolve(cell)
            if !result.isEmpty {
                rows[currentRow, default: [:]][cell.column] = result
            }
            currentCell = nil
        }
    }

    private func resolve(_ cell: Cell) -> String {
        switch cell.type {
        case "s":
            guard let index = Int(cell.value), sharedStrings.indices.contains(index) else { return "" }
            return sharedStrings[index]
        case "inlineStr":
            return cell.inlineValue
        case "str":
            return cell.value
        case "b":
            return cell.value == "1" ? "TRUE" : "FALSE"
        case "e":
            return cell.value
        case "d":
            // ISO date cell: preserve the date portion only.
            return DateOnly(string: cell.value)?.string ?? cell.value
        default:
            let raw = cell.value.trimmed
            guard !raw.isEmpty else { return "" }
            if cell.style < dateStyles.count, dateStyles[cell.style], let serial = Double(raw) {
                return Self.excelDate(serial: serial, date1904: date1904)?.string ?? raw
            }
            return Self.normalizedNumber(raw)
        }
    }

    func matrix() -> [[String]] {
        guard let maxRow = rows.keys.max(), maxRow > 0 else { return [] }
        let maxColumn = rows.values.flatMap(\.keys).max() ?? -1
        guard maxColumn >= 0 else { return [] }
        var result: [[String]] = []
        for row in 1...maxRow {
            let values = rows[row] ?? [:]
            result.append((0...maxColumn).map { values[$0] ?? "" })
        }
        return result
    }

    private static func columnIndex(_ reference: String) -> Int {
        var value = 0
        for scalar in reference.unicodeScalars {
            guard scalar.value >= 65, scalar.value <= 90 else { break }
            value = value * 26 + Int(scalar.value - 64)
        }
        return max(0, value - 1)
    }

    private static func rowNumber(_ reference: String) -> Int? {
        let digits = reference.drop(while: { $0.isLetter })
        return Int(digits)
    }

    private static func normalizedNumber(_ raw: String) -> String {
        if raw.contains("e") || raw.contains("E") {
            let formatter = NumberFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.numberStyle = .decimal
            formatter.usesGroupingSeparator = false
            formatter.maximumFractionDigits = 10
            if let number = Double(raw), let formatted = formatter.string(from: NSNumber(value: number)) {
                return formatted
            }
        }
        // Excel XML often stores IEEE-754 binary float artifacts such as
        // `6461.5600000000004` or `19.989999999999998`. Clean only when there
        // are >= 10 fractional digits and rounding to 6 fractional digits stays
        // within floating-point epsilon (< 1e-10), so genuine high-precision
        // values are never silently rounded.
        if let dot = raw.firstIndex(of: "."),
           raw.distance(from: raw.index(after: dot), to: raw.endIndex) >= 10,
           let value = Double(raw), value.isFinite {
            let scale = 1_000_000.0
            let rounded = (value * scale).rounded() / scale
            if abs(value - rounded) < 1e-10 {
                let formatter = NumberFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.numberStyle = .decimal
                formatter.usesGroupingSeparator = false
                formatter.maximumFractionDigits = 6
                if let formatted = formatter.string(from: NSNumber(value: rounded)) {
                    return formatted
                }
            }
        }
        return raw
    }

    /// Excel serial date to a calendar day. Modern serials are exact with the
    /// 1899-12-30 epoch; serials before 60 are shifted to account for Lotus 1-2-3's
    /// historical 1900 leap-year bug. The 1904 system starts at 1904-01-01.
    static func excelDate(serial: Double, date1904: Bool) -> DateOnly? {
        guard serial.isFinite, serial >= 0, serial < 2_958_466 else { return nil }
        let wholeDays = floor(serial)
        let base: Date
        let adjustedDays: Double
        if date1904 {
            base = Calendar.gregorianUTC.date(from: DateComponents(year: 1904, month: 1, day: 1))!
            adjustedDays = wholeDays
        } else {
            base = Calendar.gregorianUTC.date(from: DateComponents(year: 1899, month: 12, day: 30))!
            adjustedDays = wholeDays < 60 ? wholeDays + 1 : wholeDays
        }
        let date = base.addingTimeInterval(adjustedDays * 86_400)
        return DateOnly(date: date, calendar: .gregorianUTC)
    }
}
