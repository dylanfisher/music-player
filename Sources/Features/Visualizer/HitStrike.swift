import Choreography
import Log
import Metal
import simd

private let logger = moduleLogger()

/// A hit's pushes between a part's turns (ADR 0586). For `HalfSteer.strikeSeconds` after a kick or
/// a snare each part of the flock is pushed every `HalfSteer.hitTurn`: once at its turn, with every
/// force, and between two turns by this pass, which gives the hit's pushes and light alone. So a
/// hit comes as soon as with turns that short, and the slow forces and the passes after the steer,
/// most of a step's time, keep the long ones. The pass changes velocities and lights; the
/// particles then move on as the parts between turns do (`CarriedFlock`).
///
/// In it are a kick's waves, thump and throw, the thrown body's pull, the snare's throw, the
/// shocks of the orbs and of a burst, the comets, a drop's release of the whole body or of its
/// shell, the breath, the hat's jolt, the swimmers' shoot-off and a leading kick's burst outside
/// the body (`BackgroundAnswerShaders`). A new sudden push of the steer's
/// belongs here and in `HalfSteer.joined`'s `push`s. One the flock's own time holds back takes its
/// share of it (`LocalTimeShaders`), and how each particle answers by what it hears of the music
/// comes after it here too (`ListeningShaders`). A slam, a chain of detonations, a collision, a snap and a rift
/// are passes after the steer, which run over the struck part too (`AfterSteer.sudden`). A flash and
/// a macro-event keep to the turns: the one travels for longer than a hit's first moment, and the
/// other is a slow spring. While anything else sudden runs, the turns shorten instead
/// (`HalfSteer.shortTurn`).
///
/// Code a strike never runs still takes its registers, so each runs in a kernel without the code of
/// the hits idle in it (`StrikeIdle`).
enum HitStrike {
    static let name = "strikeParticles"
    /// The buffer index of the uniforms of the part's own last turn, whose light the strike
    /// replaces.
    static let wasIndex = 24
    /// And of the comets of that turn, whose light it replaces too.
    static let cometsWasIndex = 8

