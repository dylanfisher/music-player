import Choreography
import simd

/// The puffs a voice's syllables let go (ADR 0609, `VoicePuffs`), in the leading line's pass
/// (`LeadPartShaders`), as forces (rule 17). Nothing is made: a puff is a small, uneven stretch of
/// moving air that starts at the end of the part, takes a few of the particles there with it, by
/// their own numbers, and widens as it goes. Some lumps go slower than others, so it draws out into a
/// trail behind itself. Once it lets go they drift home.
enum VoicePuffShaders {
    /// Where its lanes start in the pass's: how many there are and whether the part itself moves; then
    /// three a puff: where it left and how wide it is; its way and how far it has gone; its seed with how
    /// hard it holds as the fraction, its speed, how fast it widens and its share.
    static let first = 4 + LeadPart.places
    /// The share of the flock a puff may ever take, by number: the rest keeps the part's strands as they
    /// are and meets the grid's edge as ever.
    static let loose: Float = 0.35
    /// How firmly the air has a particle in a step, whatever the step's length: the steer brings a
    /// particle's speed back under its top one each step, so a hold a second would seldom win. And how
    /// fast the air curls, of its own speed.
    static let grip: Float = 2.5
    static let curl: Float = 0.35
    /// How fast what no puff has any more drifts home from past the grid's edge, body radii a second.
    static let homeward: ClosedRange<Float> = 0.1...0.8
    /// How much slower the slowest lumps go, which draws the trail out; how fast what strays from its
    /// lump is drawn back, a second, and how far it may stray, in radii.
    static let lags: Float = 0.3
    static let keeps: Float = 3
    static let strays: Float = 0.6
    /// Where along the part a puff leaves, of its length, with the part out; and in body radii off its
    /// root with it home, which is the body's edge.
    static let tip: Float = 0.6
    static let edge: Float = 0.4
    /// How far from the bound's middle one may start: past it the strands are too thin to feed it.
    static let furthest: Float = 1.2
    /// How far its way leans to the open side of the frame, by how far off the middle it starts, and
    /// the least of its way that goes off the body.
    static let leans: Float = 0.7
    static let leaves: Float = 0.4
    /// How far past the grid's edge the guard lets them go, in body radii.
    static let room: Float = 1.2
    /// What its light is multiplied by, whole, and how far off it has it, in body radii.
    static let lit: Float = 2
    static let litFrom: ClosedRange<Float> = 0.15...0.5

    /// Which particles the puffs may take. After the larger world's membership in the source, and
    /// before the steer.
    static let membership = """
        // Whether a puff may take `identity`, which the puffs' pass then keeps in at an edge of its own
        // (`puffsDrift`) in place of the guard: in the guard, the wider edge moved the compiler's
        // rounding in the leaner kernels. None the larger world may have.
        static bool puffHolds(uint identity, constant FlockUniforms &u) {
            return u.voiceLit[0].w > 0.0 && random01(identity * 61u + 3406u) < \(loose)
                && !(u.world.x > 0.0 && worldRoams(identity, u));
        }

        """

