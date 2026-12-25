import Choreography

/// What the swimmers feel of the body (ADR 0440): the share of the body's forces that reaches
/// a released particle, all times the look's coupling (`FlockUniforms.swimFeel.x`, the panel's
/// Swimmers feel the body), so at 0 the swimmers step as ADR 0433's did. The owner, 2026-12-17,
/// at Aleksi Perälä 0:36: the swimmers seemed to "sit separate" from the body; "yes, more
/// interaction with swimmers".
///
/// The body's density pushed every swimmer out to a shell round it; a swimmer is now drawn in
/// toward the bound's centre, against that push, and feels the orbs, so swimmers gather round
/// and among the form and circle its orbs. It feels the hits as passing pushes: the kick's
/// throw, the snare's, a piano glint's push and a drop's burst and release, each a share of the
/// body's. The gather was set from renders at the owner's moment and on three other tracks, by
/// where the swimmers sit and how many cells they keep.
enum SwimmerFeel {
    /// How hard a swimmer is drawn toward the bound's centre, a share of the body's top speed
    /// a second, and the distance inside which the pull falls with it.
    static let gather: Float = 1.5
    static let gatherNear: Float = 0.3
    /// The shares of the orbs and of each hit.
    static let orbs: Float = 0.3
    static let kick: Float = 0.4
    static let snare: Float = 0.25
    static let glint: Float = 0.4
    static let burst: Float = 0.4

    static let source = """
        // What a swimmer's forces read of the body and the hits, each taken once: the mean
        // momentum and density of six samples a reach round it, past its own cell, and the
        // density's differences across them; the orbs' pull and the part of it round their
        // axes; the shocks' push and light; a drop's release; the snare's throw and place; and
        // the body's flow.
        struct SwimAround {
            float4 mean;
            float3 across;
            float3 orbs;
            float3 spun;
            float3 shock;
            float shocked;
            float4 released;
            float4 snared;
            float2 place;
            float3 flowing;
            float3 hue;
        };

        static SwimAround swimAroundOf(float3 p, uint identity, constant FlockUniforms &u,
                                       constant Shock *shocks,
                                       texture3d<float, access::sample> atlas,
                                       texture3d<float, access::sample> cellFlow,
                                       texture3d<float, access::sample> cellPull,
                                       texture3d<float, access::sample> cellHue,
                                       texture3d<float, access::sample> cellHit) {
            SwimAround out = {0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0};
            // The body's flow, the orbs' pull, spin and hue and a hit's place, read from the
            // steer's cells (ADR 0510).
            float3 at = clamp(densityCellOf(p, u), 0.0, u.grid.x - 1.0);
            float3 cell = (at + 0.5) / u.grid.x;
            float4 flow = cellFlow.sample(gridSampler, cell);
            float4 pull = cellPull.sample(gridSampler, cell);
            float4 hue = cellHue.sample(gridSampler, cell);
            out.flowing = flow.rgb;
            out.orbs = pull.rgb;
            out.spun = float3(flow.a, pull.a, hue.a);
            out.hue = orbsHued(u) > 0u ? hue.rgb : 0.0;
            if (u.swimJoin.x > 0.0 || u.swimMusic.x > 0.0) {
                // The body varies slowly over a reach, so one sample each.
                float3 here = (densityCellOf(p, u) + 0.5) / u.grid.x;
                float3 d = \(SwimmerJoin.reach) * u.reach.x * float3(1.0, 0.0, -1.0);
                float3 step = (densityCellOf(p + d.x, u) - densityCellOf(p, u)) / u.grid.x;
                float4 xs = atlas.sample(gridSampler, here + float3(step.x, 0.0, 0.0));
                float4 xn = atlas.sample(gridSampler, here - float3(step.x, 0.0, 0.0));
                float4 ys = atlas.sample(gridSampler, here + float3(0.0, step.y, 0.0));
                float4 yn = atlas.sample(gridSampler, here - float3(0.0, step.y, 0.0));
                float4 zs = atlas.sample(gridSampler, here + float3(0.0, 0.0, step.z));
                float4 zn = atlas.sample(gridSampler, here - float3(0.0, 0.0, step.z));
                out.mean = (xs + xn + ys + yn + zs + zn) / 6.0;
                out.across = float3(xs.a - xn.a, ys.a - yn.a, zs.a - zn.a);
            }
            if (u.swimFeel.x > 0.0 || u.swimMusic.y > 0.0) {
                out.shock = (1.0 - u.swimMusic.z)
                    * shockPush(p, identity, shocks, out.shocked);
                if (u.release.x > 0.0) out.released = releaseThrow(p, identity, u);
                if (hitPlaced(u)) out.place = slowAt(at, cellHit, u).xy;
                // The snare passes through as through the body, unless it throws the swimmers
                // their own ways (`swimThrown`).
                if (u.swimFeel.w == 0.0) out.snared = snareThrow(p, identity, out.place, u);
            }
            return out;
        }

        // What swimmer `identity` at `p` feels of the body (ADR 0440): `a` the acceleration,
        // `top` the speed the hits add past its top, `hit` their light, `glow` a piano glint's
        // light, whole, as the body's: a light, not a force. Called only while the coupling
        // `u.swimFeel.x` is over 0.
        struct SwimFelt {
            float3 a;
            float top;
            float hit;
            float glow;
        };

        static SwimFelt swimFelt(float3 p, uint identity, SwimAround around,
                                 constant FlockUniforms &u) {
            float c = u.swimFeel.x;
            SwimFelt felt = {float3(0.0), 0.0, 0.0, 0.0};
            // Drawn in toward the body's centre, the bound's.
            float3 from = u.thrown.xyz - p;
            felt.a = c * \(gather) * u.motion.y * from / max(length(from), \(gatherNear));
            felt.a += c * \(Self.orbs) * around.orbs;
            float4 kicked = kickThrow(p, identity, u);
            felt.a += c * \(kick) * kicked.xyz;
            felt.top += c * \(kick) * kicked.w;
            if (u.swimFeel.w == 0.0) {
                felt.a += c * \(snare) * around.snared.xyz;
                felt.top += c * \(snare) * u.snare.w * around.snared.w;
                felt.hit = max(felt.hit, c * \(snare) * snareGlow(p, identity, around.place, u));
            }
            for (uint index = 0; index < 4; index++) {
                float4 note = u.notes[index];
                if (note.w <= 0.0) continue;
                float3 offset = p - note.xyz;
                float3 aside = offset - dot(offset, u.noteShape.xyz) * u.noteShape.xyz;
                float near = note.w * exp(-dot(aside, aside) / (u.noteShape.w * u.noteShape.w));
                felt.a += c * \(glint) * \(FlockRenderer.notePush) * near * aside
                    / max(length(aside), 1e-4);
                if (u.riftPunch.z <= 0.0) felt.glow = max(felt.glow, c * near);
            }
            felt.a += c * \(burst) * (around.shock + around.released.xyz);
            felt.hit = max(felt.hit, c * \(burst) * around.shocked);
            felt.top += c * \(burst) * around.released.w;
            return felt;
        }

        // The snare's throw of the swimmers alone or with the body (`SwimThrow`): each along
        // its own heading, turned aside its own way, its own strength, out and back.
        static float4 swimThrown(float3 p, float3 v, uint identity, constant FlockUniforms &u) {
            if (u.swimFeel.y == 0.0 && u.swimFeel.z == 0.0) return 0.0;
            uint number = uint(u.swimFeel.w);
            float speed = length(v);
            float3 way = (speed > 1e-6 ? v / speed : float3(0.0))
                + \(SwimThrow.aside) * throwTurn(identity * 59u + number * 4111u);
            float strength = throwStrength(p, identity, number * 7883u + 17u);
            return float4(u.swimFeel.y * strength * way, u.swimFeel.z * strength * length(way));
        }

        """
}

