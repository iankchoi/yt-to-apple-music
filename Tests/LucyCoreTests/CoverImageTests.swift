import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import LucyCore

/// A picture with a red left half and a blue right half.
func picture(_ width: Int, _ height: Int, as type: UTType = .png, orientation: Int = 1, clear: Bool = false) -> Data {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    if !clear {
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width / 2, height: height))
        context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
        context.fill(CGRect(x: width / 2, y: 0, width: width - width / 2, height: height))
    }
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, [kCGImagePropertyOrientation: orientation] as CFDictionary)
    CGImageDestinationFinalize(destination)
    return data as Data
}

/// The colour at a point counted from the top left.
private func colour(_ image: CGImage, _ x: Int, _ y: Int) -> [Int] {
    var pixel = [UInt8](repeating: 0, count: 4)
    let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
    return pixel.prefix(3).map(Int.init)
}
private func isClose(_ a: [Int], _ b: [Int]) -> Bool { zip(a, b).allSatisfy { abs($0 - $1) < 12 } }

@Suite struct CoverImageTests {
    static let webP = "UklGRjwAAABXRUJQVlA4IDAAAADQAQCdASoQAAwAAgA0JaACdLoB+AADsAD+8Oj3/yC5YXXI1/8gP+QH/ID/+PIAAAA="

    @Test(arguments: [UTType.png, .jpeg, .heic])
    func readsCommonFormats(_ type: UTType) throws {
        #expect(try CoverImage(data: picture(64, 48, as: type)).pixelSize == CGSize(width: 64, height: 48))
    }
    @Test func readsWebP() throws {
        #expect(try CoverImage(data: Data(base64Encoded: Self.webP)!).pixelSize == CGSize(width: 16, height: 12))
    }
    @Test func refusesThingsThatArentPictures() {
        #expect(throws: LucyError.coverFailed) { try CoverImage(data: Data("<html>".utf8)) }
        #expect(throws: LucyError.coverFailed) { try CoverImage(data: Data()) }
    }
    @Test func knowsWhatIsSquare() throws {
        #expect(try CoverImage(data: picture(300, 300)).isSquare)
        #expect(try CoverImage(data: picture(300, 295)).isSquare)
        let wide = try CoverImage(data: picture(400, 300))
        #expect(!wide.isSquare)
        #expect(wide.centeredSquare == CGRect(x: 50, y: 0, width: 300, height: 300))
    }
    @Test func cropsToTheChosenSquare() throws {
        let wide = try CoverImage(data: picture(400, 200))
        let right = try CoverImage(data: wide.jpeg(crop: CGRect(x: 200, y: 0, width: 200, height: 200)))
        #expect(right.pixelSize == CGSize(width: 200, height: 200))
        #expect(isClose(colour(right.cgImage, 10, 100), [0, 0, 255]))
    }
    @Test func coversAreJPEGsAndNeverHuge() throws {
        let big = try CoverImage(data: picture(2000, 2000))
        let data = try big.jpeg(crop: big.centeredSquare)
        #expect(data.starts(with: [0xFF, 0xD8]))
        #expect(try CoverImage(data: data).pixelSize == CGSize(width: 1500, height: 1500))
    }
    @Test func smallCoversAreNotEnlarged() throws {
        let small = try CoverImage(data: picture(90, 90))
        #expect(try CoverImage(data: small.jpeg(crop: small.centeredSquare)).pixelSize.width == 90)
    }
    @Test func cropOutsideThePictureIsStillSquare() throws {
        let wide = try CoverImage(data: picture(400, 200))
        let size = try CoverImage(data: wide.jpeg(crop: CGRect(x: 300, y: -50, width: 200, height: 200))).pixelSize
        #expect(size.width == size.height)
    }
    @Test func sidewaysPhotosAreTurnedUpright() throws {
        // Orientation 6: turn clockwise, so the red left half ends up on top.
        let photo = try CoverImage(data: picture(400, 200, as: .jpeg, orientation: 6))
        #expect(photo.pixelSize == CGSize(width: 200, height: 400))
        #expect(isClose(colour(photo.cgImage, 100, 20), [255, 0, 0]))
    }
    @Test func clearAreasBecomeWhite() throws {
        let clear = try CoverImage(data: picture(100, 100, clear: true))
        let flat = try CoverImage(data: clear.jpeg(crop: clear.centeredSquare))
        #expect(isClose(colour(flat.cgImage, 50, 50), [255, 255, 255]))
    }
}
