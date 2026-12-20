import Foundation
import CoreFoundation

enum ImportFileFormat: String, Equatable {
    case csv
    case xlsx

    var title: String { rawValue.uppercased() }
}

struct TabularFile: Equatable {
    let fileName: String
    let format: ImportFileFormat
    let headers: [String]
    let rows: [[String]]

    var dataRowCount: Int { rows.count }

    /// Builds a rectangular, uniquely named table from raw parser output.
    static func make(fileName: String, format: ImportFileFormat, rawRows: [[String]]) throws -> TabularFile {
        var rows = rawRows
        while let first = rows.first, first.allSatisfy({ $0.trimmed.isEmpty }) {
            rows.removeFirst()
        }
        guard let headerRow = rows.first else {
            throw LedgerError.validation("文件中没有可读取的表头。")
        }
        rows.removeFirst()
        let nonEmptyColumns = headerRow.indices.filter { index in
            index < headerRow.count && !headerRow[index].trimmed.isEmpty
        }
        // Also retain columns that have no header but contain data in some row.
        let maxColumns = max(headerRow.count, rows.map(\.count).max() ?? 0)
        let columns = Array(Set(nonEmptyColumns + Array(0..<maxColumns))).sorted()
        var headers: [String] = []
        var used: [String: Int] = [:]
        for index in columns {
            let raw = index < headerRow.count ? headerRow[index].trimmed : ""
            let base = raw.isEmpty ? "列 \(index + 1)" : raw
            let occurrence = (used[base] ?? 0) + 1
            used[base] = occurrence
            headers.append(occurrence == 1 ? base : "\(base) (\(occurrence))")
        }
        let normalizedRows = rows.compactMap { row -> [String]? in
            let normalized = columns.map { index in index < row.count ? row[index] : "" }
            return normalized.allSatisfy { $0.trimmed.isEmpty } ? nil : normalized
        }
        guard !normalizedRows.isEmpty else {
            throw LedgerError.validation("文件只有表头，没有可导入的账单。")
        }
        return TabularFile(fileName: fileName, format: format, headers: headers, rows: normalizedRows)
    }

    static func load(url: URL) throws -> TabularFile {
        let name = url.lastPathComponent
        let ext = url.pathExtension.lowercased()
        if ext == "csv" || ext == "tsv" {
            let data = try Data(contentsOf: url)
            let text = try CSVCodec.decodeText(data)
            let raw = CSVCodec.parse(text: text, delimiter: ext == "tsv" ? "\t" : ",")
            return try make(fileName: name, format: .csv, rawRows: raw)
        } else if ext == "xlsx" {
            let raw = try XLSXReader.readRows(from: url)
            return try make(fileName: name, format: .xlsx, rawRows: raw)
        } else {
            throw LedgerError.file("仅支持 CSV、XLSX 账单文件；JSON 请使用「从 JSON 恢复」。")
        }
    }
}

enum CSVCodec {
    static func decodeText(_ data: Data) throws -> String {
        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            if let text = String(data: data.dropFirst(3), encoding: .utf8) { return text }
        }
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            if let text = String(data: data, encoding: .utf16) { return text }
        }
        if let text = String(data: data, encoding: .utf8) { return text }
        let gbRaw = CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        )
        if let text = String(data: data, encoding: String.Encoding(rawValue: gbRaw)) { return text }
        throw LedgerError.file("无法识别 CSV 文本编码。请导出为 UTF-8 或 GB18030 后重试。")
    }

    /// RFC 4180-style parser. Quotes protect commas, CR/LF and doubled quotes.
    static func parse(text: String, delimiter: Character = ",") -> [[String]] {
        // Swift treats CRLF as one grapheme cluster; normalize line endings so
        // each line break can be recognized outside quoted fields. Line breaks
        // inside quotes are preserved as \n.
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var index = normalized.startIndex
        let end = normalized.endIndex

        while index < end {
            let character = normalized[index]
            if inQuotes {
                if character == "\"" {
                    let next = normalized.index(after: index)
                    if next < end, normalized[next] == "\"" {
                        field.append("\"")
                        index = normalized.index(after: next)
                        continue
                    }
                    inQuotes = false
                } else {
                    field.append(character)
                }
                index = normalized.index(after: index)
                continue
            }
            if character == "\"" && field.isEmpty {
                inQuotes = true
            } else if character == delimiter {
                row.append(field)
                field = ""
            } else if character == "\n" {
                row.append(field)
                field = ""
                rows.append(row)
                row = []
            } else {
                field.append(character)
            }
            index = normalized.index(after: index)
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        // A final line ending produces no extra empty row above. Drop wholly empty
        // trailing rows left by some spreadsheet exporters.
        while let last = rows.last, last.allSatisfy({ $0.trimmed.isEmpty }) {
            rows.removeLast()
        }
        return rows
    }

    static func escape(_ raw: String) -> String {
        guard raw.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else {
            return raw
        }
        return "\"\(raw.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    /// Spreadsheet programs may evaluate a text cell as a formula when it
    /// starts with = + - @ (optionally after spaces) or with a tab / CR / LF.
    /// Prefix one apostrophe for such user text and for user text that already
    /// starts with an apostrophe. `restoreSpreadsheetText` reverses exactly
    /// this convention, so exported and re-imported notes keep their text.
    static func escapeSpreadsheetText(_ raw: String) -> String {
        if raw.hasPrefix("'") { return "'" + raw }
        if isSpreadsheetDangerous(raw) { return "'" + raw }
        return raw
    }

    /// Reverses `escapeSpreadsheetText`. Values from other applications that
    /// start with a literal apostrophe are preserved unless they look like
    /// this app's spreadsheet protection around a dangerous prefix.
    static func restoreSpreadsheetText(_ raw: String) -> String {
        if raw.hasPrefix("''") { return String(raw.dropFirst()) }
        if raw.hasPrefix("'") {
            let remainder = String(raw.dropFirst())
            if isSpreadsheetDangerous(remainder) { return remainder }
        }
        return raw
    }

    static func isSpreadsheetDangerous(_ raw: String) -> Bool {
        if let first = raw.first, first == "\t" || first == "\r" || first == "\n" {
            return true
        }
        let withoutLeadingSpaces = raw.drop(while: { $0 == " " || $0 == "\t" })
        guard let first = withoutLeadingSpaces.first else { return false }
        return first == "=" || first == "+" || first == "-" || first == "@"
    }
}
