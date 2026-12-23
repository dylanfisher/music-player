/// Where the music steps near a section's boundary (ADR 0527). `SectionFinder` finds a boundary
/// where the seconds on either side differ most, which a filter opening before the change or a
/// bass still climbing after it moves off the change itself. The step is where the bands and
/// the level, read along the way from the old part to the new, rise most from the beats just
/// before to the beats just after. A slow fade has no such place, and its boundary stays.
struct SectionPlace {
    /// How far from a boundary its step is looked for, and the seconds either side of a place
    /// that say what the old and the new part are.
    static let reachSeconds = 4.0
    static let sideSeconds = SectionFinder.sideSeconds
    /// The least of the whole change a step makes over its beats: a fade over 2.5 s makes less.
    static let leastShare: Float = 0.4
    /// The least of the whole change that lies across a step's own sides, so a loud hit or a
    /// fill beside the change isn't it.
    static let leastAcross: Float = 0.75
    /// A step's beats either side are an even number, so a backbeat's snare is as often in
    /// each, and at least this long.
    static let shortSeconds = 0.8
    /// A change smaller than this, as the root mean square over the values, has no direction to
    /// read a step along.
    static let leastChange: Float = 0.01

    private let frameSeconds: Double
    private let count: Int
    private let dimensions: Int
    /// Running sums of the bands and the level, so a mean is two lookups.
    private let sums: [Double]
    private let short: Int

    /// `profiles` are `dimensions` values a frame, the bands and last the onset density, which
    /// is left out: it is averaged over seconds, so it ramps where the music steps. `level` is
    /// one a frame, not averaged where the caller has it.
    init(
        profiles: [Float], dimensions: Int, level: [Float], frameSeconds: Double,
        beatSeconds: Double?
    ) {
        self.frameSeconds = frameSeconds
        self.dimensions = dimensions
        count = level.count
        var sums = [Double](repeating: 0, count: (count + 1) * dimensions)
        for frame in 0..<count {
            for value in 0..<dimensions {
                let heard =
                    value < dimensions - 1
                    ? profiles[frame * dimensions + value] : level[frame]
                sums[(frame + 1) * dimensions + value] =
                    sums[frame * dimensions + value] + Double(heard)
            }
        }
        self.sums = sums
        let seconds =
            beatSeconds.map { 2 * $0 * (Self.shortSeconds / (2 * $0)).rounded(.up) }
            ?? Self.shortSeconds
        short = max(1, Int((seconds / frameSeconds).rounded()))
    }

    /// The step nearest the boundary at `seconds`, or `seconds` where the change has none.
    func step(near seconds: Double) -> Double {
        let boundary = Int((seconds / frameSeconds).rounded())
        let reach = Int(Self.reachSeconds / frameSeconds)
        let side = Int(Self.sideSeconds / frameSeconds)
        let (first, last) = (
            max(boundary - reach, short), min(boundary + reach, count - short)
        )
        guard first <= boundary, boundary <= last else { return seconds }
        let way = change(at: boundary, over: side)
        let whole = way.reduce(0) { $0 + $1 * $1 }
        guard (whole / Double(dimensions)).squareRoot() >= Double(Self.leastChange) else {
            return seconds
        }
        /// The share of the whole change across `frame`, `span` frames either side.
        func share(at frame: Int, over span: Int) -> Float {
            Float(zip(change(at: frame, over: span), way).reduce(0) { $0 + $1.0 * $1.1 } / whole)
        }
        var best: (frame: Int, share: Float)?
        for frame in first...last where share(at: frame, over: side) >= Self.leastAcross {
            let step = share(at: frame, over: short)
            if step >= Self.leastShare, step > best?.share ?? 0 { best = (frame, step) }
        }
        return best.map { Double($0.frame) * frameSeconds } ?? seconds
    }

    /// The mean of each value over the `span` frames from `frame` less that over the `span`
    /// before it, each cut at the track's ends.
    private func change(at frame: Int, over span: Int) -> [Double] {
        let (from, to) = (max(frame - span, 0), min(frame + span, count))
        return (0..<dimensions).map { value in
            func sum(_ at: Int) -> Double { sums[at * dimensions + value] }
            return (sum(to) - sum(frame)) / Double(max(to - frame, 1))
                - (sum(frame) - sum(from)) / Double(max(frame - from, 1))
        }
    }
}
