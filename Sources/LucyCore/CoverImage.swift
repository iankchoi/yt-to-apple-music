import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A picture that can become an album cover. Crop areas are in pixels from the top left.
public struct CoverImage: Equatable, @unchecked Sendable {
    public let cgImage: CGImage

    public init(data: Data) throws {
        // The thumbnail route also turns sideways photos upright.
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 4000,
        ] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { throw LucyError.coverFailed }
        cgImage = image
    }

    public static func == (a: CoverImage, b: CoverImage) -> Bool { a.cgImage === b.cgImage }

    public var pixelSize: CGSize { CGSize(width: cgImage.width, height: cgImage.height) }

    public var isSquare: Bool {
        abs(pixelSize.width - pixelSize.height) <= 0.02 * max(pixelSize.width, pixelSize.height)
    }

    public var centeredSquare: CGRect { Self.square(in: CGRect(origin: .zero, size: pixelSize)) }

    public func jpeg(crop: CGRect) throws -> Data {
        let area = crop.integral.intersection(CGRect(origin: .zero, size: pixelSize))
        guard !area.isEmpty, let part = cgImage.cropping(to: Self.square(in: area)) else { throw LucyError.coverFailed }
        let side = min(1500, part.width)
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { throw LucyError.coverFailed }
        let whole = CGRect(x: 0, y: 0, width: side, height: side)
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(whole)
        context.interpolationQuality = .high
        context.draw(part, in: whole)

        let data = NSMutableData()
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw LucyError.coverFailed }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw LucyError.coverFailed }
        return data as Data
    }

    private static func square(in area: CGRect) -> CGRect {
        let side = min(area.width, area.height)
        return CGRect(x: (area.midX - side / 2).rounded(.down), y: (area.midY - side / 2).rounded(.down), width: side, height: side)
    }
}
