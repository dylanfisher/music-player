import Choreography
import Foundation
import simd

extension FormVariety {
    /// A showing's rings as loops of their own (ADR 0535): each has a middle, a size, a tilt, an
    /// oval's proportion and maybe a gap, so they lie nested, linked, strung out or apart rather
    /// than stacked on one axis, and none is seen as a tube down it. A particle keeps to the loop
    /// its number gives it, and a share of them to none. Each loop sways about a line of its own,
    /// a snare turns one and the showing's answering loop turns the other way, and a kick opens
    /// one. A formation no showing drew (number 0) has none and keeps the stack.
    struct Loops: Equatable {
        /// How a showing's loops lie to each other.
        enum Kind: Int, CaseIterable { case nested, linked, strung, scattered }

        /// One loop, in the flock's space and in sphere radii.
        struct Loop: Equatable {
            var middle = SIMD3<Float>.zero
            var radius: Float = 1
            /// Its short half over its long one.
            var oval: Float = 1
            /// The way across its plane, and the way along its long half.
            var normal = SIMD3<Float>(0, 0, 1)
            var long = SIMD3<Float>(1, 0, 0)
            /// How wide it is broken open and where, in radians, 0 for a whole one.
            var gap: Float = 0
            var opens: Float = 0
            /// Half its thickness.
            var thick: Float = 0.03
            /// The way and how fast its particles run round it, -1 to 1.
            var stream: Float = 1
            /// How far it bends off an oval, in its plane and out of it, as shares of its radius.
            var bend = SIMD2<Float>.zero
            /// The line in its plane it sways about, how far, in radians, how fast, and from where.
            var pivot = SIMD3<Float>(1, 0, 0)
            var sway: Float = 0
            var rate: Float = 0
            var phase: Float = 0
        }

        var kind = Kind.nested
        var loops: [Loop] = []
        /// The share of the particles no loop holds.
        var free: Float = 0

        static let seed: UInt32 = 0x0535_10F5
        /// The most loops linked: more filled the body and read as a net.
        static let mostLinked = 4
        static let radii: ClosedRange<Float> = 0.25...1
        static let ovals: ClosedRange<Float> = 0.45...1
        static let gapChance: Float = 0.45
        static let gaps: ClosedRange<Float> = 0.6...2.8
        static let thicknesses: ClosedRange<Float> = 0.004...0.03
        /// How far a loop's strands part, as a share of its radius.
        static let strandsApart: Float = 0.45
        /// How far a strand's walk takes its whole ring, as a share of its radius (ADR 0575).
        static let walks: Float = 0.45
        /// How firm the loops are held on calm music, as `Ambience.Frame.formationPull` takes it:
        /// a calm frame's rings are pulled too little to stand.
        static let firm: Float = 0.8
        static let frees: ClosedRange<Float> = 0.06...0.22
        /// The farthest a loop reaches from the body's middle: past it the bound pulls it flat.
        static let farthest: Float = 1.1

