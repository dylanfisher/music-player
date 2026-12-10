import Analysis
import simd

/// Chain lightning (ADR 0258): on a drop's burst or a big accent, a few jagged arcs jump from
/// orb to orb, always to the nearest one not yet struck, for a third of a second, and then
/// rest for seconds. The tone pass draws them as the distance to short segments, only while
/// one shows, so at weight 0, or between strikes, it costs one test of a uniform. Values in,
/// values out: the arcs' points in target pixels are packed for the shader in `packed`.
struct ChainLightning {
    /// The arcs at most, and the points of each, a polyline of `points - 1` segments.
    static let arcs = 3
    static let points = 9
    /// Where the packed values start: x the arcs, y the width in pixels, z the light, then the
    /// color, then each arc's box, then the points.
    static let colorAt = 1
    static let boxAt = 2
    static let pointAt = boxAt + arcs
    static let packedCount = pointAt + arcs * points
    /// A burst this large, a drop's, strikes; so does an accent this strong with a pulse this
    /// sharp, by the weight's chance.
    static let bigBurst: Float = 1.3
    static let bigAccent: Float = 0.85
    static let sharpPulse: Float = 0.6
    /// Seconds from the trigger to the strike, so the burst leads; how long it lasts, and how
    /// often its arcs jump to a new shape.
    static let delay: Float = 0.12
    static let duration: Float = 0.32
    static let rejagSeconds: Float = 0.06
    /// The least seconds between strikes after a drop's and after an accent's.
    static let restAfterDrop: Float = 3
    static let restAfterAccent: Float = 6
    /// The arc's width in pixels on a 1080-pixel-high target, and its light at weight 1.
    static let width: Float = 1.6
    static let light: Float = 9
    /// How far a segment's ends are offset sideways, as a share of its length, at the first
    /// halving; each halving after it takes half as much.
    static let jag: Float = 0.2

    /// The shader's input: a float4 each, see `colorAt`, `boxAt` and `pointAt`.
    private(set) var packed = [SIMD4<Float>](repeating: .zero, count: packedCount)
    /// Whether an arc is showing.
    var isDrawn: Bool { packed[0].x > 0 }
    private var random = SeededRandom(seed: 0x5EED)
    private var wait: Float?
    private var age: Float?
    private var sinceStrike = Float.infinity
    private var sinceRejag: Float = 0
    private var isDrop = false
    private var wasSharp = false

    /// Steps `dt` seconds with the director's `burst` size and the `accent` and its `pulse`
    /// the analysis heard, `weight` the panel's, and the orbs' places on a target `height`
    /// pixels high, arcs lit in `color`.
    mutating func step(
        dt: Float, weight: Float, burst: Float, accent: Float, pulse: Float,
        orbs: [Orb], height: Float, color: SIMD3<Float>
    ) {
        guard weight > 0 else {
            if wait != nil || age != nil || isDrawn { reset() }
            return
        }
        sinceStrike += dt
        if wait == nil, age == nil {
            let drop = burst >= Self.bigBurst && sinceStrike >= Self.restAfterDrop
            // The weight's chance is drawn once for each accent, as it begins.
            let sharp = accent >= Self.bigAccent && pulse >= Self.sharpPulse
            let begins = sharp && !wasSharp
            wasSharp = sharp
            let big = begins && sinceStrike >= Self.restAfterAccent && random.next() < weight
            if drop || big {
                wait = Self.delay
                isDrop = drop
            }
        }
        if let left = wait {
            if left - dt > 0 {
                wait = left - dt
            } else {
                wait = nil
                age = 0
                sinceStrike = 0
                sinceRejag = Self.rejagSeconds
            }
        }
        guard var age = age else { return }
        age += dt
        guard age < Self.duration else {
            reset()
            return
        }
        self.age = age
        sinceRejag += dt
        guard sinceRejag >= Self.rejagSeconds || !isDrawn else {
            packed[0].z = brightness(weight: weight, age: age)
            return
        }
        sinceRejag = 0
        strike(orbs: orbs.map(\.screen), height: height, color: color, weight: weight, age: age)
    }

    /// The arcs' light at `age`: a drop's strike is brighter than an accent's.
    private func brightness(weight: Float, age: Float) -> Float {
        Self.light * weight * (isDrop ? 1 : 0.7) * Self.fade(age)
    }

    /// The light's share left at `age` seconds: out fast, so it reads as a flash.
    static func fade(_ age: Float) -> Float {
        let left = 1 - age / duration
        return left * left
    }