    static let source = """
        // A step of the puffs on particle `identity`, whose lanes start at `puffs`: how far one has
        // it, 0 to 1, or it is on its way home from one; and how far its light is the puff's.
        static float2 puffsDrift(thread float3 &place, thread float3 &v, float number,
                                 uint identity, constant FlockUniforms &u, constant float4 *puffs) {
            float dt = u.motion.x;
            uint count = uint(puffs[0].x);
            if (dt <= 0.0 || !puffHolds(identity, u)) return 0.0;
            float reach = max(u.reach.x, 1e-3);
            float3 q = (canvasIn(place, u) - canvasIn(u.thrown.xyz, u)) / reach;
            float3 now = canvasIn(v, u) / reach;
            float3 change = float3(0.0);
            float taken = 0.0;
            float lit = 0.0;
            for (uint i = 0u; i < count; i++) {
                constant float4 *puff = puffs + 1u + 3u * i;
                float3 from = q - puff[0].xyz;
                float radius = puff[0].w;
                float3 way = puff[1].xyz;
                float gone = puff[1].w;
                float along = dot(from, way);
                float3 aside = from - along * way;
                if (along > gone + 2.0 * radius || dot(aside, aside) > 4.0 * radius * radius) continue;
                float hold = fract(puff[2].x);
                float share = puff[2].w;
                float speed = puff[2].y;
                float widens = puff[2].z;
                uint number = uint(puff[2].x);
                if (random01(identity * 61u + number * 7919u + 3401u) > share) continue;
                float seed = float(number % 1024u) * 0.37;
                // It goes in lumps, each at its own pace, the slower ones the trail. Inside a lump all go
                // alike, so what it took keeps its texture.
                float lump = organicWave(2.6 * from / radius, 0.0, seed);
                float own = random01(identity * 61u + 3402u);
                float pace = 1.0 - \(lags) * saturate(0.4 + 0.3 * lump + 0.8 * (own - 0.5));
                float off = along - gone * pace;
                off -= clamp(off, -\(strays) * radius, \(strays) * radius);
                float wide = dot(aside, aside) / (radius * radius * (0.8 + 0.35 * lump + 0.3 * own));
                float inside = exp(-wide * wide - 4.0 * off * off / (radius * radius));
                float3 air = (speed * pace - \(keeps) * off) * way + widens / radius * aside
                    + \(curl) * speed * organicWave3(3.5 * from + seed, 0.8 * u.motion.w);
                float take = (1.0 - exp(-\(grip) * hold * inside)) * (1.0 - taken);
                change += take * (air - now);
                taken = max(taken, take);
                lit = max(lit, take * smoothstep(\(litFrom.lowerBound), \(litFrom.upperBound), along));
            }
            // What none has out past the grid's edge drifts home, each in its own time, so a puff's trail
            // hangs and thins out; the part doesn't draw it out again.
            float3 out = canvasIn(place, u);
            float far = length(out);
            float over = (far - gridEdge * u.grid.z) / reach;
            // Not one an escaping strand has out there (`strandFrees`).
            bool freed = strandFrees(canvasIn(place, u) - u.thrown.xyz, number, u);
            float home = freed ? 0.0 : smoothstep(0.0, 0.15, over) * (1.0 - taken);
            if (home > 0.0) {
                out /= far;
                float back = -mix(\(homeward.lowerBound), \(homeward.upperBound),
                                  random01(identity * 61u + 3404u));
                change += (1.0 - exp(-\(grip) * home)) * (back * out - now);
            }
            change = canvasOut(reach * change, u);
            v += change;
            place += change * (dt - u.dense.z);
            // The guard's own stop (`stopAtTheGuard`), at the edge that opened for them.
            out = canvasIn(place, u);
            far = length(out);
            float edge = gridEdge * u.grid.z + u.voiceLit[0].w;
            if (far > edge && !freed) {
                out /= far;
                place = canvasOut(out * edge, u);
                v -= max(dot(v, out), 0.0) * out;
            }
            return float2(max(taken, home), lit);
        }

        // What the light at `place` gains by `lit` with a puff off the part, where the rest is dimmed
        // (`voiceLight`): it loses it as it thins.
        static float puffLift(float3 place, float lit, constant FlockUniforms &u) {
            float there = voiceLight(float3(1.0), place, u).x;
            return mix(1.0, max(\(lit) / there, 1.0), lit);
        }

        """

    /// Where each puff left and which way it goes, which it keeps while the part and the camera move
    /// on.
    struct View {
        /// How far out the part's particles have come, 0 to 1, which take a while after its hold.
        private var grown: Float = 0
        static let growSeconds: Float = 1
        private var left: [UInt32: (start: SIMD3<Float>, way: SIMD3<Float>)] = [:]

        /// The lanes of `puffs`, off the part `frame` that leaves the body at `root` along `way`, its
        /// pitch lifting it by `rise`, all in the world's axes and body radii. `open` says which way
        /// the frame is open from a place, the longer the further off its middle.
        mutating func lanes(
            _ puffs: [VoicePuffs.Puff], of frame: LeadPart.Frame, root: SIMD3<Float>,
            way: SIMD3<Float>, rise: SIMD3<Float>, dt: Float,
            open: (SIMD3<Float>) -> SIMD3<Float>
        ) -> [SIMD4<Float>] {
            let out = min(max(frame.hold, 0), 1)
            grown = out < grown ? out : grown + (out - grown) * SongCues.share(dt, Self.growSeconds)
            left = left.filter { kept in puffs.contains { $0.number == kept.key } }
            var lanes = [
                SIMD4<Float>(Float(puffs.count), LeadPartShaders.moves(frame) ? 1 : 0, 0, 0)
            ]
            for puff in puffs {
                let from: (start: SIMD3<Float>, way: SIMD3<Float>)
                if let known = left[puff.number] {
                    from = known
                } else {
                    let along = edge + (max(tip * frame.length, edge) - edge) * grown
                    // As the strands bend there (`LeadPartShaders.leadLed`).
                    let bend = LeadPartShaders.lift * frame.lifts[LeadPart.places / 2] * grown
                    let s = along + 0.4
                    let over = simd_cross(way, rise)
                    var start = root + along * way + bend * s * s * rise
                    start *= min(1, furthest / max(simd_length(start), 1e-3))
                    var off = simd_normalize(way + 2 * bend * s * rise)
                    off += puff.aside.x * rise + puff.aside.y * over + leans * open(start)
                    off = simd_normalize(off)
                    // Never back into the body.
                    let outward = start / max(simd_length(start), 1e-3)
                    off += max(leaves - simd_dot(off, outward), 0) * outward
                    from = (start, simd_normalize(off))
                    left[puff.number] = from
                }
                lanes.append(SIMD4(from.start, puff.radius))
                lanes.append(SIMD4(from.way, puff.travelled))
                lanes.append(
                    SIMD4(
                        puff.seed + min(puff.hold, 0.99), puff.speed, puff.widening, puff.share))
            }
            return lanes
        }
    }
}
