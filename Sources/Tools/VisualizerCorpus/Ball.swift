import Foundation
import simd

/// The ball figure (ADR 0276's body amendment): whether a frame shows one compact object on
/// black, how round and hard-edged it is, and where its center is. The owner finds a hard-edged
/// ball centered on black too common; this measures how common. Read from a reduced frame, in
/// linear Display P3 at headroom 1, as the fog is.
///
/// The frame's luminance goes to a grid of square cells, smoothed over 3 by 3 against the
/// grain. A cell is lit over `litShare` of the frame's bright end; the largest 4-connected run
/// of lit cells is the blob. From the blob's center of light its edge is found along `angles`
/// rays; where a ray leaves the frame before the blob, that way is clipped. The edge's
/// hardness is read from the pixels themselves, unsmoothed, averaged round the rays.
struct Ball: Equatable {
    static let rows = 54
    /// The share of the brightest cells' light (`brightQuantile`) over which a cell is lit.
    static let litShare: Float = 0.15
    static let brightQuantile = 0.95
    static let angles = 48
    /// A compact object: this share of the lit cells in the blob or more, this share of the
    /// band round it dark or more, at least this share of its edge inside the frame, and at
    /// most this share of the frame.
    static let leastBlob = 0.8
    static let leastBlack = 0.8
    static let leastInside = 0.5
    static let mostFrame = 0.7
    /// A ball the frame cuts: as alone, some of its edge rays clipped and at least this share
    /// in the frame, and its edge as round (`arcRoundness`), so it isn't a ball only because
    /// the frame cuts it. A flock framed nearer than whole is cut by the frame's top and
    /// bottom; its edge, hard or soft, still counts here.
    static let leastClippedInside = 0.15
    /// A ball: a compact object this round or rounder. The owner's balls (2026-12-11) measure
    /// 0.95 to 0.99, the lattice's square emblem 0.91 and the cells look's clump on track 05
    /// 0.84 to 0.89; a ragged cloud of cells 0.3 to 0.8.
    static let leastRoundness = 0.85
    /// A round ball, a circle: this round or rounder. Between the lattice's emblem (0.91) and
    /// the owner's balls (0.95 to 0.99); a ball of 0.85 can be an ellipse half again as long
    /// as it is wide, which the flock's stretched bound (`FormBody`) makes, a body rather than
    /// the ball the owner named.
    static let leastCircle = 0.93
    /// A hard edge: the edge's light falls from 90% to 10% of the way from just inside it to
    /// outside within this share of its radius. The owner's hard balls (2026-12-11) measure
    /// 0.01 to 0.11 and the iridescent one 0.23, the soft one he likes 0.27: the last two are
    /// close, since the particles stop at the flock's bound in both and only the light inside
    /// falls off differently. Five screenshots set it, with 0.02 between the hardest soft one
    /// and the softest hard one, so a ball near 0.25 could be either.
    static let hardWidth = 0.25
    /// The hard-edged disc the owner named on 2026-12-13 (ADR 0346): a ball, whole or cut,
    /// whose rim (`Rays.rim`) is this many pixels wide or less in a frame 1080 high, and whose
    /// inside doesn't thin out from a bright center (`flatInside`, the light just inside the
    /// rim over the center's). The owner's screenshot measures 2 pixels (4 read at 480 by
    /// 270, a pixel there), the flock piled on the grid's guard 2 to 4, the rings' ball on
    /// track 06 6 to 11 and a bound's band's edge 9 to 67.
    static let discRim = 5.0
    static let flatInside: ClosedRange<Double> = 0.45...2
    /// The height a disc's rim is counted in, in pixels.
    static let discHeight = 1080.0

    /// The band round the blob the black share is read in, in its radii.
    static let around: ClosedRange<Double> = 1.15...1.6
    /// Centered: within this distance of the frame's center, in frame halves.
    static let centeredWithin = 0.1

