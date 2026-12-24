import Choreography
import simd

/// A slam in Metal (ADR 0562, `Slam`): a pass after the steer that throws each particle toward an
/// unseen surface at a pace of its own, stops it at a depth of its own over uneven ground, drives
/// it outward along the ground, sends some back up as a crown whose tongues are all unlike, and
/// lets go from one side to the other, so the body peels off and its own forces take it home. The
/// surface is never drawn, not even by what lies on it: the ground is lumpy and the pile is thick.
/// At an amount of 0 the pass doesn't run.
enum SlamShaders {
    static let index = 20
    /// How fast the body is thrown, in body radii a second, and how fast a particle takes each of
    /// the throw, the spread along the ground and the crown, a second.
    static let pace: Float = 7.5
    static let grip: Float = 30
    static let spread: Float = 3.4
    static let crown: Float = 4.6
    /// How high the ground's lumps stand and how thick the pile is, in body radii.
    static let lumps: Float = 0.13
    static let thick: Float = 0.34

    static func runs(_ frame: Slam.Frame) -> Bool { frame.amount > 0 || frame.before > 0 }

    static let source = """
        // `want`, a speed for a particle at `p` in body radii, with its way out taken off as the
        // particle nears `stops`, a distance of its own short of the flock's bound. Against the
        // bound itself all that is thrown or drawn out would line up as a clean arc.
        static float3 shortOfBound(float3 want, float3 p, float stops) {
            float r = length(p);
            float3 out = p / max(r, 1e-3);
            return want - max(dot(want, out), 0.0) * smoothstep(stops - 0.1, stops, r) * out;
        }

        // A step of the slam on particle `identity`, at the place the steer moved it to.
        static void slammed(thread float3 &place, thread float3 &v, uint identity,
                            constant FlockUniforms &u, constant float4 *slam) {
            float dt = u.motion.x;
            if (dt <= 0.0 || slam[0].w <= 0.0) return;
            // A slam of a part of the body is the same one, that much smaller, about its place.
            float scale = slam[3].y > 0.0 ? slam[3].y : 1.0;
            float reach = max(u.reach.x, 1e-3) * scale;
            float3 down = slam[0].xyz;
            float3 peelWay = slam[1].xyz;
            float t = slam[1].w;
            float depth = slam[2].x;
            float size = slam[2].y;
            float phase = slam[3].x * 0.0137;
            uint key = identity * 43u + uint(slam[3].x) * 7919u;
            float own = random01(key);
            float turns = random01(key + 1u);
            float third = random01(key + 2u);
            // A few are never taken, and hang where the body was.
            if (third > 0.72 + 0.24 * size) return;
            float3 p = (canvasIn(place, u) - canvasIn(u.thrown.xyz, u)) / reach;
            float part = 1.0;
            if (slam[3].y > 0.0) {
                p -= slam[4].xyz / scale;
                float rim = length(p) + 0.3 * organicWave(2.1 * p, 0.0, phase + 25.0)
                    + 0.5 * (turns - 0.5);
                part = 1.0 - smoothstep(0.95, 1.25, rim);
                if (part <= 0.0) return;
            }
            float3 flat = p - dot(p, down) * down;
            float round = length(flat);
            float3 out = flat / max(round, 1e-3);
            // The ground's lumps, broad and fine, and where on it this one comes to lie.
            // Toward its rim the pile frays, or its edge would be a line.
            float ground = depth + \(lumps) * organicWave(2.3 * flat, 0.0, phase)
                + 0.4 * \(lumps) * organicWave(6.1 * flat, 0.0, phase + 3.0)
                - \(thick) * own * (0.6 + 0.7 * smoothstep(0.5, 1.2, round) * (0.5 + turns));
            float above = ground - dot(p, down);
            float landed = 1.0 - smoothstep(0.08, 0.4, above);
            // Let go from one side to the other, along a ragged line.
            float leaves = slam[2].z + slam[2].w * saturate(0.5 + 0.42 * dot(flat, peelWay))
                + 0.22 * organicWave(2.9 * flat, 0.0, phase + 6.0) + 0.45 * (turns - 0.5);
            float held = 1.0 - smoothstep(leaves, leaves + 0.3, t);
            if (held <= 0.0) return;
            float3 now = canvasIn(v, u) / reach;
            float fall = dot(now, down);
            // Thrown: patch by patch, and each at its own pace.
            float lobe = organicWave(1.9 * p, 0.0, phase + 9.0);
            float late = 0.1 * turns + 0.06 * (1.0 + lobe);
            float thrown = smoothstep(late, late + 0.05, t);
            float pace = \(pace) * (0.45 + 0.55 * size) * (0.35 + 0.95 * turns) * (1.0 + 0.3 * lobe);
            float drop = clamp(11.0 * above, -2.5, pace);
            // Which of them the crown takes, and how high it goes on this side: a few tongues.
            float tongue = organicWave(3.1 * out + 0.6 * flat, 0.0, phase + 13.0)
                + 0.6 * organicWave(7.3 * out + 1.7 * flat, 0.0, phase + 17.0);
            // None from the middle, where every side meets and they would stand up as one spire.
            float lifts = smoothstep(0.0, 1.3, tongue) * smoothstep(0.35, 0.8, round);
            float splash = t - \(Slam.flightSeconds) - 0.16 * turns;
            float airs = 0.35 + 0.45 * own;
            bool flies = third < 0.42 * size && splash > 0.0 && splash < 2.0 * airs;
            float3 want;
            float take;
            if (flies && lifts > 0.05) {
                // Up and out, slowing, and over, each tongue leaning its own way.
                float3 leans = organicWave3(1.8 * flat + phase + 21.0, 0.0);
                float rise = \(crown) * (0.4 + 0.6 * size) * lifts * (0.35 + 0.9 * own);
                float slows = max(1.0 - splash / airs, -0.6);
                want = -rise * slows * down
                    + rise * max(slows, 0.0) * ((0.35 + 0.5 * turns) * out + 0.3 * leans);
                want = shortOfBound(want, scale * p + slam[4].xyz, 0.62 + 0.4 * turns);
                take = 0.7 * smoothstep(0.0, 0.05, splash);
            } else {
                float edge = 0.8 + 0.75 * own * own;
                float runs = \(spread) * (0.4 + 0.6 * size) * landed
                    * exp(-max(splash, 0.0) / 0.3) * (0.3 + 0.7 * smoothstep(-0.6, 0.8, tongue))
                    * (1.0 - smoothstep(edge - 0.3, edge, round));
                want = drop * down + runs * out;
                take = thrown * held;
                // What is on its way keeps some of its own speed across.
                want += (0.75 - 0.65 * landed) * (now - fall * down);
            }
            float3 change = slam[0].w * part * take * (1.0 - exp(-\(grip) * dt)) * (want - now);
            change = canvasOut(reach * change, u);
            v += change;
            place += change * (dt - u.dense.z);
        }

        """
}

