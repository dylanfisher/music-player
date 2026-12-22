import Choreography
import simd

/// The kick when it travels (ADR 0445, rule 17): each particle is thrown as `KickThrow` throws
/// it, its own way and strength, out and back, but starting when the kick's front reaches its
/// cell, and the kick's wave (`FlockWaveShaders`) passes it then too, pushing it along the
/// front's own way. The front is a field on the grid (`HitFronts`): each cell holds how far the
/// front has to go to reach it from the point the kick entered at, through the cells, a dense
/// cell quicker to cross than a thin one and an empty one slowest, so it runs along the form's
/// dense parts, bends round its holes and reaches the empty cells last. A particle's throw
/// starts that distance over the front's speed after the kick, times Hits Travel; at Hits
/// Travel 0 there is no travel: `KickThrow` throws every particle at once and the wave is a
/// sphere about its centre, as before.
///
/// Two throws run at once, in the field's two slots, since a front can take most of a beat to
/// cross the body and the next kick comes on the next beat; a kick that finds both running
/// starts none (rule 4), as `KickThrow` refuses one.
struct KickTravel {
    /// The distance, in radii, past which a particle waits no longer: a cell the front never
    /// reached, or reached only through the empty cells round a far part, is thrown at this.
    static let reach: Float = 2.5
    /// How far out from the wave's centre, in radii, an entry at the edge aims: past any
    /// body, so the entry is the occupied cell nearest that point, on the body's side.
    static let outside: Float = 2.5
    /// How much harder each particle is thrown than `KickThrow` throws it. At 1.5 the blind
    /// judge saw a foggier body that swelled as a whole, and the vortex's fog was a fifth
    /// higher than at once; at 1 it is as at once (ADR 0445).
    static let lift: Float = 1
    /// How much a particle is lit while the front passes it, at a throw of size 1.
    static let light: Float = 0.35
    /// The seconds the light takes to rise and fall about the throw's push: a thin lit band at
    /// the front, not a glow over the body it has crossed (60 ms was judged milky).
    static let glowSeconds: Float = 0.02
    /// How much narrower than the wave's push its lit band at the front is.
    static let litNarrowing: Float = 2

    struct Run {
        var age: Float = 0
        var size: Float
        /// Kick Throw when it started, which it keeps while it runs (rule 3): a throw started
        /// at 0 throws none however the lever moves, and one started is thrown whole.
        var lever: Float
        var share: Float
        var speed: Float
        /// The point the entry is the occupied cell nearest to, for the field to seed from.
        var aim: SIMD3<Float>
        /// The centre of the kick's wave started with it, which the front carries, nil for
        /// none.
        var wave: SIMD3<Float>?
        /// Whether the field has seeded the slot's front.
        var seeded = false

        /// How long the run lasts: the throw, after the longest wait.
        var seconds: Float { KickThrow.seconds + share * KickTravel.reach / max(speed, 1e-3) }
    }

    /// The two slots' runs, nil for none.
    private(set) var runs: [Run?] = [nil, nil]
    /// The throws started; the latest is in slot `count % 2`, and a running one in the other
    /// slot is the one before it.
    private(set) var count: UInt32 = 0

    /// Whether either slot runs, which the field's pass needs.
    var running: Bool { runs.contains { $0 != nil } }

    /// Starts a throw of `size`, 0 to 1, at Kick Throw `lever`, travelling as `frame` says,
    /// seen by `camera`, with the kick's `wave` started at that centre, in the next slot, unless
    /// it runs. Nothing starts at Hits Travel 0.
    mutating func start(
        size: Float, lever: Float, frame: HitTravel.Frame, camera: FlockCamera,
        wave: SIMD3<Float>?
    ) {
        guard size > 0, frame.share > 0, frame.speed > 0 else { return }
        let slot = Int((count &+ 1) % 2)
        guard runs[slot] == nil else { return }
        let toward = simd_cross(camera.right, camera.up)
        let way = frame.way.x * camera.right + frame.way.y * camera.up + frame.way.z * toward
        let aim = (wave ?? .zero) + way * frame.out * Self.outside
        runs[slot] = Run(
            size: min(size, 1), lever: lever, share: frame.share, speed: frame.speed, aim: aim,
            wave: wave)
        count &+= 1
    }