    /// The share of the lit cells in the blob.
    var blobShare: Double
    /// The share of the band round the blob that is dark.
    var blackAround: Double
    /// The blob's share of the frame.
    var frameShare: Double
    /// The share of the blob's edge rays that end inside the frame.
    var inside: Double
    /// One less the spread of the edge's radius over its mean, of the rays inside the frame.
    var roundness: Double
    /// One less the root mean square of the edge's distance from the circle that fits it best
    /// over that circle's radius: as `roundness` on a whole ball, and right on a ball the
    /// frame cuts, whose center of light isn't its center.
    var arcRoundness = 0.0
    /// How far the edge's light takes to fall from 90% to 10%, in the blob's radii.
    var edgeWidth: Double
    /// The same in pixels of a frame `discHeight` high, from the edge rays' mean radius.
    var rimPixels = Double.infinity
    /// The light just inside the edge (0.6 to 0.85 radii) over the center's (within 0.3).
    var insideSlope = 0.0
    /// The blob's center of light from the frame's, in frame halves: x to the right, y down.
    var center: SIMD2<Double>

    /// One compact object on black.
    var isCompact: Bool {
        blobShare >= Self.leastBlob && blackAround >= Self.leastBlack
            && inside >= Self.leastInside && frameShare <= Self.mostFrame
    }
    /// A compact object round enough to read as a ball.
    var isBall: Bool { isCompact && roundness >= Self.leastRoundness }
    var isHard: Bool { edgeWidth < Self.hardWidth }
    /// The hard-edged disc (`discRim`), whole or cut.
    var isDisc: Bool {
        (isBall || isClippedBall) && rimPixels <= Self.discRim
            && Self.flatInside.contains(insideSlope)
    }
    /// A ball as round as a circle.
    var isRound: Bool { isBall && roundness >= Self.leastCircle }
    /// A ball the frame cuts, its edge still in view (`leastClippedInside`).
    var isClippedBall: Bool {
        !isBall && blobShare >= Self.leastBlob && blackAround >= Self.leastBlack
            && inside < 1 && inside >= Self.leastClippedInside
            && arcRoundness >= Self.leastRoundness
    }
    /// How far the center is from the frame's, in frame halves.
    var offset: Double { (center.x * center.x + center.y * center.y).squareRoot() }
    var isCentered: Bool { offset <= Self.centeredWithin }

    /// The ball figure of RGBA `pixels`, `width` by `height`, rows from the top; nil for a
    /// frame with nothing lit.
    static func of(pixels: [Float], width: Int, height: Int) -> Ball? {
        let rows = Self.rows
        let columns = max(Int((Double(width) * Double(rows) / Double(height)).rounded()), 1)
        var luminance = [Float](repeating: 0, count: width * height)
        var sums = [Float](repeating: 0, count: columns * rows)
        var sizes = [Float](repeating: 0, count: columns * rows)
        for index in 0..<(width * height) {
            let (r, g, b) = (pixels[4 * index], pixels[4 * index + 1], pixels[4 * index + 2])
            let y = PictureDescriptors.luminance(
                min(max(r, 0), 1), min(max(g, 0), 1), min(max(b, 0), 1))
            luminance[index] = y
            let cell = (index / width) * rows / height * columns + (index % width) * columns / width
            sums[cell] += y
            sizes[cell] += 1
        }
        let raw = zip(sums, sizes).map { $1 > 0 ? $0 / $1 : 0 }
        let grid = Grid(columns: columns, rows: rows, light: smoothed(raw, columns, rows))
        guard let blob = grid.blob() else { return nil }
        // The radial profile from the pixels, in the blob's radii along each ray in the frame.
        let (sx, sy) = (Double(width) / Double(columns), Double(height) / Double(rows))
        var profile = [Double](repeating: 0, count: Profile.bins)
        var counts = [Double](repeating: 0, count: Profile.bins)
        for index in 0..<(width * height) {
            let x = (Double(index % width) + 0.5) / sx - blob.center.x
            let y = (Double(index / width) + 0.5) / sy - blob.center.y
            guard let rho = blob.rho(x, y) else { continue }
            let bin = Int(rho / Profile.binWidth)
            if bin < Profile.bins {
                profile[bin] += Double(luminance[index])
                counts[bin] += 1
            }
        }
        for bin in 0..<Profile.bins where counts[bin] > 0 { profile[bin] /= counts[bin] }
        let found = blob.edges.compactMap { $0 }
        let mean = found.isEmpty ? 0 : found.reduce(0, +) / Double(found.count)
        let spread =
            found.isEmpty
            ? 0
            : (found.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(found.count))
                .squareRoot()
        var points: [SIMD2<Double>] = []
        for (ray, edge) in blob.edges.enumerated() {
            guard let edge else { continue }
            let angle = 2 * Double.pi * Double(ray) / Double(angles)
            points.append(blob.center + edge * SIMD2(cos(angle), sin(angle)))
        }
        let rays = Rays(
            luminance: luminance, width: width, height: height,
            center: SIMD2(blob.center.x * sx, blob.center.y * sy),
            edges: blob.edges.map { $0.map { $0 * sx } })
        return Ball(
            blobShare: blob.share, blackAround: blob.blackAround,
            frameShare: Double(blob.cells) / Double(columns * rows),
            inside: Double(found.count) / Double(angles),
            roundness: mean > 0 ? max(1 - spread / mean, 0) : 0,
            arcRoundness: arcRoundness(points),
            edgeWidth: Profile(values: profile, counts: counts).edgeWidth,
            rimPixels: rays.rim * Self.discHeight / Double(height),
            insideSlope: rays.insideSlope,
            center: SIMD2(
                blob.center.x / Double(columns) * 2 - 1, blob.center.y / Double(rows) * 2 - 1))
    }

