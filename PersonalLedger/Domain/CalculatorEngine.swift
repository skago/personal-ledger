import Foundation

/// Small, deterministic four-function calculator for the custom amount keypad.
/// Uses Decimal and standard operator precedence; results are rounded to fen
/// only when converted back into the amount field.
enum CalculatorEngine {
    static func evaluate(_ expression: String) -> Decimal? {
        let normalized = expression
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "−", with: "-")
            .filter { !$0.isWhitespace }
        guard !normalized.isEmpty else { return nil }
        let chars = Array(normalized)
        var parser = Parser(chars: chars)
        guard let value = parser.parseExpression(), parser.index == chars.count else { return nil }
        return value
    }

    /// Returns integer fen for a positive result, rounded half-up to two decimal
    /// places. Nil means invalid expression, non-positive result, or out of range.
    static func minorUnits(from expression: String, fractionDigits: Int = 2) -> Int64? {
        guard let value = evaluate(expression), value > 0 else { return nil }
        let digits = max(0, min(6, fractionDigits))
        var scale = Decimal(1)
        for _ in 0..<digits { scale *= Decimal(10) }
        var cents = value * scale
        var rounded = Decimal()
        NSDecimalRound(&rounded, &cents, 0, .plain)
        let number = NSDecimalNumber(decimal: rounded)
        guard number != .notANumber, number.compare(NSDecimalNumber(decimal: Decimal(Money.maxMinor))) != .orderedDescending else {
            return nil
        }
        let result = number.int64Value
        guard result > 0, result <= Money.maxMinor else { return nil }
        return result
    }

    private struct Parser {
        let chars: [Character]
        var index = 0

        mutating func parseExpression() -> Decimal? {
            guard var value = parseTerm() else { return nil }
            while index < chars.count, chars[index] == "+" || chars[index] == "-" {
                let operation = chars[index]
                index += 1
                guard let right = parseTerm() else { return nil }
                value = operation == "+" ? value + right : value - right
            }
            return value
        }

        mutating func parseTerm() -> Decimal? {
            guard var value = parseNumber() else { return nil }
            while index < chars.count, chars[index] == "*" || chars[index] == "/" {
                let operation = chars[index]
                index += 1
                guard let right = parseNumber(), !(operation == "/" && right == 0) else { return nil }
                value = operation == "*" ? value * right : value / right
            }
            return value
        }

        mutating func parseNumber() -> Decimal? {
            let start = index
            var sawDigit = false
            while index < chars.count, chars[index].isNumber {
                index += 1
                sawDigit = true
            }
            if index < chars.count, chars[index] == "." {
                index += 1
                while index < chars.count, chars[index].isNumber {
                    index += 1
                    sawDigit = true
                }
            }
            guard sawDigit else { return nil }
            return Decimal(string: String(chars[start..<index]), locale: Locale(identifier: "en_US_POSIX"))
        }
    }
}
