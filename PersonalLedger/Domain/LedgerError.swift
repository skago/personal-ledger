import Foundation

enum LedgerError: LocalizedError, Equatable {
    case validation(String)
    case notFound(String)
    case blocked(String)
    case file(String)

    var errorDescription: String? {
        switch self {
        case .validation(let message), .notFound(let message),
             .blocked(let message), .file(let message):
            return message
        }
    }
}

extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var nilIfBlank: String? {
        let value = trimmed
        return value.isEmpty ? nil : value
    }
}
