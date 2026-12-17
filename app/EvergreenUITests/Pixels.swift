import CoreGraphics
import XCTest

/// The contrast between two points of a picture, as WCAG works it out.
enum Pixels {
    static func contrast(in picture: CGImage, from first: CGPoint, to second: CGPoint) throws -> Double {
        let pair = [try luminance(of: picture, at: first), try luminance(of: picture, at: second)].sorted()
        return (pair[1] + 0.05) / (pair[0] + 0.05)
    }

    /// `point` is a share of the width and the height, from the top left.
    private static func luminance(of picture: CGImage, at point: CGPoint) throws -> Double {
        let spot = CGRect(x: point.x * CGFloat(picture.width), y: point.y * CGFloat(picture.height), width: 1, height: 1).integral
        let pixel = try XCTUnwrap(picture.cropping(to: spot))
        var bytes = [UInt8](repeating: 0, count: 4)
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(
            CGContext(
                data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let linear = bytes.prefix(3).map { byte -> Double in
            let share = Double(byte) / 255
            return share <= 0.04045 ? share / 12.92 : pow((share + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }
}
