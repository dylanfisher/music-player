import Foundation

/// What a frame looks like, as numbers banded only against collapse (ADR 0273), and the
/// distance between two tracks' means of them, which says whether two tracks look unlike each
/// other. Read from a frame reduced to `PictureDescriptors.width` by `height`, in linear Display
/// P3 at headroom 1.
struct PictureDescriptors: Equatable, Codable {
    static let width = 480
    static let height = 270
    /// A pixel darker than this lightness, of 1, is dark; an edge is a change of lightness of
    /// `edgeStep` a pixel or more.
    static let darkLightness = 0.1
    static let edgeStep = 0.05

    /// Hasler and Süsstrunk's M: σ of the opponent pair plus 0.3 of its mean's length, on 0–255
    /// values (Hasler and Süsstrunk 2003, "Measuring colourfulness in natural images").
    var colorfulness: Double
    /// The Shannon entropy, in bits, of the lightness's histogram in 256 bins.
    var entropy: Double
    /// The share of pixels on an edge.
    var edges: Double
    /// The lightness's standard deviation.
    var contrast: Double
    var dark: Double
    /// The correlation of the lightness with its left-right mirror image.
    var mirror: Double
    /// How far the center of light is from the frame's, in frame heights.
    var offset: Double
    /// The 99th percentile of the lightness's change a pixel, taken as `edges` takes it, over
    /// the pixels not dark: high where a thin dense edge crosses the light, low in a soft
    /// cloud (ADR 0400).
    var sharpness: Double

    /// In `Scorecard.row`'s order of figures.
    var values: [Double] {
        [colorfulness, entropy, edges, contrast, dark, mirror, offset, sharpness]
    }

    init(
        colorfulness: Double, entropy: Double, edges: Double, contrast: Double, dark: Double,
        mirror: Double, offset: Double, sharpness: Double
    ) {
        (self.colorfulness, self.entropy, self.edges, self.contrast) =
            (colorfulness, entropy, edges, contrast)
        (self.dark, self.mirror, self.offset, self.sharpness) = (dark, mirror, offset, sharpness)
    }

    init(values: [Double]) {
        self.init(
            colorfulness: values[0], entropy: values[1], edges: values[2], contrast: values[3],
            dark: values[4], mirror: values[5], offset: values[6], sharpness: values[7])
    }

    /// Display P3's relative luminance of linear red, green and blue.
    static func luminance(_ r: Float, _ g: Float, _ b: Float) -> Float {
        0.2289746 * r + 0.6917385 * g + 0.0792869 * b
    }

    /// CIE lightness of a relative luminance, of 1.
    static func lightness(_ y: Float) -> Float {
        let y = min(max(y, 0), 1)
        let f = y > 0.008856 ? cbrt(y) : 7.787 * y + 16.0 / 116
        return (116 * f - 16) / 100
    }

