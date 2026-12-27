import Choreography
import Foundation

/// The pulse's breath as `FlockUniforms.breath` holds it (ADR 0357, rule 17): on each beat the
/// body swells out from its center by `depth` of each particle's distance, over the first
/// `swell` of the beat, and settles back over the rest, by a force in proportion to the
/// distance, so the whole flock beats like a heart. It never draws in past where it rests, so
/// a calm flock covers no less of the frame than with no breath, and adds no light: where the
/// body swells it thins and dims, where it settles it gathers and brightens, the light
/// following the density. Once a beat and soft, where the kick's wave is a ring on a hit.
///
/// A pulse quicker than `slowest` swells the whole body too little to see, a tremolo at 4 Hz by
/// 2%, and a whole body swelling more that fast would flash. What it loses there goes to small
/// lumps near the middle (`pulseOut`), which push out by the same force and ease back: a noise of
/// place that drifts, so each stays a while and gives way to others.
struct PulseBreath {
    /// How far the body swells at size 1, a share of each particle's distance from the center.
    static let depth: Float = 0.05
    /// The share of a beat the swell rises over from the beat; it settles over the rest.
    static let swell = Director.breathSwell
    /// A beat shorter than this, in seconds, swells less, in proportion, so the swell's speed,
    /// which lights the body, is never faster than a beat this long's: on a clock locked at
    /// 180 BPM a whole swell lit the body in a flash each beat.
    static let slowest: Float = 0.6

    /// How far a lump swells at size 1 on a pulse too quick to swell the body at all, a share of
    /// each particle's distance from the center.
    static let lumpDepth: Float = 1.6
    /// A lump's size as a share of the sphere, the noise over which one rises, how fast they fall
    /// off with the distance from the middle, and the lumps they drift by a second.
    static let lumpSize: Float = 0.4
    static let lumpEdge: ClosedRange<Float> = 0.48...0.64
    static let lumpFall: Float = 1.6
    static let lumpDrift: Float = 0.12
    /// The fastest the lumps swell, in shares of the distance a second, about that of the
    /// quickest whole swell: when the beat's clock locks or lets go, the pulse's place jumps, and the
    /// lumps catch up at this speed rather than in one step.
    static let lumpSpeed: Float = 6

    /// How far the lumps `lumps` (`Direction.pulseLumps`) have swelled on a pulse of `seconds`.
    static func swelled(lumps: SIMD2<Float>, seconds: Float) -> Float {
        lumpDepth * max(lumps.x, 0) * (1 - min(max(seconds, 0) / slowest, 1))
            * shape(phase: lumps.y)
    }

    /// How far the body has swelled for `breath` (`Direction.breath`, its size, phase, beat
    /// and the pulse's period's depth, ADR 0429), a share of each particle's distance from the
    /// center.
    static func swelled(_ breath: SIMD4<Float>) -> Float {
        depth * max(breath.x, 0) * min(max(breath.z, 0) / slowest, 1) * max(breath.w, 0)
            * shape(phase: breath.y)
    }

    /// The swell over the beat's `phase`, 0 at rest on the beat to 1 at its most.
    static func shape(phase: Float) -> Float {
        let place = phase - phase.rounded(.down)
        let x = place < swell ? place / swell : 1 - (place - swell) / (1 - swell)
        return x * x * (3 - 2 * x)
    }

    /// A swell at the last step, and its rate over it, which the next step's acceleration
    /// changes.
    private struct Course {
        var last: Float = 0
        var rate: Float = 0

        /// The acceleration and the rate that take the swell to `swelled` over `dt` seconds, or
        /// toward it at `fastest`, 0 where it rests.
        mutating func step(to swelled: Float, dt: Float, fastest: Float) -> SIMD2<Float> {
            guard dt > 0, swelled > 0 || last > 0 || rate != 0 else { return .zero }
            let whole = (swelled - last) / dt
            let now = min(max(whole, -fastest), fastest)
            let pushed = (now - rate) / dt
            (last, rate) = (now == whole ? swelled : last + now * dt, now)
            return SIMD2(pushed, now)
        }
    }

    private var body = Course()
    private var lump = Course()

    /// The lanes for `breath` (`Direction.breath`, its size, phase, beat and depth) and `lumps`
    /// (`Direction.pulseLumps`) over a step of `dt` seconds, given way to the share of the flock a
    /// field form holds, `giveWay` (`FlockOrganicMotion.share`): a swell from the world's center
    /// fights a form's own framing, and a tunnel seen from inside lost a hundredth of the frame to
    /// it: x the acceleration out from the center per unit of distance, so a free particle follows
    /// the swell exactly, y the swell's rate over the step per unit of distance, for the speed it
    /// adds past the top speed; z and w the same for the lumps. All 0 with no breath, which the
    /// steer pass skips.
    mutating func uniform(
        breath: SIMD4<Float>, lumps: SIMD2<Float> = .zero, giveWay: Float, dt: Float
    ) -> SIMD4<Float> {
        let open = 1 - min(max(giveWay, 0), 1)
        return SIMD4(
            lowHalf: body.step(to: Self.swelled(breath) * open, dt: dt, fastest: .infinity),
            highHalf: lump.step(
                to: Self.swelled(lumps: lumps, seconds: breath.z) * open, dt: dt,
                fastest: Self.lumpSpeed))
    }

    static let source = """
        // The pulse's swell at `p`, the body's and a lump's (ADR 0465): x the acceleration out from
        // the center per unit of distance, y the speed it lets past the top speed.
        static float2 pulseOut(float3 p, constant FlockUniforms &u) {
            if (!steerLumps || (u.breath.z == 0.0 && u.breath.w == 0.0))
                return float2(u.breath.x, length(p * u.breath.y));
            float3 q = canvasIn(p, u) / \(FlockSpace.sphereRadius);
            float noise = partNoise(
                q / \(lumpSize) + float3(0.0, 0.0, \(lumpDrift) * u.motion.w), 0x4B1Du);
            float share = exp(-\(lumpFall) * dot(q, q))
                * smoothstep(\(lumpEdge.lowerBound), \(lumpEdge.upperBound), noise);
            float2 out = u.breath.xy + share * u.breath.zw;
            return float2(out.x, length(p * out.y));
        }

        // What a build and the beat do to `p` together: the acceleration of the build's rise
        // (ADR 0325), the drop's throw (ADR 0325), the breath's swell out from the center
        // (ADR 0357) and, if `sparkled`, the hat's jolt (ADR 0326) in xyz, and in w the speed
        // the drop's throw lets past the top speed (ADR 0387); `glow` is raised by the hat's
        // light.
        static float4 buildAndBreath(
            float3 p, uint identity, float sparkled, constant FlockUniforms &u,
            thread float &glow
        ) {
            float4 shaped = float4(pulseOut(p, u).x * p, 0.0);
            if (u.pulse.x > 0.0) shaped.xyz += risePull(p, identity, u);
            if (steerRelease && u.release.x > 0.0) shaped += releaseThrow(p, identity, u);
            if (sparkled > 0.0) {
                shaped.xyz += hatJolt(identity, u);
                glow = max(glow, u.hat.z);
            }
            return shaped;
        }

        """
}
