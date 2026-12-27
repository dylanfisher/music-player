import Choreography
import Log
import Metal

private let logger = moduleLogger()

/// The passes after the steer that run in a frame, which one kernel takes in their order (ADR
/// 0526): each on its own reads and writes the whole flock, about 0.2 ms at 4M particles
/// whatever it does. The kernel is specialized for the set by function constants, so the code
/// of a pass that doesn't run is not in it. A pass alone is the same kernel with its set of one
/// (`FlockOptionalPipelines`), so it steps the same to the rounding whichever others run, on one
/// kernel or each on its own (ADR 0569).
struct AfterSteer: OptionSet, Hashable, Sendable {
    var rawValue: UInt32

    static let shell = AfterSteer(rawValue: 1 << 0)
    static let rifts = AfterSteer(rawValue: 1 << 1)
    static let split = AfterSteer(rawValue: 1 << 2)
    static let cannon = AfterSteer(rawValue: 1 << 3)
    /// In place of the outline, whose change it takes over.
    static let growth = AfterSteer(rawValue: 1 << 4)
    static let outline = AfterSteer(rawValue: 1 << 5)
    static let rings = AfterSteer(rawValue: 1 << 6)
    static let variety = AfterSteer(rawValue: 1 << 7)
    static let light = AfterSteer(rawValue: 1 << 8)
    /// The flash's light on the particles, over the field `FlashField.encode` steps.
    static let flash = AfterSteer(rawValue: 1 << 9)
    static let hardForms = AfterSteer(rawValue: 1 << 10)
    static let detonation = AfterSteer(rawValue: 1 << 11)
    static let dropAct = AfterSteer(rawValue: 1 << 12)
    static let bass = AfterSteer(rawValue: 1 << 13)
    /// The leading line's part (ADR 0557) and what a voice's syllables let go of it (ADR 0609).
    static let lead = AfterSteer(rawValue: 1 << 14)
    /// What a slowed particle's own time takes back of the step (ADR 0547), after every push.
    static let localTime = AfterSteer(rawValue: 1 << 15)
    /// The slam (ADR 0562), before the flock's own time.
    static let slam = AfterSteer(rawValue: 1 << 16)
    /// The collision and the snap (ADR 0566), of which one runs at a time.
    static let collision = AfterSteer(rawValue: 1 << 17)
    static let snap = AfterSteer(rawValue: 1 << 18)
    /// Not a pass: the others leave alone the particles out in the larger world (ADR 0573). Code of
    /// its own, since even a branch not taken moved the others' rounding.
    static let world = AfterSteer(rawValue: 1 << 19)
    /// The flyby's pull (ADR 0577).
    static let flyby = AfterSteer(rawValue: 1 << 20)

    /// The color each particle was handed (ADR 0588), before the flash, over `PigmentField`'s steps.
    static let pigment = AfterSteer(rawValue: 1 << 21)
    /// A solo piano's notes (ADR 0593), before the flock's own time, which it wakes its places from.
    static let notes = AfterSteer(rawValue: 1 << 22)
    /// How each particle answers a push by what it hears of the music (ADR 0640), before the flock's
    /// own time.
    static let listening = AfterSteer(rawValue: 1 << 23)

    /// Every pass in the order they run, that of the kernel's constants, with its own pipeline.
    static let passes: [(pass: AfterSteer, kernel: FlockOptionalKernel)] = [
        (.shell, .releaseShellParticles), (.rifts, .riftParticles), (.split, .splitParticles),
        (.cannon, .cannonParticles), (.growth, .growParticles),
        (.outline, .outlineParticles),
        (.rings, .ringSpreadParticles), (.variety, .formVarietyParticles),
        (.light, .lightFormations), (.pigment, .pigmentParticles), (.flash, .flashParticles),
        (.hardForms, .hardFormParticles),
        (.detonation, .detonateParticles), (.dropAct, .dropActParticles),
        (.bass, .bassParticles), (.lead, .leadParticles), (.slam, .slamParticles),
        (.collision, .collideParticles), (.snap, .snapParticles),
        (.flyby, .flybyParticles), (.notes, .pianoNoteParticles),
        (.listening, .listenParticles), (.localTime, .localTimeParticles),
    ]

