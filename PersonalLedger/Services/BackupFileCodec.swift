import Foundation
import UniformTypeIdentifiers

/// File-level codec for automatic backups. Manual exports remain the readable
/// `LedgerBackup` JSON. Automatic backups prepend a four-byte magic marker to
/// the zlib-compressed JSON; decoding accepts both formats and always runs the
/// existing strict `BackupService.validate(data:)` before returning.
enum BackupFileCodec {
    static let compressedExtension = "plbackup"
    static let compressedMagic = Data([0x50, 0x4C, 0x42, 0x31]) // "PLB1"
    static let compressedTypeIdentifier = "com.personalledger.backup"

    /// Keep the identifier in sync with `UTExportedTypeDeclarations` in Info.plist.
    static var compressedContentType: UTType {
        UTType(exportedAs: compressedTypeIdentifier, conformingTo: .data)
    }

    static func encodeCompressed(_ backup: LedgerBackup) throws -> Data {
        let json = try BackupService.encode(backup)
        let compressed = try (json as NSData).compressed(using: .zlib) as Data
        var output = compressedMagic
        output.append(compressed)
        return output
    }

    static func isCompressed(_ data: Data) -> Bool {
        data.starts(with: compressedMagic)
    }

    /// Returns the decoded backup and the uncompressed JSON bytes (the input
    /// expected by `BackupService.restore`).
    static func decode(_ data: Data) throws -> (backup: LedgerBackup, raw: Data) {
        if isCompressed(data) {
            let payload = Data(data.dropFirst(compressedMagic.count))
            let raw = try (payload as NSData).decompressed(using: .zlib) as Data
            return (try BackupService.validate(data: raw), raw)
        }
        let normalized = data.starts(with: [0xEF, 0xBB, 0xBF]) ? Data(data.dropFirst(3)) : data
        return (try BackupService.validate(data: normalized), normalized)
    }
}