    /// Which slot carries each of the kick's waves as `FlockUniforms.kickWaves` holds them, by
    /// their centres, -1 for one no slot carries, which spreads as a sphere.
    func waveSlots(_ waves: FlockUniforms.KickWaves) -> SIMD4<Float> {
        let drawn = [
            (waves.0, waves.1), (waves.2, waves.3), (waves.4, waves.5), (waves.6, waves.7),
        ]
        var slots = SIMD4<Float>(repeating: -1)
        for (index, (centre, shape)) in drawn.enumerated() where shape.w > 0 {
            for slot in runs.indices {
                guard let wave = runs[slot]?.wave, wave == SIMD3(centre.x, centre.y, centre.z)
                else { continue }
                slots[index] = Float(slot)
            }
        }
        return slots
    }

    /// Ages each run by `dt`, ending one once it has run its time.
    mutating func advance(dt: Float) {
        for slot in runs.indices {
            guard var run = runs[slot] else { continue }
            run.age += dt
            runs[slot] = run.age > run.seconds ? nil : run
        }
    }

    /// The slots whose front the field must start from nothing this step, with the point each
    /// one's entry is nearest, and marks them seeded.
    mutating func seeds() -> [SIMD3<Float>?] {
        var seeds: [SIMD3<Float>?] = [nil, nil]
        for slot in runs.indices {
            guard var run = runs[slot], !run.seeded else { continue }
            seeds[slot] = run.aim
            run.seeded = true
            runs[slot] = run
        }
        return seeds
    }

    /// The front's speed of the running slots, the fastest: what the field's pass must keep
    /// ahead of.
    var speed: Float { runs.compactMap { $0?.speed }.max() ?? 0 }

    /// The lanes for a step of `dt` seconds. `travel`: x Hits Travel's share, y the front's
    /// speed in radii a second, z the latest throw's number, w the light at the front. `runs`:
    /// x and z each slot's age by the end of the step, y and w the most speed its throw gives
    /// a particle of strength 1, 0 for a slot not running or a throw of none, whose waves still
    /// travel. All 0 with neither running or at a step of 0, which the steer pass skips. Sized
    /// and given way as `KickThrow.uniform`, by Kick Throw as each started.
    func uniform(dt: Float, tuning t: some TuningReading, giveWay: Float = 0) -> (
        travel: SIMD4<Float>, runs: SIMD4<Float>
    ) {
        guard dt > 0, let latest = runs[Int(count % 2)] ?? runs[Int((count &+ 1) % 2)] else {
            return (.zero, .zero)
        }
        let scale =
            Self.lift * KickThrow.speed * FlockSpace.sphereRadius * (1 - min(max(giveWay, 0), 1))
        var lanes = SIMD4<Float>.zero
        for slot in runs.indices {
            guard let run = runs[slot] else { continue }
            lanes[2 * slot] = run.age + dt
            lanes[2 * slot + 1] = scale * run.size * run.lever
        }
        return (
            SIMD4(
                latest.share, latest.speed, Float(count % 4096), Self.light * t.float(.kickThrow)
            ),
            lanes
        )
    }