    static let source = """
        constant bool strikeSnare [[function_constant(\(StrikeIdle.constantsIndex))]];
        constant bool strikeHat [[function_constant(\(StrikeIdle.constantsIndex + 1))]];
        constant bool strikeShocks [[function_constant(\(StrikeIdle.constantsIndex + 2))]];
        constant bool strikeComets [[function_constant(\(StrikeIdle.constantsIndex + 3))]];
        constant bool strikeRelease [[function_constant(\(StrikeIdle.constantsIndex + 4))]];
        constant bool strikeHeld [[function_constant(\(StrikeIdle.constantsIndex + 5))]];
        constant bool strikeSwimmers [[function_constant(\(StrikeIdle.constantsIndex + 6))]];
        constant bool strikeAnew [[function_constant(\(StrikeIdle.constantsIndex + 7))]];
        constant bool strikeListens [[function_constant(\(StrikeIdle.constantsIndex + 8))]];

        kernel void strikeParticles(const device float4 *positions [[buffer(0)]],
                                    device float4 *velocities [[buffer(1)]],
                                    constant FlockUniforms &u [[buffer(2)]],
                                    device half4 *lights [[buffer(5)]],
                                    constant Shock *shocks [[buffer(6)]],
                                    constant Comet *comets [[buffer(7)]],
                                    constant Comet *cometsWas [[buffer(\(cometsWasIndex))]],
                                    const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                                    constant FlockUniforms &was [[buffer(\(wasIndex))]],
                                    constant float4 *local
                                        [[buffer(\(LocalTimeShaders.lanesIndex))]],
                                    texture3d<float, access::sample> cellHit
                                        [[texture(\(CellForces.index + 3))]],
                                    texture3d<float, access::sample> freeze
                                        [[texture(\(SpreadingFreezeShaders.beforeIndex))]],
                                    const device uint *hearing
                                        [[buffer(\(ListeningShaders.heldIndex)),
                                          function_constant(strikeListens)]],
                                    constant float4 *listening
                                        [[buffer(\(ListeningShaders.index)),
                                          function_constant(strikeListens)]],
                                    constant float2 &behind
                                        [[buffer(\(CarriedFlock.behindIndex.strike))]],
                                    uint id [[thread_position_in_grid]]) {
            id = turnsAt(id, u);
            if (id >= uint(u.grid.w)) return;
            uint identity = identities[id];
            float4 moving = velocities[id];
            float3 v = moving.xyz;
            // One still `behind` is struck where it is by now, and moves there with its line.
            float3 p = positions[id].xyz + v * secondsBehind(id, behind);
            float dt = u.motion.x;
            float glow;
            float4 waved = waveAt(p, u, glow);
            float hit = 0.0;
            float3 shock = strikeShocks ? shockPush(p, identity, shocks, hit) : 0.0;
            if (u.world.x > 0.0 && worldTakes(identity, positions, velocities, lights, id, u)) {
                // As its own step takes them (ADR 0573).
                velocities[id].xyz = v + (0.5 * waved.xyz + 0.6 * shock + roamBurst(p, identity, u)) * dt;
                return;
            }
            float2 place = (strikeSnare || strikeHat) && hitPlaced(u)
                ? slowAt(clamp(densityCellOf(p, u), 0.0, u.grid.x - 1.0), cellHit, u).xy : 0.0;
            float3 from = canvasIn(p, u) - u.thrown.xyz;
            float r = length(from);
            if (u.thrown.w < 1.0) thrownBound(u.thrown, from, r);
            float edge = edgePatchOf(from, r, u);
            float4 snared = strikeSnare ? snareThrow(p, identity, place, u) : 0.0;
            float4 thrown = kickThrow(p, identity, u);
            float4 released = strikeRelease && u.release.x > 0.0 ? releaseThrow(p, identity, u) : 0.0;
            float lit = strikeSnare ? snareGlow(p, identity, place, u) : 0.0;
            // The light it has holds the light of its last turn's hits, there.
            float3 there = p - v * dt;
            float dimmed;
            float4 wavedWas = waveAt(there, was, dimmed);
            // Of the hits it still has from then, a throw's pick of it is the same, so only their
            // sizes differ.
            float litWas = !strikeSnare ? 0.0
                : strikeAnew ? snareGlow(there, identity, place, was)
                : lit * was.snare.z / max(u.snare.z, 1e-9);
            bool jolted = strikeHat && hatShare(identity, place.y, u) > 0.0;
            bool joltedWas = strikeHat
                && (strikeAnew ? hatShare(identity, place.y, was) > 0.0 : jolted && was.hat.z > 0.0);
            float3 jolt = jolted ? hatJolt(identity, u) : 0.0;
            float jump = jolted ? u.hat.w : 0.0;
            waved = float4(waved.xyz + u.kick.y * p, u.kick.w * waved.w + abs(u.kick.z) * length(p));
            // The speed each hit adds past the top now, and did at its last turn: the waves, thump
            // and hat, the throw's burst, the snare and the release.
            float4 now = float4(waved.w + jump, u.kickThrow.y, u.snare.w * snared.w, released.w);
            float jumpWas = joltedWas ? was.hat.w : 0.0;
            float4 then = float4(
                was.kick.w * wavedWas.w + abs(was.kick.z) * length(p) + jumpWas, was.kickThrow.y,
                !strikeSnare ? 0.0 : was.snare.w
                    * (strikeAnew ? snareThrow(there, identity, place, was).w
                                  : snared.w * was.snare.y / max(u.snare.y, 1e-9)),
                !strikeRelease || was.release.x <= 0.0 ? 0.0
                    : strikeAnew ? releaseThrow(there, identity, was).w
                    : released.w * was.release.y / max(u.release.y, 1e-9));
            float thrownWas = strikeAnew ? kickThrow(there, identity, was).w
                : thrown.w * was.kickThrow.y / max(u.kickThrow.y, 1e-9);
            // The comets, which pass the swimmers by.
            float3 passed = 0.0;
            float head = 0.0;
            float headWas = 0.0;
            float3 push;
            float lift;
            float liftWas;
            float own;
            float struckWas = float(lights[id].a);
            float struck = struckWas * u.hits.x;
            float speed = length(v);
            float2 breathed = pulseOut(p, u);
            bool swimmer = strikeSwimmers && swims(identity, u);
            if (swimmer) {
                // The shares of each hit a swimmer takes (`swimFelt`, `swimMusicOf`).
                float c = u.swimFeel.x;
                float drums = u.swimMusic.y * edge
                    * (\(SwimmerMusicShaders.ownLeast)
                       + \(SwimmerMusicShaders.ownMost - SwimmerMusicShaders.ownLeast)
                           * random01((identity * 0x2C1B3C6Du) ^ \(SwimmerMusicShaders.salt)u));
                float rest = drums * (1.0 - \(SwimmerFeel.kick) * c);
                float burst = rest * \(SwimmerMusicShaders.burst);
                float loose = c * \(SwimmerFeel.burst) + rest;
                float share = u.swimFeel.w == 0.0
                    ? c * \(SwimmerFeel.snare) + drums * (1.0 - \(SwimmerFeel.snare) * c) : 0.0;
                float4 shot = c > 0.0 ? swimThrown(p, v, identity, u) : 0.0;
                push = drums * (waved.xyz + breathed.x * p + jolt)
                    + c * \(SwimmerFeel.kick) * thrown.xyz + share * snared.xyz
                    + burst * u.kickThrow.x * v / max(speed, 1e-6)
                    + loose * (released.xyz + shock) + shot.xyz;
                float4 of = float4(drums, burst, share, loose);
                float thrownShare = c * \(SwimmerFeel.kick);
                lift = dot(of, now) + thrownShare * thrown.w + shot.w;
                liftWas = dot(of, then) + thrownShare * thrownWas
                    + (c > 0.0 ? swimThrown(there, v, identity, was).w : 0.0);
                own = swimTopShare * u.softSpeed.z;
                if (swimShot(p, u)) {
                    push += u.swim.y * v / max(speed, 1e-6);
                    lift += u.swim.w;
                    liftWas += was.swim.w;
                }
                struck = max(struck, saturate(max(
                    u.swimMusic.y * max(glow, hit),
                    u.swimFeel.w == 0.0 ? c * \(SwimmerFeel.snare) * lit : 0.0)));
                struck = max(struck, saturate(c * \(SwimmerFeel.burst) * hit));
                glow = dimmed = 0.0;
            } else {
                if (strikeComets) {
                    cometPush(p, comets, 1.0, passed, hit, head);
                    float3 unused = 0.0;
                    float past = 0.0;
                    cometPush(there, cometsWas, 0.0, unused, past, headWas);
                }
                struck = max(struck, saturate(hit));
                push = passed + edge * (waved.xyz + thrown.xyz + shock) + breathed.x * p + jolt
                    + u.thrownPull.xyz + snared.xyz + released.xyz;
                float4 of = float4(edge, 0.0, 1.0, 1.0);
                lift = dot(of, now) + edge * thrown.w + u.kick.w * u.thrownPull.w
                    + breathed.y;
                liftWas = dot(of, then) + edge * thrownWas + was.kick.w * was.thrownPull.w
                    + pulseOut(p, was).y;
                own = u.motion.y * densityDragOf(moving.w, u) * (1.0 + u.hits.y * struck);
                glow = max(max(max(glow, lit), head), jolted ? u.hat.z : 0.0);
                dimmed = max(max(max(dimmed, litWas), headWas), joltedWas ? was.hat.z : 0.0);
            }
            // Under the steer's own limits. A shape or the body round a swimmer may raise its top,
            // which isn't worked out here: the speed it had is held to it, so its top is at least
            // that and what the hits have added since.
            bool soft = u.limits.y > 0.5;
            float pace = soft ? u.softSpeed.y : 1.0;
            float top = max(own + lift, speed / pace + lift - liftWas);
            if (soft) {
                float lifted = swimmer ? 1.0 : (1.0 + u.hits.y * struck) * u.softSpeed.w;
                v = softSpeed(v, push, 0.0, top, 0.0, softCeiling(positions[id].w, lifted, u),
                              struck, dt, u);
            } else {
                v += push * dt;
                v *= min(1.0, top / max(length(v), 1e-6));
            }
            // A crash's shell, past any limit, as its own pass throws it.
            if (strikeRelease && u.release.z > 0.0) {
                shellThrown(there, v, max(shellShare(there, identity, swimmer, u), 0.0),
                            released.xyz, u);
            }
            // One held takes its share of it, as of a turn's push (`localTimed`), and the hit's own
            // light frees it.
            float share = strikeHeld ? localShare(p, identity, struck, local, freeze, u) : 1.0;
            if (strikeHeld) v = mix(moving.xyz, v, share);
            // Its light as `particleLight` and the steer make it, by what changed.
            float3 light = float3(lights[id].rgb);
            float brightest = max(light.r, max(light.g, light.b));
            float more = u.flock.w * (struck - struckWas) + 0.25 * (glow - dimmed);
            if (more > 0.0) {
                light = washed(light, saturate(more), u.tint.x, float3(brightest), false);
            }
            light *= (1.0 + u.hits.z * struck + glow) / (1.0 + u.hits.z * struckWas + dimmed);
            if (!swimmer) {
                float whole = u.motion.y * pace;
                light *= (0.4 + 1.2 * saturate(length(v) / whole))
                    / (0.4 + 1.2 * saturate(speed / whole));
            }
            lights[id] = half4(half3(light), half(struck));
            // What it hears of the music answers the hit after it, as at its turn (ADR 0640).
            if (strikeListens && !swimmer
                && !(u.world.x > 0.0 && worldGoes(identity, p, moving.xyz, u))) {
                float3 answered = v;
                listened(p, answered, identity, hearing[id], u, listening);
                v = strikeHeld ? mix(v, answered, share) : answered;
            }
            velocities[id].xyz = v;
        }

        """
}