        /// The loops of the showing of number `seed`, `count` of them or fewer.
        static func drawn(seed: Float, count: Int) -> Loops {
            guard seed > 0 else { return Loops() }
            var random = SeededRandom(seed: UInt32(seed * 16_777_216) ^ Self.seed)
            func within(_ range: ClosedRange<Float>) -> Float {
                range.lowerBound + random.next() * (range.upperBound - range.lowerBound)
            }
            func way() -> SIMD3<Float> { FormBody.unit(random.next(), random.next()) }
            /// `way` square to `to`.
            func square(_ way: SIMD3<Float>, to: SIMD3<Float>) -> SIMD3<Float> {
                let across = way - simd_dot(way, to) * to
                return simd_length(across) > 1e-3 ? simd_normalize(across) : FormBody.square(to: to)
            }
            var drawn = Loops()
            drawn.kind = Kind.allCases[min(Int(random.next() * 4), 3)]
            drawn.free = within(frees)
            let count = drawn.kind == .linked ? min(count, mostLinked) : count
            var last = Loop()
            let line = way()
            var nested = within(0.85...1)
            for index in 0..<count {
                var loop = Loop()
                loop.normal = way()
                switch drawn.kind {
                case .nested:
                    // Each inside the last, turned off it, about middles of their own.
                    loop.radius = nested
                    nested *= within(0.55...0.85)
                    loop.middle = index == 0 ? .zero : last.middle + 0.15 * loop.radius * way()
                case .linked:
                    // On the last one's edge, its plane across the last one's, so each passes
                    // through the other.
                    loop.radius = within(0.3...0.75)
                    guard index > 0 else { break }
                    let round = within(0...(2 * .pi))
                    let third = simd_cross(last.normal, last.long)
                    let edge = cos(round) * last.long + sin(round) * third
                    loop.middle = last.middle + last.radius * within(0.75...1.05) * edge
                    let lean = within(-0.7...0.7)
                    loop.normal =
                        cos(lean) * simd_cross(last.normal, edge) + sin(lean) * last.normal
                case .strung:
                    // Along a line, unevenly, each leaning its own way off it.
                    loop.radius = within(0.25...0.85)
                    let along = (Float(index) + within(-0.35...0.35)) / Float(max(count - 1, 1))
                    loop.middle = (1.7 * along - 0.85) * line + 0.25 * way()
                    loop.normal = simd_normalize(line + 0.75 * way())
                case .scattered:
                    loop.radius =
                        radii.lowerBound * pow(radii.upperBound / radii.lowerBound, random.next())
                    loop.middle = (1 - 0.6 * loop.radius) * within(0...1) * way()
                }
                loop.long = square(way(), to: loop.normal)
                loop.oval = within(ovals)
                let (broken, gap) = (random.next() < gapChance, within(gaps))
                loop.gap = broken ? gap : 0
                loop.opens = within(0...(2 * .pi))
                loop.thick = within(thicknesses)
                loop.stream = (random.next() < 0.5 ? -1 : 1) * within(0.3...1)
                loop.bend = SIMD2(within(0...0.16), within(0...0.3))
                loop.pivot = square(way(), to: loop.normal)
                loop.sway = within(drawn.kind == .linked ? 0.1...0.35 : 0.2...0.8)
                loop.rate = within(0.08...0.3)
                loop.phase = within(0...(2 * .pi))
                last = loop
                drawn.loops.append(loop)
            }
            drawn.settle()
            return drawn
        }

        /// Brings linked loops back over the body's middle and all of them inside its bound.
        private mutating func settle() {
            if kind == .linked {
                let middle = loops.reduce(.zero) { $0 + $1.middle } / Float(max(loops.count, 1))
                for index in loops.indices { loops[index].middle -= 0.8 * middle }
            }
            let reach = loops.map { simd_length($0.middle) + $0.radius }.max() ?? 1
            let scale = min(Self.farthest / reach, 1)
            for index in loops.indices {
                loops[index].middle *= scale
                loops[index].radius *= scale
            }
        }