    /// The hits among them that run over a struck part too (`HitStrike`), whose own kernel gives
    /// what the particles hear.
    static let sudden: AfterSteer = [.rifts, .detonation, .slam, .collision, .snap]

    /// The first of the kernel's constants, `afterShell`, past the steer's; the rest after it.
    static let constantsIndex = FlockPipelines.steerPairIndex + 2
    static let name = "afterSteerParticles"

    /// How many passes are in the set.
    var count: Int { rawValue.nonzeroBitCount }

    /// The passes of the set that run as a kernel of their own ahead of the rest, or none: the
    /// ones up to the cannon, where a rift, a split or a cannon shares a frame with a composition
    /// or the rings (ADR 0534). One kernel then holds more values
    /// that are the same for every particle than the GPU keeps, and each particle works the
    /// rest out again: at 4M particles two kernels take 0.1 to 0.4 ms less.
    var ahead: AfterSteer {
        guard !isDisjoint(with: [.rifts, .split, .cannon]),
            !isDisjoint(with: [.growth, .rings, .variety])
        else { return [] }
        return intersection([.shell, .rifts, .split, .cannon, .world])
    }

    /// The kernel's function constants for the set, by index, a flag as 0 or 1.
    var code: [Int: UInt32] {
        var code: [Int: UInt32] = [:]
        for (index, entry) in Self.passes.enumerated() {
            code[Self.constantsIndex + index] = contains(entry.pass) ? 1 : 0
        }
        code[Self.constantsIndex + Self.passes.count] = contains(.world) ? 1 : 0
        return code
    }

    /// The last frame's kernels, so a frame with the same sets as the one before takes no lock.
    struct Pick {
        /// Runs the passes one by one, for the tests and the perf lane to hold the two apart.
        var isOff = false
        /// Those of `AfterSteer.ahead`, the rest, and the hits that a strike gave a share of.
        fileprivate(set) var ahead = Set()
        fileprivate(set) var rest = Set()
        fileprivate(set) var sudden = Set()
        /// The light on the flocks that live by themselves (ADR 0629).
        var tempered = Set()
    }

    struct Set {
        fileprivate var passes: AfterSteer = []
        fileprivate(set) var pipeline: MTLComputePipelineState?
    }

    /// The passes' kernels, each compiled the first time a frame has its set. `compile` as
    /// `KernelsOnAsk` takes it.
    static func kernels(
        waits: Bool = false, _ compile: @escaping KernelsOnAsk<AfterSteer>.Compile
    ) -> KernelsOnAsk<AfterSteer> {
        KernelsOnAsk(waits: waits, compile: compile) { passes, error in
            logger.error(
                """
                the passes after the steer \(passes.rawValue, privacy: .public) didn't compile \
                as one, so they run one by one: \(error, privacy: .public)
                """)
        }
    }