/// The hits idle in a strike, now and at the part's last turn, whose code it can do without
/// (`KernelsOnAsk`). A kick alone is most strikes, and with the code of every other hit in it took
/// 2.5 times as long (ADR 0613).
struct StrikeIdle: OptionSet, Hashable, Sendable {
    var rawValue: UInt16

    static let snare = StrikeIdle(rawValue: 1)
    static let hat = StrikeIdle(rawValue: 2)
    /// The shocks of the orbs and of a burst.
    static let shocks = StrikeIdle(rawValue: 4)
    static let comets = StrikeIdle(rawValue: 8)
    /// A drop's release, of the whole body or of its shell.
    static let release = StrikeIdle(rawValue: 16)
    /// The flock's own time, which holds none of it back.
    static let held = StrikeIdle(rawValue: 32)
    static let swimmers = StrikeIdle(rawValue: 64)

    /// The part's last turn had the same kick, snare, hat and release as now, or none, so what they
    /// gave it then is what they give it now by their sizes, not worked out again.
    static let anew = StrikeIdle(rawValue: 128)

    /// How each particle answers by what it hears of the music (`ListeningShaders`).
    static let listening = StrikeIdle(rawValue: 256)

    /// Every one, in the order of the kernel's constants from `strikeSnare`.
    static let groups: [StrikeIdle] = [
        .snare, .hat, .shocks, .comets, .release, .held, .swimmers, .anew,
        .listening,
    ]
    static let constantsIndex = AfterSteer.constantsIndex + AfterSteer.passes.count + 1

