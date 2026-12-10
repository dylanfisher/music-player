import Foundation

/// The fog figure (ADR 0273, quality round 1): how evenly a frame's light is spread over a 16
/// by 9 grid, times the share of the frame that isn't true black. 0 for a form on black or a
/// black frame, toward 1 for grain or haze from edge to edge with no form, no focal point and
/// no black, the critics' commonest finding in round 0. Read from a reduced frame, in linear
/// Display P3 at headroom 1, as the descriptors are.
enum Fog {
    static let columns = 16
    static let rows = 9
    /// True black: under 24 of video range's 16–235 luma, 0.0365 on the sRGB curve, which is
    /// this in linear light (the round-1 clip rubric's floor).
    static let blackLuminance: Float = 0.0365 / 12.92

    /// The fog of RGBA `pixels`, `width` by `height`, rows from the top: (1 − the cells'
    /// coefficient of variation of L*, floored at 0) × (1 − the share of pixels under
    /// `blackLuminance`).
    static func of(pixels: [Float], width: Int, height: Int) -> Double {
        let count = width * height
        guard count > 0 else { return 0 }
        var sums = [Double](repeating: 0, count: columns * rows)
        var sizes = [Double](repeating: 0, count: columns * rows)
        var black = 0
        for index in 0..<count {
            let (r, g, b) = (pixels[4 * index], pixels[4 * index + 1], pixels[4 * index + 2])
            let y = PictureDescriptors.luminance(
                min(max(r, 0), 1), min(max(g, 0), 1), min(max(b, 0), 1))
            if y < blackLuminance { black += 1 }
            let cell =
                (index / width) * rows / height * columns + (index % width) * columns / width
            sums[cell] += Double(PictureDescriptors.lightness(y))
            sizes[cell] += 1
        }
        let cells = zip(sums, sizes).map { $1 > 0 ? $0 / $1 : 0 }
        let mean = cells.reduce(0, +) / Double(cells.count)
        guard mean > 0 else { return 0 }
        let spread =
            (cells.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(cells.count))
            .squareRoot()
        return max(1 - spread / mean, 0) * (1 - Double(black) / Double(count))
    }
}