    static let source = """
        constant bool afterShell [[function_constant(\(constantsIndex))]];
        constant bool afterRifts [[function_constant(\(constantsIndex + 1))]];
        constant bool afterSplit [[function_constant(\(constantsIndex + 2))]];
        constant bool afterCannon [[function_constant(\(constantsIndex + 3))]];
        constant bool afterGrowth [[function_constant(\(constantsIndex + 4))]];
        constant bool afterOutline [[function_constant(\(constantsIndex + 5))]];
        constant bool afterRings [[function_constant(\(constantsIndex + 6))]];
        constant bool afterVariety [[function_constant(\(constantsIndex + 7))]];
        constant bool afterLight [[function_constant(\(constantsIndex + 8))]];
        constant bool afterPigment [[function_constant(\(constantsIndex + 9))]];
        constant bool afterFlash [[function_constant(\(constantsIndex + 10))]];
        constant bool afterHardForms [[function_constant(\(constantsIndex + 11))]];
        constant bool afterDetonation [[function_constant(\(constantsIndex + 12))]];
        constant bool afterDropAct [[function_constant(\(constantsIndex + 13))]];
        constant bool afterBass [[function_constant(\(constantsIndex + 14))]];
        constant bool afterLead [[function_constant(\(constantsIndex + 15))]];
        constant bool afterSlam [[function_constant(\(constantsIndex + 16))]];
        constant bool afterCollision [[function_constant(\(constantsIndex + 17))]];
        constant bool afterSnap [[function_constant(\(constantsIndex + 18))]];
        constant bool afterFlyby [[function_constant(\(constantsIndex + 19))]];
        constant bool afterNotes [[function_constant(\(constantsIndex + 20))]];
        constant bool afterListening [[function_constant(\(constantsIndex + 21))]];
        // Those that read what a particle hears.
        constant bool afterHearing = afterBass || afterListening;
        constant bool afterLocalTime [[function_constant(\(constantsIndex + 22))]];
        constant bool afterWorld [[function_constant(\(constantsIndex + 23))]];
        constant bool afterReadsLight = afterRifts || afterLight || afterPigment || afterFlash
            || afterLead;
        constant bool afterWritesLight = afterRifts || afterLight || afterPigment || afterFlash
            || afterLead;

        // A particle's place and velocity, which each pass below takes and gives back by
        // value: by reference, every call wrote them to memory and read them again.
        struct ParticleStep {
            float3 place;
            float3 v;
        };
        struct RiftStep {
            ParticleStep at;
            half4 light;
        };

        static ParticleStep shellStep(ParticleStep at, uint identity, bool swimmer,
                                      constant FlockUniforms &u) {
            float share = shellShare(at.place, identity, swimmer, u);
            if (share > 0.0) {
                shellThrown(at.place, at.v, share, releaseThrow(at.place, identity, u).xyz, u);
            }
            return at;
        }

        static RiftStep riftStep(ParticleStep at, half4 light, uint identity,
                                 constant FlockUniforms &u) {
            riftPushed(at.place, at.v, light, identity, u);
            return { at, light };
        }

        static ParticleStep splitStep(ParticleStep at, float density, uint identity,
                                      constant FlockUniforms &u, constant float4 *split,
                                      texture3d<float, access::sample> holdField) {
            splitApart(at.place, at.v, density, identity, u, split, holdField);
            return at;
        }

        static ParticleStep cannonStep(ParticleStep at, uint identity, bool swimmer,
                                       constant FlockUniforms &u, constant float4 *cannon) {
            cannonMoved(at.place, at.v, identity, swimmer, u, cannon);
            return at;
        }

        static float3 growthStep(float4 stored, float3 v, bool swimmer,
                                 constant FlockUniforms &u) {
            if (swimmer) swimmerGrown(stored, v, u);
            else bodyGrown(stored, v, u);
            return v;
        }

        static ParticleStep outlineStep(ParticleStep at, float number, constant FlockUniforms &u) {
            if (strandFrees(canvasIn(at.place, u) - u.thrown.xyz, number, u)) return at;
            outlined(at.place, at.v, number, u);
            return at;
        }

        static ParticleStep ringsStep(ParticleStep at, uint identity, constant FlockUniforms &u) {
            ringsSpread(at.place, at.v, identity, u);
            return at;
        }

        static ParticleStep varietyStep(ParticleStep at, float number, uint identity,
                                        constant FlockUniforms &u,
                                        constant FormVarietyUniforms &variety) {
            formVaried(at.place, at.v, number, identity, u, variety);
            return at;
        }

        static ParticleStep hardFormStep(ParticleStep at, uint identity,
                                         constant FlockUniforms &u, constant float4 *forms) {
            formHeld(at.place, at.v, identity, u, forms);
            return at;
        }

        static ParticleStep detonationStep(ParticleStep at, uint identity,
                                           constant FlockUniforms &u,
                                           const device Chain &chain) {
            detonated(at.place, at.v, identity, u, chain);
            return at;
        }

        static ParticleStep dropActStep(ParticleStep at, float density, uint identity,
                                        constant FlockUniforms &u, constant float4 *act) {
            dropActed(at.place, at.v, density, identity, u, act);
            return at;
        }

        static ParticleStep bassStep(ParticleStep at, float density, uint identity, uint held, bool swimmer,
                                     constant FlockUniforms &u, constant float4 *lumps) {
            bassHeaved(at.place, at.v, density, identity, held, swimmer, u, lumps);
            return at;
        }

        static RiftStep leadStep(ParticleStep at, half4 light, float number, uint identity, bool leads,
                                 constant FlockUniforms &u, constant float4 *lead) {
            float2 puffed = puffsDrift(at.place, at.v, number, identity, u, lead + \(VoicePuffShaders.first));
            LimbPlace limb;
            if (leads && u.motion.x > 0.0 && lead[\(VoicePuffShaders.first)].y > 0.0
                && limbAt(at.place, identity, u, lead, limb)) {
                leadLed(at.place, at.v, limb, u, lead, puffed.x);
                sungShaped(at.place, at.v, light, limb, identity, u, lead, puffed.x);
            }
            roomMade(at.place, at.v, identity, u, lead);
            if (puffed.y > 0.0) light.rgb *= half(puffLift(at.place, puffed.y, u));
            return { at, light };
        }

        static ParticleStep slamStep(ParticleStep at, uint identity, constant FlockUniforms &u,
                                     constant float4 *slam) {
            slammed(at.place, at.v, identity, u, slam);
            return at;
        }

        static ParticleStep collisionStep(ParticleStep at, uint identity,
                                          constant FlockUniforms &u, constant float4 *hit) {
            collided(at.place, at.v, identity, u, hit);
            return at;
        }

        static ParticleStep snapStep(ParticleStep at, uint identity, constant FlockUniforms &u,
                                     constant float4 *snap) {
            snapped(at.place, at.v, identity, u, snap);
            return at;
        }

        static ParticleStep flybyStep(ParticleStep at, uint identity, constant FlockUniforms &u,
                                      constant float4 *flyby) {
            flownPast(at.place, at.v, identity, u, flyby);
            return at;
        }

        static ParticleStep notesStep(ParticleStep at, uint identity, constant FlockUniforms &u) {
            noteDriven(at.place, at.v, identity, u);
            return at;
        }

        static ParticleStep listenStep(ParticleStep at, uint identity, uint held,
                                       constant FlockUniforms &u, constant float4 *lanes) {
            listened(at.place, at.v, identity, held, u, lanes);
            return at;
        }

        static ParticleStep localTimeStep(ParticleStep at, float3 was, half4 held) {
            localTimed(at.place, at.v, was, held);
            return at;
        }

        // The passes after the steer that run in a frame, in their order. A swimmer takes the
        // shell's by the share of a burst it feels, the cannon's in a showing of theirs, the
        // growth, the slam, the collision, the snap, the flyby and the light. The compiler shares
        // arithmetic between the passes, so a pass's last bit hangs on which others run (ADR 0569).
        kernel void \(name)(
            device float4 *positions [[buffer(0)]], device float4 *velocities [[buffer(1)]],
            constant FlockUniforms &u [[buffer(2)]],
            const device float4 *previous [[buffer(4), function_constant(afterLocalTime)]],
            device half4 *lights [[buffer(5), function_constant(afterReadsLight)]],
            constant FormVarietyUniforms &variety
                [[buffer(\(FormVariety.uniformsIndex)), function_constant(afterVariety)]],
            constant float4 *split
                [[buffer(\(CellSplitShaders.index)), function_constant(afterSplit)]],
            constant float4 *cannon
                [[buffer(\(CannonShaders.index)), function_constant(afterCannon)]],
            constant float4 *forms
                [[buffer(\(HardFormShaders.index)), function_constant(afterHardForms)]],
            const device Chain &chain
                [[buffer(\(DensePockets.index)), function_constant(afterDetonation)]],
            constant float4 *act
                [[buffer(\(DropActShaders.index)), function_constant(afterDropAct)]],
            constant float4 *lumps
                [[buffer(\(BassNoteShaders.index)), function_constant(afterBass)]],
            constant float4 *lead
                [[buffer(\(LeadPartShaders.index)), function_constant(afterLead)]],
            constant float4 *slam
                [[buffer(\(SlamShaders.index)), function_constant(afterSlam)]],
            constant float4 *collision
                [[buffer(\(CollisionShaders.index)), function_constant(afterCollision)]],
            constant float4 *snap
                [[buffer(\(SnapShaders.index)), function_constant(afterSnap)]],
            constant float4 *flyby
                [[buffer(\(FlybyShaders.index)), function_constant(afterFlyby)]],
            const device uint *hearing
                [[buffer(\(ListeningShaders.heldIndex)), function_constant(afterHearing)]],
            constant float4 *listening
                [[buffer(\(ListeningShaders.index)), function_constant(afterListening)]],
            const device half4 *kept
                [[buffer(\(LocalTimeShaders.index)), function_constant(afterLocalTime)]],
            const device uint *pigments
                [[buffer(\(PigmentField.heldIndex)), function_constant(afterPigment)]],
            constant float4 *pigmentLanes
                [[buffer(\(PigmentField.lanesIndex)), function_constant(afterPigment)]],
            device uint *held [[buffer(\(FlashField.heldIndex)), function_constant(afterFlash)]],
            texture3d<float, access::sample> holdField
                [[texture(8), function_constant(afterSplit)]],
            texture3d<float, access::sample> flashGrid
                [[texture(\(FlashField.stateIndices.grid)), function_constant(afterFlash)]],
            const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
            const device uint *packed [[buffer(\(PackedFlock.index))]],
            uint index [[thread_position_in_grid]]) {
            uint drawn = uint(u.grid.w);
            uint id = u.dense.w > 0.0 ? listedAt(index, packed, drawn) : index;
            if (id >= drawn) return;
            uint identity = identities[id];
            bool swimmer = u.swim.x > 0.0 && swims(identity, u);
            float4 stored = positions[id];
            float4 moving = velocities[id];
            // One out in the larger world, or leaving for it, is left alone (ADR 0573).
            // A flyby draws some out fast that no hit lights, which are the flock's until they are
            // past the edge.
            if (afterWorld && (afterFlyby ? worldFar(identity, stored.xyz, u)
                                          : worldGoes(identity, stored.xyz, moving.xyz, u))) return;
            half4 light = 0.0h;
            if (afterReadsLight) light = lights[id];
            ParticleStep at = { stored.xyz, moving.xyz };
            if (afterShell) at = shellStep(at, identity, swimmer, u);
            if (afterRifts && !swimmer) {
                RiftStep pushed = riftStep(at, light, identity, u);
                at = pushed.at;
                light = pushed.light;
            }
            if (afterSplit && !swimmer) at = splitStep(at, moving.w, identity, u, split, holdField);
            if (afterCannon) at = cannonStep(at, identity, swimmer, u, cannon);
            if (afterGrowth) at.v = growthStep(float4(at.place, stored.w), at.v, swimmer, u);
            if (afterOutline && !swimmer) at = outlineStep(at, stored.w, u);
            if (afterRings && !swimmer) at = ringsStep(at, identity, u);
            if (afterVariety && !swimmer) at = varietyStep(at, stored.w, identity, u, variety);
            if (afterLight) light = formationRelit(light, at.place, moving.w, u);
            if (afterPigment) light = pigmented(light, pigments[id], u, pigmentLanes);
            if (afterFlash) {
                light = flashedLight(light, float4(at.place, stored.w), at.v, id, u, held,
                                     flashGrid);
            }
            if (afterHardForms && !swimmer && formSettles(identity)) {
                at = hardFormStep(at, identity, u, forms);
            }
            if (afterDetonation) at = detonationStep(at, identity, u, chain);
            if (afterDropAct) at = dropActStep(at, moving.w, identity, u, act);
            if (afterBass) at = bassStep(at, moving.w, identity, hearing[id], swimmer, u, lumps);
            if (afterLead) {
                bool leads = !swimmer || u.voiceShape.w > 0.0;
                RiftStep led = leadStep(at, light, stored.w, identity, leads, u, lead);
                at = led.at;
                light = led.light;
            }
            if (afterSlam) at = slamStep(at, identity, u, slam);
            if (afterCollision) at = collisionStep(at, identity, u, collision);
            if (afterSnap) at = snapStep(at, identity, u, snap);
            if (afterFlyby) at = flybyStep(at, identity, u, flyby);
            if (afterNotes) at = notesStep(at, identity, u);
            if (afterListening && !swimmer) at = listenStep(at, identity, hearing[id], u, listening);
            if (afterLocalTime) {
                // A strike's particles move on after it, so it holds back their velocities alone.
                float3 was = u.dense.z < u.motion.x ? previous[id].xyz : stored.xyz;
                at = localTimeStep(at, was, kept[id]);
            }
            positions[id] = float4(at.place, stored.w);
            velocities[id] = float4(at.v, moving.w);
            if (afterWritesLight) lights[id] = light;
        }

        """
}