        /// The five lanes of each of the shader's loops, `turned` by the hits and by the clock,
        /// with a composition's uneven `rings` taking them `share` of the way: its strengths
        /// share out the particles, so a ring let go gives its own to the others, and its breaks
        /// open them.
        func lanes(
            clock: Float, turned: [Float], even: [SIMD4<Float>], lopsided: Lopsided, share: Float
        ) -> [SIMD4<Float>] {
            var lanes = [SIMD4<Float>](repeating: .zero, count: FormVariety.ringCount * 5)
            let rings = lopsided.rings(even, by: share)
            let weights = loops.indices.map { index -> Float in
                let strength = max(rings[index].y - FormVariety.ringGone, 0)
                // By the square of its radius, or a small loop's crowd fills its opening.
                let radius = loops[index].radius
                return strength * radius * radius * (0.5 + 0.5 * loops[index].oval)
            }
            let whole = max(weights.reduce(0, +), 1e-6)
            var before: Float = 0
            for (index, loop) in loops.enumerated() {
                before += weights[index] / whole * (1 - free)
                let angle =
                    loop.sway * sin(loop.rate * clock + loop.phase) + turned[index]
                let turn = simd_quatf(angle: angle, axis: loop.pivot)
                let (long, normal) = (turn.act(loop.long), turn.act(loop.normal))
                // A composition's loops differ more in size and stand off their places.
                let radius = loop.radius * (1 + 0.8 * share * lopsided.rings[index].x)
                let aside = share * 0.3 * lopsided.slide * loop.pivot
                let at = index * 5
                lanes[at] = SIMD4(loop.middle + aside, radius)
                lanes[at + 1] = SIMD4(long, before)
                lanes[at + 2] = SIMD4(normal, loop.oval)
                lanes[at + 3] = SIMD4(
                    max(loop.gap, share * lopsided.rings[index].w), loop.opens, loop.thick,
                    loop.stream)
                lanes[at + 4] = SIMD4(
                    loop.bend.x, loop.bend.y, loop.phase, rings[index].y)
            }
            return lanes
        }

