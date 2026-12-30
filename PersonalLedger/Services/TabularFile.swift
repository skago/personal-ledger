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
        if let headerIndex = CSVCodec.detectHeaderIndex(in: rows), headerIndex > 0 {
            rows.removeFirst(headerIndex)
        }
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
        // Header names must be globally unique even when a generated suffix
        // (A (2)) collides with an existing literal header. Reserve every
        // non-empty original name first so generated names can never steal it.
        let reservedHeaders = Set(columns.compactMap { index -> String? in
            let raw = index < headerRow.count ? headerRow[index].trimmed : ""
            return raw.isEmpty ? nil : raw
        })
        var headers: [String] = []
        var usedHeaders = Set<String>()
        for index in columns {
            let raw = index < headerRow.count ? headerRow[index].trimmed : ""
            if !raw.isEmpty, !usedHeaders.contains(raw) {
                headers.append(raw)
                usedHeaders.insert(raw)
                continue
            }
            let base = raw.isEmpty ? "列 \(index + 1)" : raw
            if raw.isEmpty, !usedHeaders.contains(base), !reservedHeaders.contains(base) {
                headers.append(base)
                usedHeaders.insert(base)
                continue
            }
            var suffix = 2
            while true {
                let candidate = "\(base) (\(suffix))"
                if !usedHeaders.contains(candidate), !reservedHeaders.contains(candidate) {
                    headers.append(candidate)
                    usedHeaders.insert(candidate)
                    break
                }
                suffix += 1
            }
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
            let decoded = try CSVCodec.decodeText(data)
            let defaultDelimiter: Character = ext == "tsv" ? "\t" : ","
            let (text, delimiter) = CSVCodec.extractSeparatorDirective(from: decoded, defaultDelimiter: defaultDelimiter)
            let raw = try CSVCodec.parse(text: text, delimiter: delimiter)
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

    struct ParseError: LocalizedError, Equatable {
        enum Kind: Equatable {
            case unterminatedQuote
            case quoteInUnquotedField
            case invalidCharacterAfterClosingQuote
            case inconsistentFieldCount
        }

        let kind: Kind
        /// 1-based logical CSV record number, including the header record.
        let recordNumber: Int
        /// 1-based physical file line where the problem begins.
        let physicalLine: Int
        let detail: String
        let expectedColumnCount: Int?
        let actualColumnCount: Int?

        init(kind: Kind, recordNumber: Int, physicalLine: Int, detail: String,
             expectedColumnCount: Int? = nil, actualColumnCount: Int? = nil) {
            self.kind = kind
            self.recordNumber = recordNumber
            self.physicalLine = physicalLine
            self.detail = detail
            self.expectedColumnCount = expectedColumnCount
            self.actualColumnCount = actualColumnCount
        }

        var errorDescription: String? { detail }
    }

    /// Recognizes an optional Excel `sep=<char>` directive on the first line
    /// (for example `sep=;` or `sep=,`) and strips that directive line so the
    /// remaining text parses cleanly with the declared delimiter.
    static func extractSeparatorDirective(from text: String,
                                          defaultDelimiter: Character) -> (text: String, delimiter: Character) {
        var stripped = text
        if stripped.hasPrefix("\u{FEFF}") { stripped.removeFirst() }
        let normalized = stripped.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        guard let newline = normalized.firstIndex(of: "\n") else {
            return (text, defaultDelimiter)
        }
        let firstLine = String(normalized[..<newline]).trimmingCharacters(in: .whitespaces)
        let unquoted: String
        if firstLine.hasPrefix("\""), firstLine.hasSuffix("\""), firstLine.count >= 2 {
            unquoted = String(firstLine.dropFirst().dropLast())
        } else {
            unquoted = firstLine
        }
        let lower = unquoted.lowercased()
        if lower.hasPrefix("sep="), unquoted.count == 5, let delim = unquoted.last,
           delim == "," || delim == ";" || delim == "\t" || delim == "|" {
            let remainder = String(normalized[normalized.index(after: newline)...])
            return (remainder, delim)
        }
        return (text, defaultDelimiter)
    }

    /// Finds the true table header row while safely skipping leading file-level
    /// metadata / banner preamble rows emitted by third-party exporters (such
    /// as 随手记 `随手记导出文件(...)`, WeChat Pay, Alipay, or Excel title rows).
    ///
    /// A preamble row must have at most 2 non-empty cells; once a row with >= 3
    /// non-empty cells is reached, it is treated as the header so P2.6's strict
    /// per-row column-count check still catches any malformed data row.
    static func detectHeaderIndex(in rows: [[String]]) -> Int? {
        guard let firstNonEmpty = rows.firstIndex(where: { !$0.allSatisfy({ $0.trimmed.isEmpty }) }) else {
            return nil
        }
        func nonEmptyCellCount(_ row: [String]) -> Int {
            row.reduce(0) { $0 + ($1.trimmed.isEmpty ? 0 : 1) }
        }
        let firstRow = rows[firstNonEmpty]
        if firstRow.count >= 3 && nonEmptyCellCount(firstRow) >= 3 {
            return firstNonEmpty
        }
        let maxPreambleScan = 40
        var scannedNonEmpty = 0
        for candidateIndex in (firstNonEmpty + 1)..<rows.count {
            let candidate = rows[candidateIndex]
            if candidate.allSatisfy({ $0.trimmed.isEmpty }) { continue }
            scannedNonEmpty += 1
            if scannedNonEmpty > maxPreambleScan { break }
            let candidateNonEmpty = nonEmptyCellCount(candidate)
            if candidate.count >= 3 && candidateNonEmpty >= 3 {
                let guessedCount = ImportColumnMapping.guessed(headers: candidate.map(\.trimmed)).mappedColumns.count
                let hasSameWidthFollower = rows[(candidateIndex + 1)...].contains { row in
                    !row.allSatisfy({ $0.trimmed.isEmpty }) && row.count == candidate.count
                }
                if guessedCount >= 2 || hasSameWidthFollower {
                    return candidateIndex
                }
                // Encountered a multi-column non-preamble row; stop scanning.
                break
            }
            if candidateNonEmpty > 2 {
                break
            }
        }
        return firstNonEmpty
    }

    /// RFC 4180-style parser. Quotes protect commas, CR/LF and doubled quotes.
    /// Structural CSV errors throw before returning any rows: callers must not
    /// import a partial interpretation whose record boundaries are unknown.
    static func parse(text: String, delimiter: Character = ",") throws -> [[String]] {
        // Strip an optional leading UTF-8/UTF-16 BOM even when callers pass a
        // Swift String directly rather than going through `decodeText`.
        var cleaned = text
        if cleaned.hasPrefix("\u{FEFF}") { cleaned.removeFirst() }
        // Swift treats CRLF as one grapheme cluster; normalize every supported
        // newline style so line breaks can be recognized outside quoted fields.
        // A newline inside a quoted field is preserved as \n and still counts as
        // a physical file line.
        let normalized = cleaned.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        var rows: [[String]] = []
        var rowStartLines: [Int] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var justClosedQuote = false
        var quoteStartLine = 1
        var recordStartLine = 1
        var line = 1
        var index = normalized.startIndex
        let end = normalized.endIndex

        func currentRecordNumber() -> Int { rows.count + 1 }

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
                    justClosedQuote = true
                    index = normalized.index(after: index)
                    continue
                }
                if character == "\n" { line += 1 }
                field.append(character)
                index = normalized.index(after: index)
                continue
            }

            if justClosedQuote {
                if character == delimiter {
                    row.append(field)
                    field = ""
                    justClosedQuote = false
                    index = normalized.index(after: index)
                    continue
                }
                if character == "\n" {
                    row.append(field)
                    field = ""
                    rows.append(row)
                    rowStartLines.append(recordStartLine)
                    row = []
                    justClosedQuote = false
                    line += 1
                    recordStartLine = line
                    index = normalized.index(after: index)
                    continue
                }
                if character == " " || character == "\t" {
                    index = normalized.index(after: index)
                    continue
                }
                throw ParseError(
                    kind: .invalidCharacterAfterClosingQuote,
                    recordNumber: currentRecordNumber(), physicalLine: line,
                    detail: "CSV 第 \(currentRecordNumber()) 条记录（从文件第 \(line) 行开始）：闭合引号后出现无法识别的字符「\(character)」。闭合引号后只能接分隔符、换行或空白。已停止导入，未写入任何账单。"
                )
            }

            if character == "\"" {
                guard field.isEmpty else {
                    throw ParseError(
                        kind: .quoteInUnquotedField,
                        recordNumber: currentRecordNumber(), physicalLine: line,
                        detail: "CSV 第 \(currentRecordNumber()) 条记录（从文件第 \(line) 行开始）：引号只能出现在字段开头，或在字段内用两个连续引号（\"\"）表示。已停止导入，未写入任何账单。"
                    )
                }
                inQuotes = true
                quoteStartLine = line
            } else if character == delimiter {
                row.append(field)
                field = ""
            } else if character == "\n" {
                row.append(field)
                field = ""
                rows.append(row)
                rowStartLines.append(recordStartLine)
                row = []
                line += 1
                recordStartLine = line
            } else {
                field.append(character)
            }
            index = normalized.index(after: index)
        }

        if inQuotes {
            throw ParseError(
                kind: .unterminatedQuote,
                recordNumber: currentRecordNumber(), physicalLine: quoteStartLine,
                detail: "CSV 第 \(currentRecordNumber()) 条记录的引号从文件第 \(quoteStartLine) 行开始，直到文件末尾（第 \(line) 行）仍未闭合。无法确定记录边界，已停止导入，未写入任何账单。"
            )
        }
        if !field.isEmpty || !row.isEmpty || justClosedQuote {
            row.append(field)
            rows.append(row)
            rowStartLines.append(recordStartLine)
        }
        // A final line ending produces no extra empty row above. Drop wholly empty
        // trailing rows left by some spreadsheet exporters.
        while let last = rows.last, last.allSatisfy({ $0.trimmed.isEmpty }) {
            rows.removeLast()
            rowStartLines.removeLast()
        }
        // File-level guard before TabularFile.make normalizes rectangles. A
        // header/data width mismatch is exactly how an unquoted comma in an
        // amount becomes a plausible-looking wrong amount. Reject the whole
        // file instead of padding/generating extra columns. Leading single- or
        // two-cell file banners (such as 随手记/微信/支付宝 metadata lines) are
        // skipped before applying the strict table-width guard.
        if let headerIndex = detectHeaderIndex(in: rows) {
            let expected = rows[headerIndex].count
            for index in (headerIndex + 1)..<rows.count {
                let current = rows[index]
                if current.allSatisfy({ $0.trimmed.isEmpty }) { continue }
                guard current.count == expected else {
                    let recordNumber = index + 1
                    let lineNumber = rowStartLines[index]
                    throw ParseError(
                        kind: .inconsistentFieldCount,
                        recordNumber: recordNumber, physicalLine: lineNumber,
                        detail: "CSV 第 \(recordNumber) 条记录（从文件第 \(lineNumber) 行开始）有 \(current.count) 列，但表头有 \(expected) 列。列数不一致可能让金额、币种或备注错位；请给包含逗号的字段加双引号，或修正分隔符。已停止导入，未写入任何账单。",
                        expectedColumnCount: expected, actualColumnCount: current.count
                    )
                }
            }
            if headerIndex > 0 {
                return Array(rows[headerIndex...])
            }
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