extension ReleaseShell {
    /// The shell's source and the kernel of every pass after the steer, one piece of the steer
    /// pass's: one more there is past what the compiler type-checks in time.
    static let withAfterSteer =
        source + LightDrainField.source + BackgroundAnswerShaders.source + LargerWorldGrid.source
        + (FuzzHome.source + TemperShaders.source + ShoalShaders.source
            + ListeningShaders.source + FormSpreadShaders.source + CirclingShaders.source
            + FlockPlacesCount.source + CarriedLightShaders.source + TurnGlintShaders.source)
        + HitStrike.source + AfterSteer.source
}

extension FlockRenderer {
    /// What runs on the steer's encoder after the steer: a crash's shell (ADR 0471),
    /// the rifts (ADR 0499), a split body's forces (ADR 0509), the cannon's
    /// (ADR 0511), a composition's growth (ADR 0525) or the bound's outline (ADR 0462), the rings'
    /// stack, the forms' variety, the older formations' light (ADR 0298), the pigments (ADR 0588),
    /// the flash (ADR 0460), the hard forms (ADR 0514), a chain of detonations (ADR 0540), a drop's act (ADR 0543), the
    /// bass's notes (ADR 0542), the leading line's part (ADR 0557), a slam (ADR 0562), a collision or a snap
    /// (ADR 0566), a flyby (ADR 0577), a solo piano's notes (ADR 0593) and the flock's own time (ADR 0547), in that order, and after them the
    /// streaks a change of speed leaves (ADR 0589). Two or more run as
    /// one kernel once it is compiled, or as two where that is faster (`AfterSteer.ahead`), and one
    /// by one until then or if it failed, to the bit the same. The flash's field steps first: it
    /// reads the density alone, and steps by `whole`, the whole step's uniforms, where `steering`
    /// is a half's.
    func encodeAfterSteer(
        _ encoder: MTLComputeCommandEncoder, _ stepped: FlockUniforms, whole: FlockUniforms
    ) {
        let steering = TemperField.listed(stepped)
        if steering.dense.w != stepped.dense.w { Self.bind(steering, encoder) }
        encodeFuzz(encoder, steering)
        swarmGrid.flash.drain.encode(
            encoder, self, atlas: atlas, steering: steering, whole: whole,
            kick: SIMD4(events.newWave ?? .zero, direction?.lightDrain ?? 0),
            strobe: direction?.strobeDrain ?? .zero)
        var passes = passesAfterSteer(steering)
        if passes.contains(.flash) {
            Self.bind(whole, encoder)
            let stepped = swarmGrid.flash.encode(
                encoder, whole, atlas: atlas, marks: sorter.marks,
                overAtlas: { dispatchOverAtlas($0) })
            if !stepped { passes.remove(.flash) }
            Self.bind(steering, encoder)
        }
        if passes.contains(.pigment), let frame = direction?.pigments {
            Self.bind(whole, encoder)
            let flash = swarmGrid.flash
            let stepped = swarmGrid.pigments.encode(
                encoder, whole, frame, orbs: orbs.orbs, marks: sorter.marks,
                flash: passes.contains(.flash) ? flash : nil,
                asTheyLie: particleCount >= halfSteer.least && !halfSteer.isOff,
                turns: &swarmGrid.handingTurns)
            if !stepped { passes.remove(.pigment) }
            Self.bind(steering, encoder)
            if passes.contains(.flash) { flash.bindHeld(encoder) }
        }
        if passes.contains(.detonation), whole.motion.x > 0 {
            swarmGrid.pockets.encode(
                encoder, detonation, dt: whole.motion.x, atlas: atlas,
                toEye: pose?.camera.back ?? SIMD3(0, 0, 1)
            ) { dispatchOverAtlas($0) }
        }
        let every = passes
        // Where a strike gave some of a hit since the last turn, the hits' passes take the rest.
        if steering.swimMusic.z > 0, !passes.isDisjoint(with: .sudden) {
            let world = passes.intersection(.world)
            encodeSudden(
                passes.intersection(.sudden).union(world), encoder, steering, strikes: false)
            passes.subtract(.sudden)
            Self.bind(steering, encoder)
        }
        let ahead = passes.ahead
        let felt = Self.felt(steering)
        encodePasses(ahead, encoder, steering, \.ahead, felt: felt)
        let rest = passes.subtracting(ahead)
        encodePasses(
            rest.isSubset(of: .world) ? [] : rest.union(passes.intersection(.world)), encoder,
            steering, \.rest, felt: felt)
        encodeSpeedTrails(encoder, steering)
        encodeHearing(encoder, steering, whole: whole)
        encodeTempers(encoder, steering, whole: whole, passes: every)
    }

