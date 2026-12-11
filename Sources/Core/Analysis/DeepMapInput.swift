import Foundation

/// What one pass over a file collects for the deep map (ADR 0274), beside the map's frames:
/// each hop's flux in the three onset groups and the raw level of four band groups, and each
/// frame's pitch classes and bands. Kept only while the map is made: about 3 MB for ten
/// minutes.
struct DeepMapInput {
    /// The seconds between hops, and the time the first hop's flux describes, as the beat grid
    /// reads it.
    var hopSeconds: Double
    var firstHopSeconds: Double
    /// The low, mid and high flux of each hop.
    var lowFlux: [Float] = []
    var midFlux: [Float] = []
    var highFlux: [Float] = []
    /// The unsmoothed level of each of `DeepMap.Pulse.groupBands` in each hop, on the bands'
    /// scale, four values a hop.
    var groupLevels: [Float] = []
    /// Each frame's 12 pitch classes and 16 bands, flat.
    var chroma: [Float] = []
    var bands: [Float] = []

    var hopCount: Int { lowFlux.count }

    /// The time hop `index` describes.
    func seconds(ofHop index: Int) -> Double { firstHopSeconds + Double(index) * hopSeconds }

    /// The hop nearest `seconds`, within the hops.
    func hop(at seconds: Double) -> Int {
        min(max(Int(((seconds - firstHopSeconds) / hopSeconds).rounded()), 0), max(hopCount - 1, 0))
    }

    /// The largest of `values` over the hops within `reach` seconds of `seconds`.
    func peak(_ values: [Float], near seconds: Double, reach: Double) -> Float {
        let first = hop(at: seconds - reach)
        let last = hop(at: seconds + reach)
        var best: Float = 0
        for index in first...last { best = max(best, values[index]) }
        return best
    }

    /// The level of band group `group` in hop `index`.
    func groupLevel(_ group: Int, hop index: Int) -> Float { groupLevels[index * 4 + group] }
}

/// Small numeric helpers the deep map's readers share.
enum DeepMath {
    static func mean(_ values: ArraySlice<Float>) -> Float {
        values.isEmpty ? 0 : values.reduce(0, +) / Float(values.count)
    }

    static func mean(_ values: [Float]) -> Float { mean(values[...]) }

    static func standardDeviation(_ values: [Float]) -> Float {
        guard values.count > 1 else { return 0 }
        let average = mean(values)
        return (values.reduce(0) { $0 + ($1 - average) * ($1 - average) } / Float(values.count))
            .squareRoot()
    }

    /// The value `share` of the way up `values` sorted; 0 for none.
    static func percentile(_ values: [Float], _ share: Double) -> Float {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        return sorted[min(sorted.count - 1, max(0, Int(share * Double(sorted.count - 1))))]
    }

    static func clamp(_ value: Float) -> Float { min(max(value, 0), 1) }

    /// `vector` scaled to length 1; zeros stay zeros.
    static func normalized(_ vector: [Float]) -> [Float] {
        let length = vector.reduce(0) { $0 + $1 * $1 }.squareRoot()
        return length > 1e-9 ? vector.map { $0 / length } : vector
    }

    static func dot(_ a: [Float], _ b: [Float]) -> Float {
        var sum: Float = 0
        for index in a.indices { sum += a[index] * b[index] }
        return sum
    }

    /// Codes 0 to 255 for values 0 to 1.
    static func codes(_ values: [Float]) -> Data {
        Data(values.map { UInt8(min(255, max(0, ($0 * 255).rounded()))) })
    }

    /// The slope of the least-squares line through `values` against their index, and how
    /// much of their variance it explains.
    static func trend(_ values: ArraySlice<Float>) -> (slope: Float, fit: Float) {
        let n = Float(values.count)
        guard values.count > 2 else { return (0, 0) }
        let xMean = (n - 1) / 2
        let yMean = mean(values)
        var sxy: Float = 0
        var sxx: Float = 0
        var syy: Float = 0
        for (offset, value) in values.enumerated() {
            let x = Float(offset) - xMean
            sxy += x * (value - yMean)
            sxx += x * x
            syy += (value - yMean) * (value - yMean)
        }
        let slope = sxy / sxx
        return (slope, syy > 1e-12 ? (sxy * sxy) / (sxx * syy) : 0)
    }
}