/// The snare's throw of the swimmers (ADR 0440, rule 17), when the look's draw has the snare
/// take them (`SnareTarget`): each swimmer is pushed along its own heading, turned aside its
/// own way, as hard as the snare's throw picks (most a little, a few far), then brought back
/// as far as it went, as the kick's throw is, so the cells shoot off and come back. One runs
/// at a time.
struct SwimThrow {
    /// The speed a swimmer of strength 1 is thrown at, at size 1, in radii a second.
    static let speed: Float = 1.2
    /// How far a swimmer's way turns aside from its heading at most, along each axis.
    static let aside: Float = 0.5
    /// The seconds of the push out, the turn back and the fall to rest.
    static let push: Float = 0.04
    static let turn: Float = 0.16
    static let settle: Float = 0.3
    /// The most speed back, as a share of the speed out: as far back as out.
    static let back = (push + turn) / (turn + settle)
    static let seconds = push + turn + settle

    private var running: (age: Float, size: Float)?
    private var count: UInt32 = 0

    /// Starts a throw of `size`, 0 to 1, unless one is running.
    mutating func start(size: Float) {
        guard size > 0, running == nil else { return }
        running = (0, min(size, 1))
        count &+= 1
    }

    mutating func advance(dt: Float) {
        guard var thrown = running else { return }
        thrown.age += dt
        running = thrown.age > Self.seconds ? nil : thrown
    }

    /// The throw's speed by `t` seconds as a share of its most: out over the push, turning
    /// back, then falling to rest, smooth at each end.
    static func given(_ t: Float) -> Float {
        func smooth(_ x: Float) -> Float {
            let x = min(max(x, 0), 1)
            return x * x * (3 - 2 * x)
        }
        if t < push { return smooth(t / push) }
        if t < push + turn { return 1 - (1 + back) * smooth((t - push) / turn) }
        return -back * (1 - smooth((t - push - turn) / settle))
    }

    /// The `swimFeel` lanes past the coupling for a step of `dt`: y the acceleration a swimmer
    /// of strength 1 takes along its way, z the speed it has now, w the throw's number; all 0
    /// with none running.
    func lanes(dt: Float) -> SIMD3<Float> {
        guard let thrown = running, dt > 0 else { return .zero }
        let most = Self.speed * FlockSpace.sphereRadius * thrown.size
        let next = thrown.age + dt
        let now = Self.given(next)
        return SIMD3(
            most * (now - Self.given(thrown.age)) / dt, most * abs(now), Float(count % 4096 + 1))
    }
}