    /// The kernel's constants, by index: 1 for a hit whose code is in it. None has the lumps' code
    /// (`pulseOut`), which the turns give.
    var code: [Int: UInt32] {
        var code: [Int: UInt32] = [SteerIdle.lumpsIndex: 0]
        for (index, group) in Self.groups.enumerated() {
            code[Self.constantsIndex + index] = contains(group) ? 0 : 1
        }
        return code
    }

    init(rawValue: UInt16) { self.rawValue = rawValue }

    /// Those idle in `strike` with the `shocks` and `comets` of the step, with the flock's own time
    /// running if it `holds`, and what the particles hear if it `listens`: each by the tests its own
    /// code makes in the kernel.
    init(
        _ strike: HalfSteer.Strike, shocks: [Shock], comets: [Comet], holds: Bool, listens: Bool
    ) {
        self = []
        let both = [strike.u, strike.was]
        if both.allSatisfy({ $0.snare.x == 0 && $0.snare.y == 0 && $0.snare.z <= 0 }) {
            insert(.snare)
        }
        if both.allSatisfy({ $0.hat.z <= 0 }) { insert(.hat) }
        if shocks.allSatisfy({ $0.shape.z <= 0 || $0.shape.w > 0 }) { insert(.shocks) }
        // One past its flight still swirls.
        if (comets + strike.comets).allSatisfy({ $0 == .none }) { insert(.comets) }
        if both.allSatisfy({ $0.release.x <= 0 && $0.release.z <= 0 }) { insert(.release) }
        if !holds { insert(.held) }
        if !listens { insert(.listening) }
        if both.allSatisfy({ $0.swim.x <= 0 }) { insert(.swimmers) }
        let (u, was) = (strike.u, strike.was)
        if was.kickThrow == .zero || was.kickThrow.w == u.kickThrow.w,
            was.snare == .zero || was.snareWay.w == u.snareWay.w,
            was.hat == .zero || was.hat.y == u.hat.y,
            was.release == .zero || was.release.w == u.release.w
        {
            insert(.anew)
        }
    }

