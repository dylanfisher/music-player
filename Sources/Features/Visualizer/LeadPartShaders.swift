import Choreography
import simd

/// The leading line's part in Metal (ADR 0557, `LeadPart`): a pass after the steer that draws the
/// flock itself out on one side, as forces (rule 17). Nothing is given a place: whatever the body
/// has on that side, from well inside it, is pushed outward, the harder the further out, up to
/// where its strand ends, and swept up and down as the pitch moves. The strands are uneven patches
/// across the body, each its own length, thickness and lateness, with gaps that hardly take part,
/// and each particle feels them by its own number. Only the push along the strand and the sweep are
/// set, so the body's own forces keep its texture going into it, and pull it home once it is let
/// go. At a hold of 0 the pass doesn't run.
enum LeadPartShaders {
    static let index = 12
    /// How fast a strand draws out, in body radii a second, and how fast a particle takes it.
    static let pace: Float = 2
    static let grip: Float = 30
    /// How far the pitch bends a strand one body radius out, in body radii, and the strand's own
    /// slow bends do.
    static let lift: Float = 0.5
    static let sway: Float = 0.12
    /// How much wider the strands stand a body radius further out.
    static let spread: Float = 0.35
    /// How fast what is past the body comes home in a rest, in body radii a second, and how fast
    /// it takes that.
    static let home: Float = 2.2
    static let homeGrip: Float = 16

    static func runs(_ direction: Direction?) -> Bool {
        guard let direction else { return false }
        return moves(direction.leadPart) || !direction.voicePuffs.puffs.isEmpty
            || direction.voicePuffs.room > 0 || !direction.voiceManner.isNone
    }

    /// Whether the part itself is out or on its way home.
    static func moves(_ frame: LeadPart.Frame) -> Bool { frame.hold > 0 || frame.before > 0 }

