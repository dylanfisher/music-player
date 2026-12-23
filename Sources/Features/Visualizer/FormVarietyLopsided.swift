import Choreography
import Foundation

extension FormVariety {
    /// The rings and the lattice in a composition (`Ikebana`, ADR 0528), uneven in
    /// their own terms: few rings, one of them broken open and some of the stack slid aside or
    /// let go, and a lattice with its bars missing toward one side. The showing draws it
    /// from its own number, the composition's share takes the rings and the lattice to it, and
    /// at a share of 0 every lane is 0 and the pass is as it was.
    struct Lopsided: Equatable {
        /// Per ring: x its offset, y its strength, z half its thickness, as `Draw.rings`, and w
        /// how wide it is broken open, in radians, 0 for a whole one.
        var rings = [SIMD4<Float>](repeating: SIMD4(0, 1, 0, 0), count: FormVariety.ringCount)
        /// The way round the axis the first ring opens, in radians.
        var opens: Float = 0
        /// How far a level of the rings' stack slides aside at most, in spacings.
        var slide: Float = 0
        /// The least a level of the stack keeps of its pull.
        var level: Float = 1
        /// The way in the formations' frame the lattice's bars go missing toward.
        var way = SIMD3<Float>(1, 0, 0)

        /// The chance a ring is kept, and that a kept one past the broken one is chipped too.
        static let keepChance: Float = 0.5
        static let chipChance: Float = 0.4
        static let offset: Float = 0.5
        static let strengths: ClosedRange<Float> = 0.5...2.2
        /// How wide the broken ring is open and a chipped one, in radians.
        static let breaks: ClosedRange<Float> = 1.4...3.6
        static let chips: ClosedRange<Float> = 0.3...1
        static let slides: ClosedRange<Float> = 0.2...0.9
        static let levels: ClosedRange<Float> = 0.1...0.5
        /// How firmly the lattice's bars go missing across the body.
        static let missing: Float = 1
        /// How hard the particles of a missing piece slide along its bar to the kept side, in
        /// units a second squared: a bar let go alone keeps its particles on calm music.
        static let slip: Float = 3
        /// The draw's own stream, apart from the showing's others.
        static let seed: UInt32 = 0x0525_10B5

        static func drawn(seed: Float) -> Lopsided {
            var random = SeededRandom(seed: UInt32(seed * 16_777_216) ^ Self.seed)
            func within(_ range: ClosedRange<Float>) -> Float {
                range.lowerBound + random.next() * (range.upperBound - range.lowerBound)
            }
            var drawn = Lopsided()
            // One of the inner four is always kept, and is the broken one.
            let broken = min(Int(random.next() * 4), 3)
            for ring in 0..<FormVariety.ringCount {
                let kept = random.next() < keepChance || ring == broken
                let (offset, strength) = (within(-Self.offset...Self.offset), within(strengths))
                let thickness = within(FormVariety.ringThickness)
                let (chipped, chip, wide) = (
                    random.next() < chipChance, within(chips), within(breaks)
                )
                drawn.rings[ring] = SIMD4(
                    offset, kept ? strength : FormVariety.ringGone, thickness,
                    ring == broken ? wide : chipped ? chip : 0)
            }
            drawn.opens = within(0...(2 * .pi))
            drawn.slide = within(slides)
            drawn.level = within(levels)
            let (turn, height) = (within(0...(2 * .pi)), within(-1...1))
            let across = (1 - height * height).squareRoot()
            drawn.way = SIMD3(across * cos(turn), across * sin(turn), height)
            return drawn
        }

        /// The showing's `even` rings taken `share` of the way to these.
        func rings(_ even: [SIMD4<Float>], by share: Float) -> [SIMD4<Float>] {
            guard share > 0 else { return even }
            return zip(even, rings).map { $0 + ($1 - $0) * share }
        }

        /// The shader's lanes at `share`: the slide, the way the rings open, the least a level
        /// keeps, and the share; the lattice's way and how far its bars go missing. All 0 at 0.
        func lanes(_ share: Float) -> [SIMD4<Float>] {
            guard share > 0 else { return [.zero, .zero] }
            return [SIMD4(share, slide, opens, level), SIMD4(way, Self.missing * share)]
        }

        static let source = """
            // A composition's rings (`FormVariety.Lopsided`): the level of the stack at `cellX`
            // slid aside its own way, `off` a particle's place from the level's middle. Returns
            // what the level keeps of its pull.
            static float formVarietyLopsided(thread float2 &off, float cellX, float spacing,
                                             constant FormVarietyUniforms &v) {
                float4 lop = v.lopsided[0];
                uint key = uint(int(cellX) * 73856093) ^ uint(v.lever.w * 16777216.0);
                float way = 6.2831853 * random01(key + 5u);
                off -= lop.x * lop.y * spacing * random01(key + 6u) * float2(cos(way), sin(way));
                float keeps = random01(key + 7u) < 0.5 ? lop.w : 1.0;
                return mix(1.0, keeps, lop.x);
            }

            // What the ring `index` keeps of its pull at the way `out` from its middle, `wide`
            // open, in radians, each ring to a side of its own.
            static float formVarietyOpen(float2 out, float wide, float index,
                                         constant FormVarietyUniforms &v) {
                float way = v.lopsided[0].z + 2.4 * index;
                float off = acos(clamp(dot(out, float2(cos(way), sin(way))), -1.0, 1.0));
                float held = smoothstep(0.5 * wide, 0.5 * wide + 0.25, off);
                return mix(\(FormVariety.ringGone), 1.0, held);
            }

            // What a piece of the lattice's bar numbered `key` along `along` keeps of its pull at
            // `local`, x, and how hard its particles slide out along the bar, y, signed: the
            // farther toward the composition's way, the more of the pieces are gone.
            static float2 formVarietyMissing(float3 local, float3 along, float size, uint key,
                                             constant FormVarietyUniforms &v) {
                float4 lop = v.lopsided[1];
                float piece = floor(dot(local, along) / (1.5 * size));
                float side = dot(local, lop.xyz) / \(FlockSpace.sphereRadius);
                float number = random01(key ^ uint(int(piece) * 19349663 + 11));
                float gone = number < smoothstep(-0.5, 0.3, side) ? lop.w : 0.0;
                float down = dot(along, lop.xyz) > 0.0 ? -1.0 : 1.0;
                return float2(mix(1.0, \(FormVariety.ringGone), gone), \(slip) * gone * down);
            }
            """
    }
}