    private mutating func reset() {
        wait = nil
        age = nil
        for index in packed.indices { packed[index] = .zero }
    }

    /// Lays the arcs from the largest orb to the nearest unstruck ones.
    private mutating func strike(
        orbs: [SIMD4<Float>], height: Float, color: SIMD3<Float>, weight: Float, age: Float
    ) {
        let shown = orbs.indices.filter { orbs[$0].z > 0 }
        guard shown.count >= 2, var at = shown.max(by: { orbs[$0].z < orbs[$1].z }) else {
            reset()
            return
        }
        var struck: Set<Int> = [at]
        let width = Self.width * height / 1080
        var count = 0
        while count < Self.arcs {
            let candidates = shown.filter { !struck.contains($0) }
            let from = SIMD2(orbs[at].x, orbs[at].y)
            guard
                let next = candidates.min(by: {
                    simd_distance(from, SIMD2(orbs[$0].x, orbs[$0].y))
                        < simd_distance(from, SIMD2(orbs[$1].x, orbs[$1].y))
                })
            else { break }
            let to = SIMD2(orbs[next].x, orbs[next].y)
            let line = jagged(from, to)
            var low = line[0]
            var high = line[0]
            for (index, point) in line.enumerated() {
                packed[Self.pointAt + count * Self.points + index] = SIMD4(point.x, point.y, 0, 0)
                low = simd_min(low, point)
                high = simd_max(high, point)
            }
            let pad = SIMD2(repeating: width * 10)
            packed[Self.boxAt + count] = SIMD4(lowHalf: low - pad, highHalf: high + pad)
            struck.insert(next)
            at = next
            count += 1
        }
        for index in count..<Self.arcs { packed[Self.boxAt + index] = .zero }
        packed[0] = SIMD4(Float(count), width, brightness(weight: weight, age: age), 0)
        packed[Self.colorAt] = SIMD4(color, 0)
        if count == 0 { reset() }
    }

    /// A line from `from` to `to` broken three times at its middle, each point offset sideways
    /// by a random share of the segment's length, the shares halving: `points` points.
    private mutating func jagged(_ from: SIMD2<Float>, _ to: SIMD2<Float>) -> [SIMD2<Float>] {
        var line = [from, to]
        var spread = Self.jag
        while line.count < Self.points {
            var next: [SIMD2<Float>] = []
            for index in 0..<(line.count - 1) {
                let a = line[index]
                let b = line[index + 1]
                let along = b - a
                let length = simd_length(along)
                let side = length > 1e-4 ? SIMD2(-along.y, along.x) / length : .zero
                let middle = (a + b) / 2 + side * (length * spread * (2 * random.next() - 1))
                next += [a, middle]
            }
            next.append(to)
            line = next
            spread /= 2
        }
        return line
    }

    /// The tone pass's lightning, from the distance of a pixel to each arc's segments.
    static let shader = """
        constant uint boltArcs = \(arcs);
        constant uint boltPoints = \(points);
        constant uint boltPointAt = \(pointAt);

        static float segmentDistance(float2 p, float2 a, float2 b) {
            float2 along = b - a;
            float t = saturate(dot(p - a, along) / max(dot(along, along), 1e-4));
            return length(p - (a + along * t));
        }

        // The light the arcs add at `pixel`: a bright thin core and a wider glow, in the arcs'
        // color; arcs whose padded box the pixel is outside of cost one test each.
        static float3 boltLight(float2 pixel, constant float4 *bolt) {
            float width = bolt[0].y;
            float nearest = 1e9;
            for (uint arc = 0; arc < uint(bolt[0].x); arc++) {
                float4 box = bolt[\(boxAt) + arc];
                if (pixel.x < box.x || pixel.y < box.y || pixel.x > box.z || pixel.y > box.w) {
                    continue;
                }
                for (uint index = 0; index + 1 < boltPoints; index++) {
                    float2 a = bolt[boltPointAt + arc * boltPoints + index].xy;
                    float2 b = bolt[boltPointAt + arc * boltPoints + index + 1].xy;
                    nearest = min(nearest, segmentDistance(pixel, a, b));
                }
            }
            float core = exp(-nearest * nearest / (width * width));
            float glow = 0.25 * exp(-nearest / (width * 4.0));
            return (mix(float3(1.0), bolt[\(colorAt)].rgb, 0.5)) * (bolt[0].z * (core + glow));
        }
        """
}
