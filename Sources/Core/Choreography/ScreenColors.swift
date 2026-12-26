import simd

/// The colors a picture is seen to be, the obvious one first, from points spread over it. An
/// average of a picture mostly black, in two hues, is a gray it hasn't got, so the points vote for
/// their hue instead, a vivid and light one counting most and a dark one not at all. The votes
/// fade over a few pictures, so a flash doesn't take the colors, and the main hue holds until
/// another clearly passes it.
package struct ScreenColors: Sendable {
    /// The hues told apart, steps of OKLab's wheel, and how many each side are one color.
    static let hues = 24
    static let reach = 2
    /// The least lightness and colorfulness, in OKLab, of a point that votes for its hue.
    static let leastLight: Float = 0.2
    static let leastChroma: Float = 0.04
    /// The least share of the points lit for a picture to say anything.
    static let leastLit: Float = 0.002
    /// Under this share of the lit points with a hue, the picture is white.
    static let leastColored: Float = 0.1
    /// What is left of the votes at the next picture.
    static let kept: Float = 0.5
    /// The share of the most votes the main hue holds on with, and another color needs to be given.
    static let holds: Float = 0.75
    static let counts: Float = 0.15
    static let most = 3
    /// The share of its white taken out of a color: on black it reads as vivid, on a bulb as pale.
    static let deepened: Float = 0.6

    /// Each hue's light, summed by its votes, and the votes.
    private var votes = [SIMD4<Float>](repeating: .zero, count: hues)
    private var white = SIMD4<Float>.zero
    private var colored: Float = 0
    private var main: Int?
    /// The colors, in linear Display P3; the last ones for a black picture, none before the first.
    package private(set) var colors: [SIMD3<Float>] = []

    package init() {}

    /// Takes the next picture's `points`, in linear Display P3.
    package mutating func take(_ points: some Collection<SIMD3<Float>>) {
        votes = votes.map { $0 * Self.kept }
        white *= Self.kept
        colored *= Self.kept
        for point in points where point.max() > 0 && point.sum().isFinite {
            let lab = ColorScheme.lab(simd_max(point, .zero))
            guard lab.x >= Self.leastLight else { continue }
            white += SIMD4(point, 1)
            let chroma = simd_length(SIMD2(lab.y, lab.z))
            guard chroma >= Self.leastChroma else { continue }
            colored += 1
            let turn = atan2(lab.z, lab.y) / (2 * .pi) + 1
            votes[Int(turn * Float(Self.hues)) % Self.hues] += SIMD4(point * chroma, chroma)
        }
        guard white.w >= Self.leastLit * Float(points.count) else { return }
        guard colored >= Self.leastColored * white.w else {
            (colors, main) = ([SIMD3(white.x, white.y, white.z) / white.w], nil)
            return
        }
        choose()
    }

    /// How many steps of the wheel lie between two hues, the short way round.
    private static func steps(_ a: Int, _ b: Int) -> Int {
        min(abs(a - b), hues - abs(a - b))
    }

    private mutating func choose() {
        var left = votes
        /// The votes round `hue`, the nearer the more.
        func near(_ hue: Int) -> SIMD4<Float> {
            (-Self.reach...Self.reach).reduce(.zero) { sum, step in
                sum + left[(hue + step + Self.hues) % Self.hues]
                    / Float(1 + abs(step))
            }
        }
        var found: [SIMD3<Float>] = []
        var first: Float = 0
        while found.count < Self.most {
            var hue = left.indices.max { near($0).w < near($1).w }!
            if found.isEmpty {
                // A hue a little way round is the main one drifting, which is followed.
                if let main, Self.steps(main, hue) > Self.reach,
                    near(main).w >= Self.holds * near(hue).w
                {
                    hue = main
                }
                (main, first) = (hue, near(hue).w)
            }
            let sum = near(hue)
            guard sum.w > 0, sum.w >= Self.counts * first else { break }
            let color = SIMD3(sum.x, sum.y, sum.z) / sum.w
            found.append(color - Self.deepened * color.min())
            for step in -Self.reach...Self.reach {
                left[(hue + step + Self.hues) % Self.hues] = .zero
            }
        }
        colors = found
    }
}