    /// The kernels, each compiled the first time a strike has its set. `compile` as `KernelsOnAsk`
    /// takes it.
    static func kernels(
        waits: Bool = false, _ compile: @escaping KernelsOnAsk<StrikeIdle>.Compile
    ) -> KernelsOnAsk<StrikeIdle> {
        KernelsOnAsk(waits: waits, compile: compile) { idle, error in
            logger.error(
                """
                the strike without \(idle.rawValue, privacy: .public) didn't compile, so the whole \
                one runs: \(error, privacy: .public)
                """)
        }
    }
}

extension FlockRenderer {
    /// The strike of the step on the steer's encoder, its buffers and textures bound, before the
    /// list and the parts that move on; nothing where no part has one.
    func encodeStrike(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard !halfSteer.struck.isEmpty else { return }
        let length = MemoryLayout<FlockUniforms>.stride
        bindLocalTime(encoder, steering)
        for strike in halfSteer.struck {
            var was = strike.was
            Self.bind(strike.u, encoder)
            encoder.setBytes(&was, length: length, index: HitStrike.wasIndex)
            setBehind(encoder, carried.behind, index: CarriedFlock.behindIndex.strike)
            encoder.setLanes(strike.comets.flyingFirst, index: HitStrike.cometsWasIndex)
            bindListening(encoder, seconds: strike.u.motion.x)
            guard let pipeline = strikeKernel(strike, steering) else { continue }
            encoder.setComputePipelineState(pipeline)
            dispatch(encoder, pipeline, threads: HalfSteer.partThreads(strike.u))
            let passes = passesAfterSteer(strike.u)
            if !passes.isDisjoint(with: .sudden) {
                encodeList(encoder, strike.u)
                if passes.contains(.localTime) { encodeShares(encoder, strike.u) }
                encodeSudden(
                    passes.intersection([.sudden, .world, .localTime]), encoder, strike.u,
                    strikes: true)
            }
        }
        Self.bind(steering, encoder)
    }

    /// The kernel without the code of the hits idle in `strike`, the whole one until it is compiled
    /// or if it failed. Its compile waits for the steer's.
    private func strikeKernel(_ strike: HalfSteer.Strike, _ steering: FlockUniforms)
        -> MTLComputePipelineState?
    {
        let whole = pipelines.optional[.strikeParticles]
        guard !halfSteer.strikesWhole, pipelines.steers.isSettled else { return whole }
        let idle = StrikeIdle(
            strike, shocks: shocks, comets: comets, holds: localTime.runs(steering, direction),
            listens: listens)
        return pipelines.strikes.pipeline(idle) ?? whole
    }
}
