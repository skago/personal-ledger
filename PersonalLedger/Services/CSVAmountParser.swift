import Foundation

/// Strict parser for CSV amount columns only. The normal entry fields,
/// expression keypad and search filter keep their existing `Money.parse`
/// behaviour; imported money must not be silently repaired from arbitrary text.
///
/// Accepted monetary format is deliberately explicit: ASCII digits, an optional
/// single `.` decimal separator, and optional ASCII `,` thousands separators in
/// standard 1–3 / 3 / 3 groups. A comma is only a thousands separator, never a
/// decimal separator. Signs are forbidden because CSV direction lives in the
/// 收支类型 column. No rounding or truncation happens here.
enum CSVAmountParseError: Error, Equatable, LocalizedError {
    case empty
    case signNotAllowed
    case scientificNotation
    case whitespaceInNumber
    case invalidCharacter(Character)
    case multipleDecimalPoints
    case invalidDecimalPoint
    case invalidThousandsGrouping
    case fractionTooManyDigits(allowed: Int)
    case notPositive
    case tooLarge

    var errorDescription: String? { message }

    var message: String {
        switch self {
        case .empty:
            return "金额为空"
        case .signNotAllowed:
            return "金额不能带正负号；请用收支类型表示方向，金额只填绝对值"
        case .scientificNotation:
            return "不支持科学计数法（如 1e3）；请填写普通十进制金额"
        case .whitespaceInNumber:
            return "数字中间不能包含空格；不支持空格分组，请用标准千位逗号（如 1,234.56）"
        case .invalidCharacter(let character):
            return "金额包含非法字符「\(character)」；只允许 ASCII 数字、小数点和千位逗号"
        case .multipleDecimalPoints:
            return "小数点只能出现一次"
        case .invalidDecimalPoint:
            return "小数点前后都需要数字"
        case .invalidThousandsGrouping:
            return "千位分隔符格式无效：逗号只作千位分隔，须按 1,234.56 的每三位一组格式；不支持 12,34 这类小数逗号"
        case .fractionTooManyDigits(let allowed):
            return "小数位超过该币种精度（最多 \(allowed) 位）；不会四舍五入或截断"
        case .notPositive:
            return "金额必须大于零"
        case .tooLarge:
            return "金额超出允许范围（最多 999,999,999,999 个最小货币单位）"
        }
    }
}

enum CSVAmountParser {
    static func parse(_ raw: String, fractionDigits: Int) throws -> Int64 {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { throw CSVAmountParseError.empty }
        if value.contains("+") || value.contains("-") { throw CSVAmountParseError.signNotAllowed }
        if value.contains("e") || value.contains("E") { throw CSVAmountParseError.scientificNotation }
        if value.contains(where: { $0.isWhitespace }) { throw CSVAmountParseError.whitespaceInNumber }
        for character in value where !isASCII(character) && character != "." && character != "," {
            throw CSVAmountParseError.invalidCharacter(character)
        }

        let pieces = value.split(separator: ".", omittingEmptySubsequences: false)
        guard pieces.count <= 2 else { throw CSVAmountParseError.multipleDecimalPoints }
        let wholeText = String(pieces[0])
        guard !wholeText.isEmpty else { throw CSVAmountParseError.invalidDecimalPoint }
        let fractionText: String
        if pieces.count == 2 {
            fractionText = String(pieces[1])
            guard !fractionText.isEmpty else { throw CSVAmountParseError.invalidDecimalPoint }
        } else {
            fractionText = ""
        }
        guard fractionText.allSatisfy(isASCIIDigit) else {
            if fractionText.contains(",") { throw CSVAmountParseError.invalidThousandsGrouping }
            let bad = fractionText.first(where: { !isASCIIDigit($0) }) ?? ","
            throw CSVAmountParseError.invalidCharacter(bad)
        }
        let wholeDigits = try ungroupThousands(wholeText)
        let digits = max(0, min(6, fractionDigits))
        guard fractionText.count <= digits else {
            throw CSVAmountParseError.fractionTooManyDigits(allowed: digits)
        }
        guard let whole = Int64(wholeDigits) else { throw CSVAmountParseError.tooLarge }
        let factor = pow10(digits)
        guard whole <= Money.maxMinor / factor else { throw CSVAmountParseError.tooLarge }
        let padded = digits == 0 ? "" : fractionText.padding(toLength: digits, withPad: "0", startingAt: 0)
        let fraction = digits == 0 ? 0 : (Int64(padded) ?? 0)
        let (multiplied, overflow) = whole.multipliedReportingOverflow(by: factor)
        guard !overflow else { throw CSVAmountParseError.tooLarge }
        let (total, addOverflow) = multiplied.addingReportingOverflow(fraction)
        guard !addOverflow else { throw CSVAmountParseError.tooLarge }
        guard total > 0 else { throw CSVAmountParseError.notPositive }
        guard total <= Money.maxMinor else { throw CSVAmountParseError.tooLarge }
        return total
    }

    private static func ungroupThousands(_ whole: String) throws -> String {
        guard whole.contains(",") else {
            guard whole.allSatisfy(isASCIIDigit) else {
                let bad = whole.first(where: { !isASCIIDigit($0) }) ?? ","
                throw CSVAmountParseError.invalidCharacter(bad)
            }
            return whole
        }
        let groups = whole.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        guard groups.count >= 2,
              let first = groups.first,
              (1...3).contains(first.count),
              first.allSatisfy(isASCIIDigit),
              groups.dropFirst().allSatisfy({ $0.count == 3 && $0.allSatisfy(isASCIIDigit) }) else {
            throw CSVAmountParseError.invalidThousandsGrouping
        }
        return groups.joined()
    }

    private static func pow10(_ digits: Int) -> Int64 {
        var result: Int64 = 1
        for _ in 0..<digits { result *= 10 }
        return result
    }

    private static func isASCII(_ character: Character) -> Bool {
        character.unicodeScalars.count == 1
            && character.unicodeScalars.first.map { $0.value >= 48 && $0.value <= 57 } == true
    }

    private static func isASCIIDigit(_ character: Character) -> Bool { isASCII(character) }
}