    static let source = """
        // How strong a strand is at `cell`, from a gap to its ridge.
        static float limbStrand(float3 cell, float seed) {
            return organicWave(cell, 0.0, seed) + 0.5 * organicWave(2.3 * cell, 0.0, 1.0 + seed);
        }

        // Where a particle is on the part: from its root, along its way, across its strands, and what
        // the strand there is like.
        struct LimbPlace {
            float3 q;
            float along;
            float part;
            float own;
            float s;
            float at;
            float4 bent;
            float3 swing;
            float3 across;
            float3 cell;
            float edge;
            float taking;
            float end;
            uint behind;
        };

        // That of particle `identity` at `place`; false off the part, or for one that takes none in it.
        static bool limbAt(float3 place, uint identity, constant FlockUniforms &u,
                           constant float4 *lead, thread LimbPlace &limb) {
            float reach = max(u.reach.x, 1e-3);
            float3 way = lead[1].xyz;
            float3 rise = lead[2].xyz;
            limb.q = (canvasIn(place, u) - canvasIn(u.thrown.xyz, u)) / reach - lead[0].xyz;
            limb.along = dot(limb.q, way);
            float longest = lead[1].w * 1.3;
            if (limb.along < -0.8 || limb.along > longest + 0.5) return false;
            float mine = random01(identity * 61u + 3301u);
            limb.part = smoothstep(0.0, 0.3, lead[2].w - mine);
            if (limb.part <= 0.0) return false;
            limb.own = random01(identity * 61u + 3302u);
            float seed = lead[3].w * 0.37;
            float t = u.motion.w;

            // Where it is across the strands, their bend by the pitch and their fan taken out.
            float s = max(limb.along + 0.4, 0.0);
            limb.s = s;
            limb.at = min(s / (longest + 0.4), 1.0) * \(LeadPart.places - 1).0;
            uint place0 = min(uint(limb.at), \(LeadPart.places - 2)u);
            limb.bent = mix(lead[4u + place0], lead[5u + place0], saturate(limb.at - float(place0)));
            float wide = 1.0 + \(spread) * s;
            limb.swing = \(sway) * float3(sin(2.1 * s + seed + 0.4 * t), sin(1.7 * s + 2.0 * seed),
                                          sin(2.6 * s + 3.0 * seed - 0.3 * t));
            float3 across = limb.q - limb.along * way;
            limb.across = (across - (\(lift) * limb.bent.x * s * s) * rise - s * limb.swing) / wide;
            float off = length(limb.across) / lead[3].x;
            if (off > 2.0) return false;

            // The strands there: thick and thin, long and short, and how late each is.
            float3 cell = limb.across * lead[3].y;
            limb.cell = cell;
            float strand = limbStrand(cell, seed);
            limb.taking = smoothstep(-0.35, 0.55, strand);
            float drawn = saturate(0.5 + 0.45 * organicWave(0.8 * cell + 3.0, 0.0, 2.0 + seed));
            float late = saturate(0.5 + 0.5 * organicWave(0.6 * cell - 5.0, 0.0, 4.0 + seed));
            limb.edge = exp(-off * off);
            limb.end = lead[1].w * (0.2 + 1.1 * drawn) * limb.edge * (0.25 + 0.75 * limb.taking)
                + 0.3 * (limb.own - 0.5);
            limb.behind = 4u + uint(late * \(LeadPart.places - 1).0 + 0.5);
            return true;
        }

        // A step of the leading line's part on a particle `limb` says is on it, at the place the steer
        // moved it to.
        static void leadLed(thread float3 &place, thread float3 &v, LimbPlace limb,
                            constant FlockUniforms &u, constant float4 *lead, float puffed) {
            float dt = u.motion.x;
            float reach = max(u.reach.x, 1e-3);
            float3 way = lead[1].xyz;
            float3 rise = lead[2].xyz;
            float along = limb.along;
            float own = limb.own;
            float s = limb.s;
            float end = limb.end;
            // Rises gradually from inside the body, and lets go past the strand's end.
            float hold = lead[limb.behind].z * limb.part * limb.edge * (0.3 + 0.7 * limb.taking)
                * smoothstep(-0.8, 0.4, along) * (1.0 - smoothstep(end + 0.05, end + 0.4, along));
            float3 now = canvasIn(v, u) / reach;
            float3 change = float3(0.0);
            // In a rest what is past the body is hurried home, each strand in its own time.
            float3 from = limb.q + lead[0].xyz;
            float far = length(from);
            float home = lead[limb.behind].w * smoothstep(0.75, 1.1, far) * (1.0 - puffed);
            if (home > 0.0) {
                float3 out = from / far;
                float back = min(-\(home) * (0.4 + 0.9 * own) - dot(now, out), 0.0);
                change += (1.0 - exp(-\(homeGrip) * home * dt)) * back * out;
            }
            float3 tangent = normalize(way + (2.0 * \(lift) * limb.bent.x * s) * rise
                                       + \(spread) * limb.across + limb.swing);
            float take = (1.0 - exp(-\(grip) * hold * dt)) * (1.0 - puffed);
            float out = \(pace) * (0.35 + 1.15 * own) * (1.0 - smoothstep(end - 0.35, end, along));
            float3 led = max(out - dot(now, tangent), 0.0) * tangent;
            // Swept with the pitch, held to its strand's bend against the body's pull.
            float sweep = clamp(\(lift) * limb.bent.y * s * s, -2.5, 2.5);
            float3 side = normalize(rise - dot(rise, tangent) * tangent + 1e-4);
            led += (sweep - dot(now, side)) * smoothstep(-0.4, 0.5, along) * side;
            change = canvasOut(reach * (change + take * led), u);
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
    /// How far from the bound's middle, in body radii, the strands may be rooted to start where
    /// the particles are.
    static let mostOff: Float = 0.7

    private var axes: (right: SIMD3<Float>, up: SIMD3<Float>)?
    /// Which of the limb's ways are turned about, so that it leans over the emptier side of the
    /// frame, not out of it. Chosen while it is let go.
    private var turned = SIMD3<Float>(1, 1, 1)
    /// The way it was chosen for: while a rest has made room there, only another way chooses again.
    private var chosenFor = SIMD3<Float>.zero
    /// Where the particles' middle is from the bound's, in body radii, followed slowly.
    private var off = SIMD3<Float>.zero
    static let offSeconds: Float = 1
    /// About the middle of the limb, off the flock's own, for the camera to look at
    /// (`CameraSubject`); nil while there is none.
    private(set) var middle: SIMD3<Float>?
    /// Half the limb, from that middle to its end.
    private(set) var half = SIMD3<Float>.zero
    private var puffs = VoicePuffShaders.View()
    /// Near the limb's end, off the flock's own middle, while it is out: where a voice's temper goes
    /// (`VoiceManner`).
    private(set) var end = SIMD3<Float>.zero
    static let endShare: Float = 0.7

    /// The pass's lanes for `frame` seen by `camera`, over the step of `u`, with the particles'
    /// middle at `middle` on the frame (`OccupancyCount.middle`) and `cells` what it holds: the root;
    /// the way and the length; the pitch's own way and the share; the width, how fine the strands are
    /// and the seed; then a lift, its speed, a hold and how far it is called home a place; then how the
    /// voice sings (`VoiceMannerShaders`) and the puffs' (`VoicePuffShaders`).
    mutating func lanes(
        _ frame: LeadPart.Frame, puffs: [VoicePuffs.Puff], manner: VoiceManner.Frame,
        _ u: FlockUniforms, camera: FlockCamera,
        middle: SIMD3<Float>?, cells: [Float]?
    )
        -> [SIMD4<Float>]
    {
        var (right, up) = (camera.right, camera.up)
        // The room a rest makes stays where the next line will go.
        let stays = frame.before > 0 || manner.room > 0
        if let axes, stays {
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
        let back = simd_cross(right, up)
        let thrown = SIMD3(u.thrown.x, u.thrown.y, u.thrown.z)
        func seen(_ place: SIMD3<Float>) -> SIMD4<Float> {
            let clip = u.viewProjection * SIMD4(place, 1)
            return SIMD4(clip.x / max(clip.w, 1e-3), clip.y / max(clip.w, 1e-3), 0, clip.w)
        }
        let bound = seen(thrown)
        if let middle {
            let across =
                (middle.x - bound.x) / max(seen(thrown + right * u.reach.x).x - bound.x, 0.05)
            let over = (middle.y - bound.y) / max(seen(thrown + up * u.reach.x).y - bound.y, 0.05)
            let further =
                (middle.z + u.viewProjection.columns.3.w - bound.w) / max(u.reach.x, 1e-3)
            var from = right * across + up * over - back * further
            from *= min(1, Self.mostOff / max(simd_length(from), 1e-3))
            let share =
                !stays ? 1 : SongCues.share(u.motion.x - u.dense.z, Self.offSeconds)
            off += (from - off) * share
        }
        if manner.room > 0 ? frame.way != chosenFor : frame.before <= 0 {
            chosenFor = frame.way
            let at = middle.map { SIMD2($0.x, $0.y) } ?? SIMD2(bound.x, bound.y)
            turned.x = abs(at.x) > Self.offMiddle && at.x * frame.way.x > 0 ? -1 : 1
            turned.y = abs(at.y) > Self.offMiddle && at.y * frame.way.y > 0 ? -1 : 1
        }
        func world(_ way: SIMD3<Float>) -> SIMD3<Float> {
            right * way.x + up * way.y + back * way.z
        }
        // The pitch lifts it across its own way, upward in the frame.
        let way = turned * frame.way
        self.middle =
            frame.hold > 0 || frame.before > 0
            ? (world(turned * frame.root + 0.5 * frame.length * way) + off) * u.reach.x : nil
        half = 0.5 * frame.length * u.reach.x * world(way)
        let rise = simd_normalize(SIMD3(0, 1, 0) - way.y * way)
        end =
            (world(
                turned * frame.root + Self.endShare * frame.length * way
                    + LeadPartShaders.lift * frame.lifts[LeadPart.places / 2] * rise) + off)
            * u.reach.x
        let root = world(turned * frame.root) + off
        let drifting = self.puffs.lanes(
            puffs, of: frame, root: root, way: world(way), rise: world(rise),
            dt: u.motion.x - u.dense.z,
            seen: VoicePuffShaders.Sight(
                right: camera.right, up: camera.up, back: simd_cross(camera.right, camera.up),
                cells: cells, at: { seen(thrown + $0 * u.reach.x) }))
        return [
            SIMD4(root, 0),
            SIMD4(world(way), frame.length),
            SIMD4(world(rise), frame.share),
            SIMD4(frame.width, 1.5 * Float(frame.strands), 0, frame.seed),
        ]
            + (0..<LeadPart.places).map {
                SIMD4(frame.lifts[$0], frame.speeds[$0], frame.holds[$0], frame.homes[$0])
            } + VoiceMannerShaders.lanes(manner) + drifting
    }
}