/// The axes a slam is seen on, taken from the view as it starts and kept, so the camera's own move
/// doesn't turn it.
struct SlamView {
    private var seed: Float = 0
    private var facing = matrix_identity_float3x3

    /// The slam's lanes for `frame`, the camera's `facing` its right, up and back. For a part of
    /// the flock, steered over a few steps, the hold is between the last two's.
    mutating func lanes(_ frame: Slam.Frame, _ u: FlockUniforms, facing: simd_float3x3?)
        -> [SIMD4<Float>]
    {
        if frame.seed != seed { (seed, self.facing) = (frame.seed, facing ?? self.facing) }
        let down = self.facing * frame.way
        let side = simd_normalize(simd_cross(down, abs(down.y) < 0.8 ? [0, 1, 0] : [1, 0, 0]))
        let peel = cos(frame.peelWay) * side + sin(frame.peelWay) * simd_cross(down, side)
        let hold =
            frame.amount + (frame.before - frame.amount)
            * (u.motion.x > 0 ? u.dense.z / u.motion.x : 0)
        return [
            SIMD4(down, hold), SIMD4(peel, frame.since),
            SIMD4(frame.depth, frame.size, Slam.flightSeconds + frame.sticks, frame.peels),
            SIMD4(frame.seed, frame.span, 0, 0), SIMD4(self.facing * frame.place, 0),
        ]
    }
}

extension FlockRenderer {
    /// The slam now: the director's, or by hand with it off.
    var slamFrame: Slam.Frame { direction?.slam ?? director.impacts.slam.frame }
}