    /// The seconds of a step of `u` whose hits its part has yet to feel.
    static func felt(_ u: FlockUniforms) -> Float { u.motion.x * (1 - u.swimMusic.z) }

    /// The hits among the passes over the part of the flock listed, for the seconds of `u` its
    /// hits cover. A strike's particles move on after it (`CarriedFlock`), so it leaves their
    /// places alone.
    func encodeSudden(
        _ passes: AfterSteer, _ encoder: MTLComputeCommandEncoder, _ u: FlockUniforms,
        strikes: Bool
    ) {
        let step = u.motion.x - u.dense.z
        var hits = u
        hits.motion.x = Self.felt(u)
        // The lanes lie between the hit now and a step ago, by the earlier steps' share.
        hits.dense.z = hits.motion.x - step
        var bound = hits
        if strikes { bound.dense.z = bound.motion.x }
        Self.bind(bound, encoder)
        encodePasses(passes, encoder, hits, \.sudden, felt: hits.motion.x)
    }

    static func bind(_ uniforms: FlockUniforms, _ encoder: MTLComputeCommandEncoder) {
        withUnsafeBytes(of: uniforms) {
            encoder.setBytes($0.baseAddress!, length: $0.count, index: 2)
        }
    }

    /// The passes that run for the uniforms `u` and whose own pipelines were built.
    func passesAfterSteer(_ u: FlockUniforms) -> AfterSteer {
        var passes: AfterSteer = []
        if ReleaseShell.runs(u) { passes.insert(.shell) }
        if RiftPunchShaders.runs(u) { passes.insert(.rifts) }
        if splitsBody, swarmGrid.hold.field != nil { passes.insert(.split) }
        if CannonShaders.runs(direction?.cannon, u) { passes.insert(.cannon) }
        if BodyGrowthShaders.runs(u), pipelines.optional[.growParticles] != nil {
            passes.insert(.growth)
        } else if BoundOutlineShaders.runs(u) {
            passes.insert(.outline)
        }
        if RingSpread.runs(u) { passes.insert(.rings) }
        if formVariety.runs(u) { passes.insert(.variety) }
        if FlockOneBodyShaders.relights(u) { passes.insert(.light) }
        if u.flash.y > 0 { passes.insert(.flash) }
        if PigmentField.runs(direction) { passes.insert(.pigment) }
        if HardFormShaders.runs(direction?.hardForms) { passes.insert(.hardForms) }
        if detonation.isAlive { passes.insert(.detonation) }
        if DropActShaders.runs(direction?.dropAct) || MomentumShaders.runs(direction?.momentum)
            || SwellSoundShaders.runs(direction?.swellSound)
            || ShapeMemoryShaders.runs(direction?.shapeMemory)
        {
            passes.insert(.dropAct)
        }
        if BassNoteShaders.runs(direction?.bassNotes) { passes.insert(.bass) }
        if LeadPartShaders.runs(direction) { passes.insert(.lead) }
        if SlamShaders.runs(slamFrame) { passes.insert(.slam) }
        if stagedFrame.runs(.collision) { passes.insert(.collision) }
        if stagedFrame.runs(.snap) { passes.insert(.snap) }
        if stagedFrame.runs(.flyby) { passes.insert(.flyby) }
        if NoteLeadShaders.runs(u) { passes.insert(.notes) }
        if listens { passes.insert(.listening) }
        if localTime.runs(u, direction) { passes.insert(.localTime) }
        for (pass, kernel) in AfterSteer.passes where pipelines.optional[kernel] == nil {
            passes.remove(pass)
        }
        if !passes.isEmpty, Self.hasWorld(u) { passes.insert(.world) }
        return passes
    }

