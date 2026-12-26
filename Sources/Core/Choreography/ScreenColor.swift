import simd

/// The one color a picture is seen to be, from points spread over it. An average of a picture
/// mostly black, in two hues, is a gray it hasn't got, so its parts vote for their hue instead,
/// a vivid and light part counting most and a dark one not at all. Each part is the average of the
/// points in a block, as the eye blends a grain of many hues to gray. The votes fade over a few
/// pictures, so a flash doesn't take the color, and the hue holds until another clearly passes it.
package struct ScreenColor: Sendable {
    /// The points a side of a block.
    package static let block = 4
    /// The hues told apart, steps of OKLab's wheel, and how many each side are one color.
    static let hues = 24
    static let reach = 2
    /// The least light, of its brightest channel, of a block that counts, and the least share of
    /// the blocks that must for a picture to say anything.
    static let leastLight: Float = 0.004
    static let leastLit: Float = 0.007
    /// Under this mean colorfulness, in OKLab at full light, the picture is white.
    static let leastChroma: Float = 0.035
    /// What is left of the votes at the next picture.
    static let kept: Float = 0.5
    /// The share of the most votes the hue holds on with.
    static let holds: Float = 0.75
    /// The share of its white taken out of a vivid color, which on a bulb reads paler than on
    /// black, and the saturations it comes in between: a muted color stays muted.
    static let deepened: Float = 0.6
    static let vivid: ClosedRange<Float> = 0.45...0.85

    /// Each hue's colors at full light, summed by their votes, and the votes.
    private var votes = [SIMD4<Float>](repeating: .zero, count: hues)
    /// Every lit block's, by its light.
    private var all = SIMD4<Float>.zero
    private var hue: Int?
    /// The color in linear Display P3, its brightest channel at 1; the last one for a black
    /// picture, nil before the first.
    package private(set) var color: SIMD3<Float>?

    package init() {}

    /// Takes the next picture's `points`, in linear Display P3, in rows of `columns`.
    package mutating func take(_ points: some RandomAccessCollection<SIMD3<Float>>, columns: Int) {
        votes = votes.map { $0 * Self.kept }
        all *= Self.kept
        var lit = 0
        let (across, down) = (columns / Self.block, points.count / columns / Self.block)
        for row in 0..<down {
            for column in 0..<across {
                let light = Self.light(points, columns: columns, column: column, row: row)
                let most = light.max()
                guard most.isFinite, most >= Self.leastLight else { continue }
                lit += 1
                let full = light / most
                let lab = ColorScheme.lab(full)
                let chroma = simd_length(SIMD2(lab.y, lab.z))
                // The eye finds a light four times as strong some twice as light.
                let seen = min(most, 1).squareRoot()
                all += SIMD4(full, 1) * seen
                let turn = atan2(lab.z, lab.y) / (2 * .pi) + 1
                votes[Int(turn * Float(Self.hues)) % Self.hues] += SIMD4(full, 1) * seen * chroma
            }
        }
        guard Float(lit) >= Self.leastLit * Float(across * down) else { return }
        choose()
    }

    /// The mean light of a block.
    private static func light(
        _ points: some RandomAccessCollection<SIMD3<Float>>, columns: Int, column: Int, row: Int
    ) -> SIMD3<Float> {
        var sum = SIMD3<Float>.zero
        for y in 0..<block {
            let first = (row * block + y) * columns + column * block
            for x in 0..<block {
                sum += simd_max(points[points.index(points.startIndex, offsetBy: first + x)], .zero)
            }
        }
        return sum / Float(block * block)
    }

    private mutating func choose() {
        guard votes.reduce(0, { $0 + $1.w }) >= Self.leastChroma * all.w else {
            (color, hue) = (Self.full(all), nil)
            return
        }
        /// The votes round `hue`, the nearer the more.
        func near(_ hue: Int) -> SIMD4<Float> {
            (-Self.reach...Self.reach).reduce(.zero) { sum, step in
                sum + votes[(hue + step + Self.hues) % Self.hues] / Float(1 + abs(step))
            }
        }
        var best = votes.indices.max { near($0).w < near($1).w }!
        // A hue a little way round is the same one drifting, which is followed.
        if let hue, Self.steps(hue, best) > Self.reach, near(hue).w >= Self.holds * near(best).w {
            best = hue
        }
        hue = best
        let found = Self.full(near(best))
        let x = min(
            max(
                (1 - found.min() - Self.vivid.lowerBound)
                    / (Self.vivid.upperBound - Self.vivid.lowerBound), 0), 1)
        color = found - Self.deepened * x * found.min()
    }

    private static func full(_ sum: SIMD4<Float>) -> SIMD3<Float> {
        let light = SIMD3(sum.x, sum.y, sum.z)
        return light / light.max()
    }

    /// How many steps of the wheel lie between two hues, the short way round.
    private static func steps(_ a: Int, _ b: Int) -> Int {
        min(abs(a - b), hues - abs(a - b))
    }
}