    /// The roundness of `points` about the circle that fits them best (a least-squares fit of
    /// x² + y² + dx + ey + f = 0); 0 for under 6 points or none that fit.
    static func arcRoundness(_ points: [SIMD2<Double>]) -> Double {
        guard points.count >= 6 else { return 0 }
        // The normal equations of the fit, solved by Cramer's rule.
        var m = [[Double]](repeating: [0, 0, 0], count: 3)
        var v = [0.0, 0.0, 0.0]
        for p in points {
            let row = [p.x, p.y, 1.0]
            let target = -(p.x * p.x + p.y * p.y)
            for i in 0..<3 {
                for j in 0..<3 { m[i][j] += row[i] * row[j] }
                v[i] += row[i] * target
            }
        }
        func det(_ a: [[Double]]) -> Double {
            a[0][0] * (a[1][1] * a[2][2] - a[1][2] * a[2][1])
                - a[0][1] * (a[1][0] * a[2][2] - a[1][2] * a[2][0])
                + a[0][2] * (a[1][0] * a[2][1] - a[1][1] * a[2][0])
        }
        let whole = det(m)
        guard abs(whole) > 1e-12 else { return 0 }
        func solved(_ column: Int) -> Double {
            var a = m
            for i in 0..<3 { a[i][column] = v[i] }
            return det(a) / whole
        }
        let (d, e, f) = (solved(0), solved(1), solved(2))
        let center = SIMD2(-d / 2, -e / 2)
        let squared = (center.x * center.x + center.y * center.y) - f
        guard squared > 0 else { return 0 }
        let radius = squared.squareRoot()
        let residual = points.reduce(0.0) {
            let off = simd_length($1 - center) - radius
            return $0 + off * off
        }
        return max(1 - (residual / Double(points.count)).squareRoot() / radius, 0)
    }

    /// Each cell the mean of the 3 by 3 cells round it that lie in the frame.
    static func smoothed(_ light: [Float], _ columns: Int, _ rows: Int) -> [Float] {
        var out = light
        for y in 0..<rows {
            for x in 0..<columns {
                var sum: Float = 0
                var count: Float = 0
                for dy in -1...1 {
                    for dx in -1...1
                    where (0..<columns).contains(x + dx) && (0..<rows).contains(y + dy) {
                        sum += light[(y + dy) * columns + x + dx]
                        count += 1
                    }
                }
                out[y * columns + x] = sum / count
            }
        }
        return out
    }

    /// The rim and the inside read along each edge ray in the pixels themselves, unsmoothed
    /// (ADR 0346): the cells' edge places a ray's rim within a cell or two, too coarse for a
    /// razor rim, so each ray is walked a pixel at a time. Each reading is the median over the
    /// rays the frame doesn't clip, so a streak across a few of them doesn't move it.
    struct Rays {
        /// How wide the rim's fall is, from 80% to 20% of its own light (4 to 16 pixels of a
        /// frame 1080 high inside where the light reaches a tenth of the inside's), in pixels.
        var rim = Double.infinity
        /// The light just inside the edge (0.6 to 0.85 of the ray) over the center's (within
        /// 0.3).
        var insideSlope = 0.0