    static let source = """
        // `KickThrow.given` on the GPU: the throw's speed by `t` seconds as a share of its most.
        static float kickGiven(float t) {
            if (t <= 0.0) return 0.0;
            float push = \(KickThrow.push);
            float turn = \(KickThrow.turn);
            float settle = \(KickThrow.settle);
            float back = \(KickThrow.back);
            if (t < push) return smoothstep(0.0, 1.0, t / push);
            if (t < push + turn) {
                return 1.0 - (1.0 + back) * smoothstep(0.0, 1.0, (t - push) / turn);
            }
            return -back * (1.0 - smoothstep(0.0, 1.0, (t - push - turn) / settle));
        }

        // xyz the acceleration the travelling kick's throws give particle `identity` at `p`,
        // w the speed they give it now, which passes the top speed; `reached` holds each
        // slot's distance from its entry at the particle's cell (`HitFronts`). Each slot's
        // throw is `kickThrow`'s, by the slot's number, started that far over the front's speed
        // after the kick. `glow` takes the light at the front as it passes.
        static float4 kickTravelled(float3 p, uint identity, float2 reached,
                                    constant FlockUniforms &u, thread float &glow) {
            float4 total = 0.0;
            float dt = u.motion.x;
            uint latest = uint(u.kickTravel.z);
            #pragma clang loop unroll(disable)
            for (uint slot = 0; slot < 2u; slot++) {
                float most = slot == 0u ? u.kickRuns.y : u.kickRuns.w;
                if (most <= 0.0) continue;
                float age = slot == 0u ? u.kickRuns.x : u.kickRuns.z;
                float wait = u.kickTravel.x * min(reached[slot], \(reach)) / u.kickTravel.y;
                float now = kickGiven(age - wait);
                float before = kickGiven(age - dt - wait);
                float since = age - wait - \(KickThrow.push);
                float sized = most / \(lift * KickThrow.speed * FlockSpace.sphereRadius);
                glow = max(glow, u.kickTravel.w * sized
                    * exp(-since * since / (\(glowSeconds * glowSeconds))));
                if (now == 0.0 && before == 0.0) continue;
                uint number = (latest & 1u) == slot ? latest : latest - 1u;
                uint seed = number * 4099u;
                float3 way = throwTurn(identity * 53u + seed);
                float strength = throwStrength(p, identity, seed + 11u);
                total += float4(most * (now - before) / dt * strength * way,
                                most * abs(now) * strength * length(way));
            }
            return total;
        }

        // The kick's waves where a slot carries them: as `wavePush` and `waveGlow`, but such a
        // wave reaches a particle when its slot's front does, its distance the front's own
        // scaled to the wave's pace, and pushes it along the front's own way, up the slope of
        // the front's distance, not out from the wave's centre; Hits Travel mixes each toward
        // the sphere's. A wave no slot carries is the sphere it was. xyz the acceleration, w
        // the speed added; `glow` takes the band's light.
        static float4 travelledWaves(float3 p, texture3d<float, access::sample> front,
                                     constant FlockUniforms &u, thread float &glow) {
            float4 push = 0.0;
            float2 reached = gridAt(p, front, u).xy;
            float share = u.kickTravel.x;
            // Each slot's field's slope at the particle, read once for all four waves: its
            // cells' differences a cell either side.
            float h = 2.0 * u.grid.z / u.grid.x;
            float2 slopeX = gridAt(p + float3(h, 0, 0), front, u).xy
                - gridAt(p - float3(h, 0, 0), front, u).xy;
            float2 slopeY = gridAt(p + float3(0, h, 0), front, u).xy
                - gridAt(p - float3(0, h, 0), front, u).xy;
            float2 slopeZ = gridAt(p + float3(0, 0, h), front, u).xy
                - gridAt(p - float3(0, 0, h), front, u).xy;
            #pragma clang loop unroll(disable)
            for (uint index = 0; index < \(FlockWaveShaders.drawn); index++) {
                float4 center = u.kickWaves[2 * index];
                float4 shape = u.kickWaves[2 * index + 1];
                if (shape.w <= 0.0) continue;
                float3 offset = p - center.xyz;
                float distance = length(offset);
                float3 way = offset / max(distance, 1e-4);
                int slot = int(u.kickFront[index]);
                if (slot >= 0) {
                    float travelled = min(reached[slot], \(reach)) * shape.w / u.kickTravel.y;
                    distance = mix(distance, travelled, share);
                }
                float across = (distance - center.w) / shape.y;
                if (slot >= 0 && abs(across) < 3.0) {
                    float3 slope = float3(slopeX[slot], slopeY[slot], slopeZ[slot]);
                    float steep = length(slope);
                    if (steep > 1e-5) way = normalize(mix(way, slope / steep, share) + 1e-5);
                }
                float risen = 1.0 - exp(-center.w / (\(FlockWaveShaders.rise) * shape.y));
                float pace = shape.w / shape.y;
                float carried = u.kick.x * risen * shape.x * pace * \(1 / Float.pi.squareRoot());
                float bump = exp(-across * across);
                push.xyz += carried * 2.0 * across * bump * pace * way;
                push.w += carried * bump;
                float narrow = \(litNarrowing) * across;
                float lit = (1.0 - 2.0 * narrow * narrow) * exp(-narrow * narrow);
                glow = max(glow, shape.z * risen * max(lit, 0.0));
            }
            return push;
        }

        """
}