        static let source = """
            // A step's pull of a showing's loops (`FormVariety.Loops`) on the particle numbered
            // `number` at `p` off the body's middle and moving at `v`, at the rings' pull `f`: to
            // its own loop's bent oval, inside whose thickness nothing pulls, and round it. In a
            // gap the pull lets go and the particles slide out to the ends.
            static float3 formVarietyLoops(float3 p, float3 v, float number, float f,
                                           constant FlockUniforms &u,
                                           constant FormVarietyUniforms &variety) {
                float pick = fract(number * 613.7);
                uint loop = 0u;
                while (loop < \(FormVariety.ringCount)u
                       && pick >= variety.loops[5u * loop + 1u].w) {
                    loop++;
                }
                if (loop == \(FormVariety.ringCount)u) return float3(0.0);
                float4 middle = variety.loops[5u * loop];
                float3 major = variety.loops[5u * loop + 1u].xyz;
                float4 across = variety.loops[5u * loop + 2u];
                float4 broken = variety.loops[5u * loop + 3u];
                float4 bend = variety.loops[5u * loop + 4u];
                float2 hit = variety.hits[loop].xy;
                // A loop is a few strands, each off the loop's own size and leaned across the
                // others, so they part and cross round it.
                uint strand = uint(fract(number * 2749.0) * (3.0 + 4.0 * fract(bend.z)));
                uint key = 31u * strand + 7u * loop + uint(variety.lever.w * 16777216.0);
                float3 apart = strand == 0u ? float3(0.0)
                    : float3(random01(key), random01(key + 1u), random01(key + 2u)) - 0.5;
                // Its walk takes it to another size, height and lean (ADR 0575).
                StrandWalk walk = {float3(0.0), float3(0.0), 0.0};
                if (u.strandWalk[2].x > 0.0) walk = strandWalked(key, u);
                apart += walk.at;
                float R = u.bounds.x;
                float3 third = cross(across.xyz, major);
                float t = u.motion.w;
                // Ring Spread stands the loops farther apart.
                float3 off = p / R - middle.xyz * (1.0 + 0.4 * u.lines.y);
                // And its whole ring to another place, in its plane and off it.
                float3x3 plane = float3x3(major, third, across.xyz);
                off -= \(walks) * middle.w * (plane * walk.at);
                float2 radii = middle.w * float2(1.0, across.w) * (1.0 + 0.3 * hit.x)
                    * (1.0 + \(strandsApart) * apart.x);
                float2 flat = float2(dot(off, major), dot(off, third));
                float2 q = flat / radii;
                // The way out, by the showing's shape: a circle's, or a soft square's.
                float2 q2 = q * q;
                float round2 = max(q2.x + q2.y, 1e-6);
                float2 way = q * rsqrt(round2);
                float reach = 1.0;
                if (variety.shape.x > 0.5) {
                    float2 w4 = way * way * way * way;
                    reach = 1.0 / sqrt(sqrt(sqrt(dot(w4, w4))));
                }
                // Two and three bends round it, drifting, so it is no drawn oval.
                float2 two = float2(way.x * way.x - way.y * way.y, 2.0 * way.x * way.y);
                float2 three = float2(two.x * way.x - two.y * way.y, two.x * way.y + two.y * way.x);
                float2 a = float2(cos(bend.z + 0.23 * t), sin(bend.z + 0.23 * t));
                float2 b = float2(cos(2.0 * bend.z - 0.17 * t), sin(2.0 * bend.z - 0.17 * t));
                float swell = bend.x * (dot(two, b) + 0.8 * dot(three, a));
                float lift = bend.y * middle.w * (dot(two, a) + 0.5 * dot(three, b));
                float leaned = 6.2831853 * apart.z + 0.11 * t;
                lift += \(strandsApart) * middle.w
                    * (0.5 * apart.y + 0.4 * dot(way, float2(cos(leaned), sin(leaned)))
                       * float(strand > 0u));
                float2 on = way * radii * reach * (1.0 + swell);
                float3 from = (flat.x - on.x) * major + (flat.y - on.y) * third
                    + (dot(off, across.xyz) - lift) * across.xyz;
                float away = length(from);
                // Thick and thin along it, each particle to a depth of its own.
                float uneven = 0.6 + 0.4 * dot(three, b) + 0.6 * dot(two, a);
                float own = fract(number * 4001.0);
                float band = broken.z * max(uneven, 0.15) * (0.3 + 0.7 * own)
                    * (1.0 + 0.8 * u.oneBody.y);
                float kept = 1.0;
                float slide = 0.0;
                float3 tangent = normalize(-way.y * radii.x * major + way.x * radii.y * third);
                if (broken.x > 0.0) {
                    float2 open = float2(cos(broken.y), sin(broken.y));
                    float side = way.x * open.y - way.y * open.x;
                    float round = acos(clamp(dot(way, open), -1.0, 1.0));
                    kept = smoothstep(0.5 * broken.x - 0.15, 0.5 * broken.x + 0.05, round);
                    slide = (side > 0.0 ? -1.0 : 1.0) * (1.0 - kept);
                }
                if (variety.shape.x > 2.5) {
                    float s = fract(atan2(way.y, way.x) * variety.shape.w / 6.2831853);
                    kept *= mix(0.15, 1.0, smoothstep(0.08, 0.2, min(s, 1.0 - s)));
                }
                float k = f * u.formMeasures.z * min(bend.w, 1.5);
                float3 pull = -k * mix(0.12, 1.0, kept) * from
                    * (max(away - band, 0.0) / max(away, 1e-5));
                // Round it at a pace of its own, and settled across it.
                float whole = broken.x > 0.0 ? 0.25 : 1.0;
                float pace = u.motion.y / max(R, 1e-3) * (0.25 + 0.5 * u.oneBody.y);
                float3 w = v / R;
                float run = dot(w, tangent);
                float near = 1.0 / (1.0 + 60.0 * away * away);
                pull += near * 2.0 * (whole * broken.w * pace - run) * tangent
                    + slide * \(Lopsided.slip) * tangent;
                pull -= near * 3.0 * (w - run * tangent);
                // And firmer while the line leads, or a calm flock loses its rings.
                float carries = max(walk.glides, u.strandWalk[2].z);
                if (carries > 0.0) {
                    float3 past = w - \(walks) * middle.w * (plane * walk.rate);
                    past -= dot(past, tangent) * tangent;
                    pull += min(f * 0.1, 1.0) * carries
                        * strandCarried(from, past, u.motion.y / R, u);
                }
                return R * pull;
            }

            """
    }
}