    /// The sRGB curve, which Display P3 shares, on 0–255.
    static func encoded(_ value: Float) -> Float {
        let v = min(max(value, 0), 1)
        return 255 * (v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1 / 2.4) - 0.055)
    }

    /// The descriptors of RGBA `pixels`, `width` by `height`, rows from the top.
    init(pixels: [Float], width: Int, height: Int) {
        let count = width * height
        var lightness = [Float](repeating: 0, count: count)
        var (sumRG, sumYB, sumRG2, sumYB2) = (0.0, 0.0, 0.0, 0.0)
        var histogram = [Int](repeating: 0, count: 256)
        var (light, lightX, lightY, dark) = (0.0, 0.0, 0.0, 0)
        for index in 0..<count {
            let (r, g, b) = (pixels[4 * index], pixels[4 * index + 1], pixels[4 * index + 2])
            let y = Self.luminance(min(max(r, 0), 1), min(max(g, 0), 1), min(max(b, 0), 1))
            let l = Self.lightness(y)
            lightness[index] = l
            histogram[min(Int(l * 256), 255)] += 1
            if Double(l) < Self.darkLightness { dark += 1 }
            light += Double(y)
            lightX += Double(y) * Double(index % width)
            lightY += Double(y) * Double(index / width)
            let (er, eg, eb) = (Self.encoded(r), Self.encoded(g), Self.encoded(b))
            let rg = Double(er - eg)
            let yb = Double(0.5 * (er + eg) - eb)
            sumRG += rg
            sumYB += yb
            sumRG2 += rg * rg
            sumYB2 += yb * yb
        }
        let n = Double(max(count, 1))
        let (meanRG, meanYB) = (sumRG / n, sumYB / n)
        let spread = (max(sumRG2 / n - meanRG * meanRG, 0) + max(sumYB2 / n - meanYB * meanYB, 0))
            .squareRoot()
        colorfulness = spread + 0.3 * (meanRG * meanRG + meanYB * meanYB).squareRoot()
        entropy = histogram.reduce(0.0) { sum, bin in
            guard bin > 0 else { return sum }
            let p = Double(bin) / n
            return sum - p * log2(p)
        }
        var edgeCount = 0
        var litSteps: [Float] = []
        for y in 1..<max(height - 1, 1) {
            for x in 1..<max(width - 1, 1) {
                let at = y * width + x
                let dx = (lightness[at + 1] - lightness[at - 1]) / 2
                let dy = (lightness[at + width] - lightness[at - width]) / 2
                let step = (dx * dx + dy * dy).squareRoot()
                if Double(step) >= Self.edgeStep { edgeCount += 1 }
                if Double(lightness[at]) >= Self.darkLightness { litSteps.append(step) }
            }
        }
        edges = Double(edgeCount) / Double(max((width - 2) * (height - 2), 1))
        litSteps.sort()
        sharpness =
            litSteps.isEmpty ? 0 : Double(litSteps[Int(0.99 * Double(litSteps.count - 1))])
        let values = lightness.map(Double.init)
        let mean = values.reduce(0, +) / n
        contrast = (values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / n).squareRoot()
        self.dark = Double(dark) / n
        let mirrored = (0..<count).map { values[($0 / width) * width + width - 1 - $0 % width] }
        mirror = Scorecard.correlation(values, mirrored)
        offset =
            light > 0
            ? (pow(lightX / light - Double(width - 1) / 2, 2)
                + pow(lightY / light - Double(height - 1) / 2, 2)).squareRoot() / Double(height)
            : 0
    }

    /// The mean of each descriptor over `frames`.
    static func mean(_ frames: [PictureDescriptors]) -> PictureDescriptors? {
        guard let first = frames.first else { return nil }
        var sums = [Double](repeating: 0, count: first.values.count)
        for frame in frames {
            for (index, value) in frame.values.enumerated() { sums[index] += value }
        }
        return PictureDescriptors(values: sums.map { $0 / Double(frames.count) })
    }

    /// The distance between each pair of tracks' descriptors, each descriptor scaled by its
    /// standard deviation over the tracks so none outweighs the rest; nil for fewer than two.
    static func distances(_ tracks: [String: PictureDescriptors]) -> [(String, String, Double)]? {
        let ids = tracks.keys.sorted()
        guard ids.count >= 2 else { return nil }
        let vectors = ids.map { tracks[$0]!.values }
        let scales = (0..<vectors[0].count).map { index -> Double in
            let column = vectors.map { $0[index] }
            let mean = column.reduce(0, +) / Double(column.count)
            let spread =
                (column.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(column.count))
                .squareRoot()
            return spread > 1e-9 ? spread : 1
        }
        var pairs: [(String, String, Double)] = []
        for a in ids.indices {
            for b in ids.indices where b > a {
                let distance = zip(zip(vectors[a], vectors[b]), scales).reduce(0.0) {
                    $0 + pow(($1.0.0 - $1.0.1) / $1.1, 2)
                }.squareRoot()
                pairs.append((ids[a], ids[b], distance))
            }
        }
        return pairs
    }
}
