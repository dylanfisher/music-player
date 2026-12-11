import CoreGraphics
import Foundation

/// Drawing on a reading sheet (ADR 0274): a stretch of a track, `start` to `end` seconds,
/// across the plot, and one row at a time down the image, its y from the row's top.
struct ReadingCanvas {
    let context: CGContext
    let imageHeight: CGFloat
    let left: CGFloat
    let plotWidth: CGFloat
    let start: Double
    let end: Double
    /// The row being drawn, from the image's top.
    var top: CGFloat = 0
    var height: CGFloat = 0

    var pixelsPerSecond: Double { Double(plotWidth) / (end - start) }

    func x(_ seconds: Double) -> CGFloat {
        left + CGFloat((seconds - start) * pixelsPerSecond)
    }

    /// Whether `seconds` falls in the stretch drawn.
    func shows(_ seconds: Double) -> Bool { seconds >= start && seconds <= end }

    /// A rectangle from `x0` to `x1` and from `y0` to `y1` down the row, clipped to the plot.
    func fill(_ x0: CGFloat, _ x1: CGFloat, _ y0: CGFloat, _ y1: CGFloat, _ color: CGColor) {
        let low = max(x0, left)
        let high = min(x1, left + plotWidth)
        guard high > low else { return }
        context.setFillColor(color)
        context.fill(CGRect(x: low, y: imageHeight - top - y1, width: high - low, height: y1 - y0))
    }

    /// A span of seconds across the whole row, inset by `inset` at the top and bottom.
    func span(_ from: Double, _ to: Double, _ color: CGColor, inset: CGFloat = 2) {
        fill(x(from), max(x(to), x(from) + 1), inset, height - inset, color)
    }

    /// A tick at `seconds` from `y0` to `y1` down the row, at least a pixel wide.
    func tick(_ seconds: Double, _ color: CGColor, from y0: CGFloat = 0, to y1: CGFloat? = nil) {
        guard shows(seconds) else { return }
        let at = x(seconds).rounded(.down)
        fill(at, at + 1, y0, y1 ?? height, color)
    }

    /// `text` with its left at `x` and its baseline `baseline` down the row, if it starts in
    /// the plot; returns about where it ends, Helvetica's mean width a character.
    @discardableResult
    func text(
        _ text: String, at x: CGFloat, baseline: CGFloat, size: CGFloat = 11, gray: CGFloat = 0.92
    ) -> CGFloat {
        guard x >= left - 1, x < left + plotWidth else { return x }
        StillImage.label(
            text, in: context, x: x, y: imageHeight - top - baseline, size: size, gray: gray)
        return x + CGFloat(text.count) * size * 0.56
    }

    /// `text` in the gutter at the row's left, its baseline in the row's middle.
    func name(_ text: String) {
        StillImage.label(
            text, in: context, x: 6, y: imageHeight - top - height / 2 - 4, size: 11, gray: 0.75)
    }

    /// `values` sampled `perSecond` from 0 s, each 0 to 1, as a filled curve up from the row's
    /// bottom, the loudest of each pixel's values, or with `mean` their mean.
    func curve(_ values: [Float], perSecond: Double, _ color: CGColor, mean: Bool = false) {
        guard !values.isEmpty else { return }
        for pixel in 0..<Int(plotWidth) {
            let from = start + Double(pixel) / pixelsPerSecond
            let to = start + Double(pixel + 1) / pixelsPerSecond
            let first = max(Int(from * perSecond), 0)
            let last = min(max(Int(to * perSecond), first + 1), values.count)
            guard first < last else { continue }
            let slice = values[first..<last]
            let reduced = mean ? slice.reduce(0, +) / Float(slice.count) : slice.max()!
            let value = CGFloat(min(max(reduced, 0), 1))
            fill(
                left + CGFloat(pixel), left + CGFloat(pixel + 1), height - value * (height - 2),
                height, color)
        }
    }

    /// A guide line down the whole plot, from `y0` to `y1` down the image.
    func guide(_ seconds: Double, from y0: CGFloat, to y1: CGFloat, _ color: CGColor) {
        guard shows(seconds) else { return }
        let at = x(seconds).rounded(.down)
        context.setFillColor(color)
        context.fill(CGRect(x: at, y: imageHeight - y1, width: 1, height: y1 - y0))
    }

    static func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1)
        -> CGColor
    {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    /// A color of its own for each name, the same on every sheet.
    static func color(for name: String) -> CGColor {
        var hash: UInt32 = 2_166_136_261
        for byte in name.utf8 { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        let hue = CGFloat(hash % 360) / 360
        // HSV with full value and 0.55 saturation, to RGB.
        let sector = hue * 6
        let fraction = sector - sector.rounded(.down)
        let (p, q, t): (CGFloat, CGFloat, CGFloat) = (
            0.45, 1 - 0.55 * fraction, 0.45 + 0.55 * fraction
        )
        let rgb: (CGFloat, CGFloat, CGFloat) =
            switch Int(sector) % 6 {
            case 0: (1, t, p)
            case 1: (q, 1, p)
            case 2: (p, 1, t)
            case 3: (p, q, 1)
            case 4: (t, p, 1)
            default: (1, p, q)
            }
        return color(rgb.0 * 0.8, rgb.1 * 0.8, rgb.2 * 0.8)
    }
}