    func encodePasses(
        _ passes: AfterSteer, _ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms,
        _ place: WritableKeyPath<AfterSteer.Pick, AfterSteer.Set>, felt: Float
    ) {
        guard !passes.isEmpty else { return }
        bindLanes(passes, encoder, steering)
        if passes.contains(.listening) { bindListening(encoder, seconds: felt) }
        let threads =
            steering.dense.w > 0 ? PackedFlock.threads(share: 1, of: steering) : nil
        if passes.count > 1, let pipeline = pipelineAfterSteer(passes, place) {
            encoder.setComputePipelineState(pipeline)
            dispatch(encoder, pipeline, threads: threads)
            return
        }
        for (pass, kernel) in AfterSteer.passes where passes.contains(pass) {
            encodePass(kernel, encoder, threads: threads)
        }
    }

    /// The kernel of all of `passes`, or nil while it compiles, which the first frame with the
    /// set starts, once the steer's kernels are done, or if it failed.
    private func pipelineAfterSteer(
        _ passes: AfterSteer, _ place: WritableKeyPath<AfterSteer.Pick, AfterSteer.Set>
    ) -> MTLComputePipelineState? {
        if afterSteer.isOff { return nil }
        let last = afterSteer[keyPath: place]
        if last.passes == passes, let pipeline = last.pipeline { return pipeline }
        guard pipelines.steers.isSettled else { return nil }
        let pipeline = pipelines.afterSteer.pipeline(passes)
        afterSteer[keyPath: place] = AfterSteer.Set(passes: passes, pipeline: pipeline)
        return pipeline
    }