        init(luminance: [Float], width: Int, height: Int, center: SIMD2<Double>, edges: [Double?]) {
            var rims: [Double] = []
            var slopes: [Double] = []
            for (ray, edge) in edges.enumerated() {
                guard let edge, edge > 8 else { continue }
                let angle = 2 * Double.pi * Double(ray) / Double(Ball.angles)
                let way = SIMD2(cos(angle), sin(angle))
                // The light a pixel apart, from the center to past the cells' edge, each the mean
                // of `across` pixels square to the ray, along the rim, against the grain.
                let along = SIMD2(-way.y, way.x)
                let across = max(Int(7 * Double(height) / Ball.discHeight * 4), 3)
                var light: [Double] = []
                walk: for step in 0..<Int(edge * 1.4) {
                    var sum = 0.0
                    for side in 0..<across {
                        let at =
                            center + Double(step) * way
                            + Double(side - across / 2) * along
                        let (x, y) = (Int(at.x), Int(at.y))
                        guard (0..<width).contains(x), (0..<height).contains(y) else { break walk }
                        sum += Double(luminance[y * width + x])
                    }
                    light.append(sum / Double(across))
                }
                let end = Int(edge)
                guard light.count > end + 4 else { continue }
                func median(_ range: Range<Int>) -> Double {
                    let values = light[range].sorted()
                    return values.isEmpty ? 0 : values[values.count / 2]
                }
                let inside = median(Int(0.6 * edge)..<Int(0.85 * edge))
                let middle = median(0..<max(Int(0.3 * edge), 1))
                if middle > 0 { slopes.append(inside / middle) }
                let outside = median((light.count - 4)..<light.count)
                guard inside > outside else { continue }
                // From outside in, the first pixel over `share` of the way from outside to
                // `level`.
                func crossing(_ share: Double, of level: Double) -> Int? {
                    let aim = outside + share * (level - outside)
                    for index in stride(from: light.count - 3, to: Int(0.5 * edge), by: -1)
                    where light[index] >= aim {
                        return index
                    }
                    return nil
                }
                guard let reached = crossing(0.1, of: inside) else { continue }
                // The rim's own light, just inside where it reaches a tenth of the inside's: a
                // flock lit less toward its rim still cuts sharply there.
                let scale = Double(height) / Ball.discHeight
                let near = max(reached - Int((16 * scale).rounded()), 0)
                let rimLight = median(near..<max(reached - Int((4 * scale).rounded()), near + 1))
                guard rimLight > outside, let low = crossing(0.2, of: rimLight),
                    let high = crossing(0.8, of: rimLight)
                else { continue }
                rims.append(Double(max(low - high, 1)))
            }
            func median(_ values: [Double]) -> Double? {
                values.isEmpty ? nil : values.sorted()[values.count / 2]
            }
            rim = median(rims) ?? .infinity
            insideSlope = median(slopes) ?? 0
        }
    }

    /// The light by the distance from the blob's center, in its radii.
    struct Profile {
        static let bins = 150
        static let binWidth = 0.01
        var values: [Double]
        var counts: [Double]

        /// The mean light over `range` of radii, nil for none there.
        func level(_ range: ClosedRange<Double>) -> Double? {
            var sum = 0.0
            var n = 0.0
            for (bin, value) in values.enumerated() where counts[bin] > 0 {
                if range.contains((Double(bin) + 0.5) * Self.binWidth) {
                    sum += value
                    n += 1
                }
            }
            return n > 0 ? sum / n : nil
        }

        /// How far, in radii, the light takes to fall from 90% to 10% of the way from just
        /// inside the edge (0.8 to 0.9 radii) to outside it (1.3 to 1.5 radii), each crossing
        /// found from outside in, so the inside's own dips don't count as the edge; infinity
        /// where the light doesn't fall.
        var edgeWidth: Double {
            guard let inner = level(0.8...0.9), let outer = level(1.3...1.5), inner > outer else {
                return .infinity
            }
            func crossing(_ share: Double) -> Double? {
                let aim = outer + share * (inner - outer)
                let start = Int(0.5 / Self.binWidth)
                for bin in (start..<values.count).reversed()
                where counts[bin] > 0 && values[bin] >= aim {
                    return (Double(bin) + 0.5) * Self.binWidth
                }
                return nil
            }
            guard let high = crossing(0.9), let low = crossing(0.1) else { return .infinity }
            return max(low - high, Self.binWidth)
        }
    }

