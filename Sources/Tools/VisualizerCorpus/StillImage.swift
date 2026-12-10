import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Rendered frames as images (ADR 0273): RGBA floats in extended linear Display P3 made 8-bit
/// sRGB, scaled, labelled and written as PNG, for the stills, the sheets and the strips.
enum StillImage {
    /// The longest edge of a still for the critics: past about 1456 px an image-reading model
    /// sees it reduced anyway.
    static let criticEdge = 1456

    /// RGBA floats in extended linear Display P3, `width` by `height`, as an 8-bit sRGB image.
    static func image(_ pixels: [Float], width: Int, height: Int) throws -> CGImage {
        var pixels = pixels
        guard let space = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3) else {
            throw CorpusError.badImage("no extended linear Display P3")
        }
        let floats = pixels.withUnsafeMutableBytes { bytes in
            CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 32,
                bytesPerRow: width * 16, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                    | CGBitmapInfo.floatComponents.rawValue
                    | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage()
        }
        guard let floats else { throw CorpusError.badImage("a \(width) by \(height) float frame") }
        let context = try context(width: width, height: height)
        context.draw(floats, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage() else {
            throw CorpusError.badImage("a \(width) by \(height) frame")
        }
        return image
    }

    /// An 8-bit sRGB context, filled with nothing.
    static func context(width: Int, height: Int) throws -> CGContext {
        guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw CorpusError.badImage("a \(width) by \(height) context") }
        context.interpolationQuality = .high
        return context
    }

    /// `image` scaled so its longest edge is at most `edge`.
    static func scaled(_ image: CGImage, longEdge edge: Int) throws -> CGImage {
        let scale = min(Double(edge) / Double(max(image.width, image.height)), 1)
        let width = max(Int((Double(image.width) * scale).rounded()), 1)
        let height = max(Int((Double(image.height) * scale).rounded()), 1)
        let context = try context(width: width, height: height)
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let scaled = context.makeImage() else {
            throw CorpusError.badImage("a \(width) by \(height) still")
        }
        return scaled
    }

    static func writePNG(_ image: CGImage, to url: URL) throws {
        guard
            let destination = CGImageDestinationCreateWithURL(
                url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw CorpusError.badImage("can't write \(url.path)") }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw CorpusError.badImage("can't write \(url.path)")
        }
    }

    /// Draws `text` in `context` with its baseline's left at `x`, `y`, Core Graphics' y from
    /// the bottom.
    static func label(
        _ text: String, in context: CGContext, x: CGFloat, y: CGFloat, size: CGFloat = 13,
        gray: CGFloat = 0.92
    ) {
        let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let attributed = NSAttributedString(
            string: text,
            attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(
                    gray: gray, alpha: 1),
            ])
        context.textPosition = CGPoint(x: x, y: y)
        CTLineDraw(CTLineCreateWithAttributedString(attributed), context)
    }
}
