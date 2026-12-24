import Choreography
import simd

/// The leading line's part in Metal (ADR 0557, `LeadPart`): a pass after the steer that drives a
/// share of the particles, by their own number, toward places of their own along a loose limb, as
/// forces (rule 17). The limb leaves the body where the director draws it, bends as a slow noise
/// has it, and is lifted by the pitch, more the further out and a little later. It is a few strands
/// that leave the body together and fan out, each its own length and time, in a loose haze; each
/// particle keeps its own hold, and the far ones come in slowly, so it has no edge and is never
/// drawn. At a hold of 0 the pass doesn't run.
enum LeadPartShaders {
    static let index = 12
    /// How fast a particle goes for its place, a second, up to this pace in body radii a second; and
    /// how fast it takes that, a second.
    static let rate: Float = 6
    static let pace: Float = 3
    static let grip: Float = 30
    /// How far the pitch lifts the limb's end, in body radii, and its own bends move it.
    static let lift: Float = 0.9
    static let sway: Float = 0.2
    /// The share of its particles that hang loose round the strands.
    static let haze: Float = 0.25

    static func runs(_ frame: LeadPart.Frame?) -> Bool {
        frame.map { $0.hold > 0 || $0.before > 0 } == true
    }

    static let source = """
        // A step of the leading line's part on particle `identity`, at the place the steer moved
        // it to.
        static void leadLed(thread float3 &place, thread float3 &v, uint identity,
                            constant FlockUniforms &u, constant float4 *lead) {
            float dt = u.motion.x;
            float share = lead[2].w;
            float mine = random01(identity * 61u + 3301u);
            if (dt <= 0.0 || mine >= share) return;
            // The last ones in hold the least, so the part has no sharp count.
            float hold = lead[0].w * smoothstep(0.0, 0.35, 1.0 - mine / share);
            float reach = max(u.reach.x, 1e-3);
            float3 q = (canvasIn(place, u) - canvasIn(u.thrown.xyz, u)) / reach;
            float own = random01(identity * 61u + 3302u);
            float loose = random01(identity * 61u + 3303u);
            // One of a few strands that fan out together, each its own length, way and time behind.
            float seed = lead[3].w * 0.37;
            uint strand = uint(random01(identity * 61u + 3307u) * lead[3].y) * 71u
                + uint(lead[3].w) * 13u;
            float drawn = random01(strand + 1u);
            float3 fan = inBall(random01(strand + 2u), random01(strand + 3u), random01(strand + 4u));
            // Nearer the body more of them.
            float s = own * sqrt(own);
            float along = min(s * (0.55 + 0.45 * drawn) + 0.25 * random01(strand + 5u), 1.0)
                * \(LeadPart.places - 1).0;
            uint at = min(uint(along), \(LeadPart.places - 2)u);
            float late = lead[4u + at].x + (lead[5u + at].x - lead[4u + at].x)
                * saturate(along - float(at));
            float t = u.motion.w;
            float3 middle = lead[0].xyz + lead[1].xyz * (lead[1].w * s * (0.5 + 0.8 * drawn))
                + lead[2].xyz * (\(lift) * late * (0.75 + 0.5 * random01(strand + 6u)) * s)
                + fan * (lead[3].x * (0.5 + 2.0 * s))
                + \(sway) * s * organicWave3(float3(2.3 * s, seed, 2.7 * drawn), 0.35 * t);
            float3 off = inBall(random01(identity * 61u + 3304u), random01(identity * 61u + 3305u),
                                random01(identity * 61u + 3306u));
            // Most keep close to their strand and closer toward its end; the rest are a haze.
            float width = lead[3].x * (loose > \(1 - haze) ? 1.6 : 0.65 - 0.5 * s);
            float3 to = middle + width * off - q;
            float far = length(to);
            float near = 1.0 / (1.0 + 0.5 * far * far);
            float3 want = to * min(\(rate), \(pace) * (0.5 + loose) / max(far, 1e-4)) * reach;
            float take = 1.0 - exp(-\(grip) * hold * near * (0.35 + 0.65 * loose) * dt);
            float3 change = take * (canvasOut(want, u) - v);
            v += change;
            place += change * (dt - u.dense.z);
        }

        """
}

/// The axes the limb lies on, which follow the camera's slowly: the limb stays across the view as
/// the camera moves round, and a cut doesn't sweep it through the body.
struct LeadPartView {
    static let turnSeconds: Float = 3

    /// How far off the frame's middle the body must be, in frame halves, for the limb to be drawn
    /// back over it.
    static let offMiddle: Float = 0.15

    private var axes: (right: SIMD3<Float>, up: SIMD3<Float>)?
    /// Which of the limb's ways are turned about, so that it leans over the emptier side of the
    /// frame, not out of it. Chosen while it is let go.
    private var turned = SIMD3<Float>(1, 1, 1)

    /// The pass's lanes for `frame` seen by `camera`, over the step of `u`: the root and the hold,
    /// for the half of the flock that `u` steers over two steps the mean of theirs; the way and the
    /// length; the pitch's own way and the share; the width, the strands and the seed; then a lift a place.
    mutating func lanes(_ frame: LeadPart.Frame, _ u: FlockUniforms, camera: FlockCamera)
        -> [SIMD4<Float>]
    {
        var (right, up) = (camera.right, camera.up)
        if let axes, frame.before > 0 {
            let share = SongCues.share(u.motion.x - u.dense.z, Self.turnSeconds)
            let across = axes.right + (right - axes.right) * share
            // Turned to face the other way at once it has no axis between, so it takes the new.
            if simd_length(across) > 0.1 {
                right = simd_normalize(across)
                let lifted = axes.up + (up - axes.up) * share
                let over = lifted - simd_dot(lifted, right) * right
                if simd_length(over) > 0.1 { up = simd_normalize(over) }
            }
        }
        axes = (right, up)
        if frame.before <= 0 {
            let clip = u.viewProjection * SIMD4(u.thrown.x, u.thrown.y, u.thrown.z, 1)
            let (across, over) = (clip.x / max(clip.w, 1e-3), clip.y / max(clip.w, 1e-3))
            turned.x = abs(across) > Self.offMiddle && across * frame.way.x > 0 ? -1 : 1
            turned.y = abs(over) > Self.offMiddle && over * frame.way.y > 0 ? -1 : 1
        }
        let back = simd_cross(right, up)
        func world(_ way: SIMD3<Float>) -> SIMD3<Float> {
            right * way.x + up * way.y + back * way.z
        }
        // The pitch lifts it across its own way, upward in the frame.
        let way = turned * frame.way
        let rise = simd_normalize(SIMD3(0, 1, 0) - way.y * way)
        let earlier = u.motion.x > 0 ? u.dense.z / u.motion.x : 0
        return [
            SIMD4(world(turned * frame.root), frame.hold + (frame.before - frame.hold) * earlier),
            SIMD4(world(way), frame.length),
            SIMD4(world(rise), frame.share),
            SIMD4(frame.width, Float(frame.strands), 0, frame.seed),
        ] + (0..<LeadPart.places).map { SIMD4(frame.lifts[$0], 0, 0, 0) }
    }
}
