import Foundation
import ImageIO
import CoreGraphics
import AppKit

/// После декодирования CGImage неизменяем
final class DecodedPanelImage: @unchecked Sendable {
    let image: CGImage
    var byteCost: Int { image.bytesPerRow * image.height }
    init(_ image: CGImage) { self.image = image }
}

/// Кэш ограничен и обновляется при изменении размера файла или времени модификации
/// Общие элементы управления используют постоянный контрастный фон
actor PanelImageLoader {
    static let shared = PanelImageLoader()
    private let cache = NSCache<NSString, DecodedPanelImage>()
    private let maximumPixelSize: Int

    init(maximumPixelSize: Int = 4096) {
        self.maximumPixelSize = maximumPixelSize
        cache.countLimit = 12
        cache.totalCostLimit = 128 * 1024 * 1024
    }

    func load(path: String) throws -> DecodedPanelImage {
        try Task.checkCancellation()
        let access = try MediaFileAccess.open(path)
        let attributes = try FileManager.default.attributesOfItem(atPath: access.url.path)
        let modified = (attributes[.modificationDate] as? Date)?.timeIntervalSinceReferenceDate ?? 0
        let key = "\(access.url.path)|\(attributes[.size] ?? 0)|\(modified)" as NSString
        if let value = cache.object(forKey: key) { return value }
        let image: CGImage
        if let source = CGImageSourceCreateWithURL(access.url as CFURL, nil),
           let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize,
                kCGImageSourceShouldCacheImmediately: true
           ] as CFDictionary) { image = thumbnail }
        else if access.url.pathExtension.lowercased() == "svg", let vector = NSImage(contentsOf: access.url) {
            let longest = max(vector.size.width, vector.size.height, 1)
            let scale = min(CGFloat(maximumPixelSize) / longest, 1)
            var rect = CGRect(origin: .zero, size: CGSize(width: vector.size.width * scale, height: vector.size.height * scale))
            guard let raster = vector.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { throw CocoaError(.fileReadCorruptFile) }
            image = raster
        } else { throw CocoaError(.fileReadCorruptFile) }
        let value = DecodedPanelImage(image)
        cache.setObject(value, forKey: key, cost: value.byteCost)
        // Удерживаем доступ к URL до завершения декодирования ImageIO
        withExtendedLifetime(access) {}
        try Task.checkCancellation()
        return value
    }
}