    /// Binds the lanes of the passes that have their own, past the steer's.
    private func bindLanes(
        _ passes: AfterSteer, _ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms
    ) {
        func bind(_ lanes: [SIMD4<Float>], _ index: Int) {
            lanes.withUnsafeBytes {
                encoder.setBytes($0.baseAddress!, length: $0.count, index: index)
            }
        }
        if passes.contains(.split), let frame = direction?.cellSplit {
            bind(
                CellSplitShaders.lanes(
                    cutView.placed(
                        frame, steering, facing: pose?.camera.facing, mass: occupancyCount.mass),
                    reach: steering.reach.x), CellSplitShaders.index)
        }
        if passes.contains(.cannon), let frame = direction?.cannon {
            bind(CannonShaders.lanes(frame), CannonShaders.index)
        }
        if passes.contains(.pigment) { swarmGrid.pigments.bind(encoder) }
        if passes.contains(.variety) { bind(formVariety.packed(), FormVariety.uniformsIndex) }
        if passes.contains(.hardForms), let frame = direction?.hardForms {
            bind(HardFormShaders.lanes(frame), HardFormShaders.index)
        }
        if passes.contains(.detonation) {
            encoder.setBuffer(swarmGrid.pockets.chain, offset: 0, index: DensePockets.index)
        }
        if passes.contains(.dropAct), let frame = direction?.dropAct {
            bind(
                dropActView.lanes(
                    frame, spin: direction?.momentum, sound: direction?.swellSound,
                    marks: direction?.shapeMemory, steering, facing: pose?.camera.facing),
                DropActShaders.index)
        }
        if passes.contains(.bass), let frame = direction?.bassNotes, let pose {
            bind(
                BassNoteShaders.lanes(
                    frame, steering, camera: pose.camera, taken: bassTaken),
                BassNoteShaders.index)
            // With no areas no one reads it.
            encoder.setBuffer(
                sorter.marks[.hearing] ?? positions, offset: 0, index: ListeningShaders.heldIndex)
        }
        if passes.contains(.slam) {
            bind(
                slamView.lanes(slamFrame, steering, facing: pose?.camera.facing),
                SlamShaders.index)
        }
        if !passes.isDisjoint(with: [.collision, .snap]) {
            bind(
                stagedView.lanes(stagedFrame, steering, facing: pose?.camera.facing),
                passes.contains(.collision) ? CollisionShaders.index : SnapShaders.index)
        }
        if passes.contains(.flyby) {
            bind(
                stagedView.flybyLanes(stagedFrame, steering, facing: pose?.camera.facing),
                FlybyShaders.index)
        }
        if passes.contains(.lead), let direction, let pose {
            bind(
                leadPartView.lanes(
                    direction.leadPart, puffs: direction.voicePuffs.puffs,
                    manner: direction.voiceManner, steering,
                    camera: pose.camera,
                    middle: occupancyCount.middle, cells: occupancyCount.cells),
                LeadPartShaders.index)
        }
    }
}