    /// The largest run of lit cells, seen from its center of light.
    struct Blob {
        var cells: Int
        /// Its share of the lit cells, and the dark share of the band round it.
        var share: Double
        var blackAround: Double
        /// Its center of light, in cells from the top left.
        var center: SIMD2<Double>
        /// Each ray's edge in cells from the center, nil for one the frame clips.
        var edges: [Double?]

        /// The distance of `x`, `y` from the center over its ray's edge, nil on a clipped ray.
        func rho(_ x: Double, _ y: Double) -> Double? {
            var angle = atan2(y, x)
            if angle < 0 { angle += 2 * .pi }
            let ray = Int((angle / (2 * .pi) * Double(Ball.angles)).rounded()) % Ball.angles
            guard let edge = edges[ray], edge > 0 else { return nil }
            return (x * x + y * y).squareRoot() / edge
        }
    }

    /// The smoothed cells.
    struct Grid {
        var columns: Int
        var rows: Int
        var light: [Float]

        func blob() -> Blob? {
            let sorted = light.sorted()
            let bright = sorted[
                min(Int(Double(sorted.count) * Ball.brightQuantile), sorted.count - 1)]
            let threshold = max(Ball.litShare * bright, Fog.blackLuminance)
            guard bright > threshold else { return nil }
            let lit = light.map { $0 > threshold }
            let run = largestRun(lit)
            guard !run.isEmpty else { return nil }
            var inBlob = [Bool](repeating: false, count: light.count)
            var weight = 0.0
            var center = SIMD2<Double>.zero
            for index in run {
                inBlob[index] = true
                let w = Double(light[index])
                weight += w
                center += w * SIMD2(Double(index % columns) + 0.5, Double(index / columns) + 0.5)
            }
            center /= weight
            var blob = Blob(
                cells: run.count, share: Double(run.count) / Double(lit.filter { $0 }.count),
                blackAround: 0, center: center,
                edges: (0..<Ball.angles).map { edge(ray: $0, from: center, inBlob) })
            var around = 0.0
            var dark = 0.0
            for y in 0..<rows {
                for x in 0..<columns {
                    guard
                        let rho = blob.rho(Double(x) + 0.5 - center.x, Double(y) + 0.5 - center.y),
                        Ball.around.contains(rho)
                    else { continue }
                    around += 1
                    if !lit[y * columns + x] { dark += 1 }
                }
            }
            blob.blackAround = around > 0 ? dark / around : 0
            return blob
        }

        /// The edge along `ray` from `center`: the last step in the blob before two cells out
        /// of it, nil where the frame's edge comes first.
        func edge(ray: Int, from center: SIMD2<Double>, _ inBlob: [Bool]) -> Double? {
            let angle = 2 * Double.pi * Double(ray) / Double(Ball.angles)
            let way = SIMD2(cos(angle), sin(angle))
            let step = 0.25
            var last = 0.0
            var outside = 0.0
            var d = 0.0
            while true {
                let at = center + d * way
                let (x, y) = (Int(at.x.rounded(.down)), Int(at.y.rounded(.down)))
                guard (0..<columns).contains(x), (0..<rows).contains(y) else { return nil }
                if inBlob[y * columns + x] {
                    last = d
                    outside = 0
                } else {
                    outside += step
                    if outside >= 2, last > 0 { return last + step }
                }
                d += step
            }
        }

        /// The cells of the largest 4-connected run of `lit` cells.
        func largestRun(_ lit: [Bool]) -> [Int] {
            var seen = [Bool](repeating: false, count: lit.count)
            var best: [Int] = []
            for start in lit.indices where lit[start] && !seen[start] {
                var run: [Int] = []
                var stack = [start]
                seen[start] = true
                while let index = stack.popLast() {
                    run.append(index)
                    let (x, y) = (index % columns, index / columns)
                    for (nx, ny) in [(x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)]
                    where (0..<columns).contains(nx) && (0..<rows).contains(ny) {
                        let next = ny * columns + nx
                        if lit[next] && !seen[next] {
                            seen[next] = true
                            stack.append(next)
                        }
                    }
                }
                if run.count > best.count { best = run }
            }
            return best
        }
    }
}
