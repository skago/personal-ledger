import UIKit

/// Local photo-backed category icons. Files are small JPEGs under
/// `<database directory>/CategoryIcons/`; the database only stores the relative
/// filename. Nothing here uploads or fetches remote resources.
final class CategoryIconStore {
    let directory: URL

    /// One bounded, process-wide cache. Restore builds a fresh store instance,
    /// so sharing by directory+filename lets it invalidate what the live
    /// CategoryIcon views already decoded. Category icons are tiny (<=256px
    /// JPEGs) and there is no reason to touch disk and decode on every list
    /// relayout/scroll.
    private static let imageCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.name = "com.personalledger.categoryIcons"
        cache.totalCostLimit = 8 * 1024 * 1024
        return cache
    }()

    init(manager: DatabaseManager) {
        if let databaseURL = manager.url {
            directory = databaseURL.deletingLastPathComponent()
                .appendingPathComponent("CategoryIcons", isDirectory: true)
        } else {
            directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("PersonalLedgerCategoryIcons-\(UUID().uuidString)", isDirectory: true)
        }
    }

    init(directory: URL) {
        self.directory = directory
    }

    func url(for filename: String) -> URL? {
        guard Self.isSafeFilename(filename) else { return nil }
        return directory.appendingPathComponent(filename)
    }

    func data(for filename: String) -> Data? {
        guard let url = url(for: filename) else { return nil }
        return try? Data(contentsOf: url)
    }

    func image(named filename: String?) -> UIImage? {
        guard let filename else { return nil }
        let key = cacheKey(filename)
        if let cached = Self.imageCache.object(forKey: key) { return cached }
        guard let data = data(for: filename), let decoded = UIImage(data: data) else { return nil }
        // Decode once on this lookup rather than leaving lazy image backing
        // data to be re-decoded during scrolling/layout.
        let image = decoded.preparingForDisplay() ?? decoded
        Self.imageCache.setObject(image, forKey: key, cost: data.count)
        return image
    }

    /// Saves already-normalised square JPEG bytes and returns a fresh filename.
    @discardableResult
    func saveIconData(_ data: Data, filename: String? = nil) throws -> String {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let name = filename ?? UUID().uuidString.lowercased() + ".jpg"
        guard let url = url(for: name) else { throw LedgerError.validation("图标文件名无效。") }
        try data.write(to: url, options: .atomic)
        Self.imageCache.removeObject(forKey: cacheKey(name))
        return name
    }

    func delete(filename: String) {
        guard let url = url(for: filename) else { return }
        try? FileManager.default.removeItem(at: url)
        Self.imageCache.removeObject(forKey: cacheKey(filename))
    }

    private func cacheKey(_ filename: String) -> NSString {
        "\(directory.path)|\(filename)" as NSString
    }

    static func isSafeFilename(_ filename: String) -> Bool {
        !filename.isEmpty && filename == URL(fileURLWithPath: filename).lastPathComponent &&
            !filename.contains("/") && !filename.contains("..")
    }

    /// Downscale, square-crop in the centre and JPEG-compress a PhotosPicker
    /// image. EXIF orientation is honoured by UIImage.draw(in:).
    static func normalisedIconData(from image: UIImage, side: CGFloat = 256,
                                   quality: CGFloat = 0.82) -> Data? {
        let source = image.size
        let shortest = min(source.width, source.height)
        guard shortest > 0 else { return nil }
        let scale = side / shortest
        let drawSize = CGSize(width: source.width * scale, height: source.height * scale)
        let origin = CGPoint(x: (side - drawSize.width) / 2, y: (side - drawSize.height) / 2)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        let normalized = renderer.image { _ in
            UIColor.systemBackground.setFill()
            UIRectFill(CGRect(x: 0, y: 0, width: side, height: side))
            image.draw(in: CGRect(origin: origin, size: drawSize))
        }
        return normalized.jpegData(compressionQuality: quality)
    }
}
