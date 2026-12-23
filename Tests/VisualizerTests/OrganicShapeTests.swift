import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The organic treatment on the GPU (ADR 0276): what it leaves alone stays as it was, a field
/// form draws finite, its fades are continuous for the flock and for each particle, and its
/// skeleton holds alike at any frame rate.
@Suite(.largeStack) struct OrganicShapeTests {
    static let particles = 20_000

    static func step(_ made: FlockRenderer, frames: Int, dt: Float = 1.0 / 60) throws {
        for _ in 0..<frames {
            try autoreleasepool {
                let commands = try #require(made.makeCommandBuffer())
                made.encodeStep(features: .untapped, dt: dt, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
        }
    }

    /// With the organic treatment's prominence at 0 the tunnel is its old rings of places to the
    /// bit (ADR 0352): the steer pass takes the tunnel's kind, not its walls', and the walls'
    /// proportions reach nothing it draws. Fails if the walls or their proportions reach the
    /// kernel untreated.
    @Test func aTunnelWithNoProminenceIsTheOldOne() throws {
        let made = try [1.0, 0].map { value in
            try FlockShapeTests.live(.tunnel, frames: 240, particles: Self.particles) {
                $0.restingShapes.organic.isOn = false
                $0.restingShapes.organic.proportions.pinned = .init(ring: 1.6, girth: 1.4)
                $0.tuning[.shapeProportions] = value
            }
        }
        let steps = try made.map { try #require($0.lastStep) }
        for step in steps {
            #expect(step.organicA.x == 0)
            #expect(step.shapeKinds.x == Float(ShapeKind.tunnel.rawValue))
            #expect(step.shapeForm == .zero && step.shapeLook == steps[1].shapeLook)
        }
        #expect(try made[0].readPositions() == made[1].readPositions())
        #expect(try made[0].readVelocities() == made[1].readVelocities())
        #expect(try made[0].readLights() == made[1].readLights())
    }

    /// Under the treatment the tunnel is its walls (ADR 0352): the steer pass takes the walls'
    /// kind in the tunnel's place, on the rebuilt forms' kernel pinned to them (ADR 0363).
    /// Fails if the renderer keeps the rings' kind under the treatment.
    @Test func theTunnelIsItsWallsUnderTheTreatment() throws {
        let made = try FlockShapeTests.live(.tunnel, frames: 120, particles: 4_096, organic: true)
        let step = try #require(made.lastStep)
        #expect(step.organicA.x > 0)
        #expect(step.shapeKinds.x == Float(ShapeKind.walls.rawValue))
        let pipelines = try FlockPipelines.forDevice(made.device)
        #expect(pipelines.steer(for: step) === pipelines.pinnedSteerPipeline(.walls))
    }

    /// The old formation and the lane of `u.form` its pull rides in, for the columns' pillars
    /// and the rings' hoops.
    static func lane(_ formation: Formation, _ form: SIMD4<Float>) -> Float {
        formation == .columns ? form.w : form.z
    }

    /// Under the treatment the columns are their pillars (ADR 0353) and the rings their hoops
    /// (ADR 0354): the steer pass takes the field form's kind on the rebuilt forms' kernel
    /// pinned to it (ADR 0363), and the old pull gives way to it by as far as the treatment
    /// frames it. Fails if the renderer drops the kind under the treatment or keeps the old
    /// pull whole.
    @Test(arguments: [(Formation.columns, ShapeKind.pillars), (.rings, .hoops)])
    func theColumnsAndRingsGiveWayToTheirFields(_ formation: Formation, _ kind: ShapeKind) throws {
        let made = try [true, false].map {
            try FlockShapeTests.live(formation, frames: 240, particles: 4_096, organic: $0)
        }
        let steps = try made.map { try #require($0.lastStep) }
        let (field, old) = (
            Self.lane(formation, steps[0].form), Self.lane(formation, steps[1].form)
        )
        #expect(steps[0].organicA.x > 0)
        #expect(steps[0].shapeKinds.x == Float(kind.rawValue))
        #expect(old > 0)
        #expect(field < 0.25 * old, "\(formation): \(field)")
        let pipelines = try FlockPipelines.forDevice(made[0].device)
        #expect(pipelines.steer(for: steps[0]) === pipelines.pinnedSteerPipeline(kind))
    }

    /// With the field form's prominence at 0, or while it awaits the owner's stills, the
    /// columns and the rings are the old ones to the bit (ADR 0353, 0354): the renderer drops
    /// the pillars' or hoops' kind, which has no places, so the steer pass sees no shape, the
    /// old pull is whole, and the field form's proportions reach nothing it draws, with the
    /// older treatment off or on (on, the pinned proportions reach the uniforms, as they did
    /// before the field forms, and no guide reads them). Fails if the kind or its proportions
    /// reach the kernel untreated or while the field form waits.
    @Test(arguments: [Formation.columns, .rings], [false, true])
    func columnsAndRingsWithNoFieldAreTheOldOnes(_ formation: Formation, _ treated: Bool) throws {
        let made = try [1.0, 0].map { value in
            try FlockShapeTests.live(formation, frames: 120, particles: Self.particles) {
                $0.restingShapes.organic.isOn = treated
                $0.restingShapes.organic.proportions.pinned = .init(ring: 1.3, girth: 1.3)
                $0.tuning[.shapeProportions] = value
            }
        }
        let steps = try made.map { try #require($0.lastStep) }
        #expect((steps[0].organicA.x > 0) == treated)
        for step in steps {
            #expect(step.shapeKinds == .zero && step.shapeWeights.x == 0)
            #expect(treated || step.shapeForm == .zero)
            #expect(step.form == steps[1].form)
        }
        #expect(Self.lane(formation, steps[1].form) > 0)
        #expect(try made[0].readPositions() == made[1].readPositions())
        #expect(try made[0].readVelocities() == made[1].readVelocities())
        #expect(try made[0].readLights() == made[1].readLights())
    }

    /// A field form under the treatment keeps every particle somewhere.
    @Test(arguments: [
        Formation.helix, .torusKnot, .galaxy, .sphere, .torus, .mobius, .cymatics, .subFlocks,
        .nova, .mirror, .tunnel, .columns, .rings,
    ])
    func aFieldFormDrawsFinite(_ formation: Formation) throws {
        let made = try FlockShapeTests.live(
            formation, frames: 240, particles: Self.particles, organic: true)
        let positions = try made.readPositions()
        #expect(positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
    }

    /// A torus knot's, a Möbius strip's, cymatics', the mirror's planes' or the tunnel's walls'
    /// showing's proportions (ADR 0302, 0304, 0332, 0351, 0352) reach the steer kernel through the
    /// treatment's frame, the Shape Proportions lever and the uniforms: pinned at a wide core
    /// and a fat tube with the director off, the uniform is the lever times the offsets shown
    /// (a product on the CPU, within 1e-6), 0 at the lever's 0, and the flock stands elsewhere
    /// at the lever's 1 than at its 0. Fails if the uniform drops the lever or the shape's guide
    /// ignores it.
    @Test(arguments: [
        Formation.torusKnot, .mobius, .cymatics, .subFlocks, .mirror, .tunnel, .columns, .rings,
    ])
    func aShowingsProportionsReachTheKernel(_ formation: Formation) throws {
        let made = try [0, 0.37, 1].map { lever in
            try FlockShapeTests.live(formation, frames: 120, particles: 4_096, organic: true) {
                $0.restingShapes.organic.proportions.pinned = .init(ring: 1.2, girth: 1.5)
                $0.tuning[.shapeProportions] = lever
            }
        }
        let steps = try made.map { try #require($0.lastStep) }
        let shown = made[2].restingShapes.organic.proportions.offsets
        #expect(shown.x > 0.05 && shown.y > 0.15, "the offsets shown \(shown)")
        #expect(simd_length(steps[2].shapeForm - shown) <= 1e-6)
        #expect(simd_length(steps[1].shapeForm - 0.37 * shown) <= 1e-6)
        #expect(steps[0].shapeForm == .zero)
        let apart = Self.farthest(try made[0].readPositions(), try made[2].readPositions())
        print("PROPORTIONS \(formation) farthest apart \(apart)")
        #expect(apart > 1e-3, "the flock moved \(apart)")
    }

    /// The coil family (ADR 0335) reaches the steer kernel through the treatment's frame, the
    /// Shape Proportions lever and the uniforms: the helix's coil radius, loop radius and
    /// clumping are the lever times the showing's (within 1e-6), its turns and loops kept, all
    /// three 0 at the lever's 0; and the coil alone and the beads alone each move the flock.
    /// Fails if the uniforms drop the lever, or the helix's guide ignores the coil or the field
    /// the beads.
    @Test func aCoilsDrawReachesTheKernel() throws {
        let made = try [0, 0.37, 1].map { lever in
            try FlockShapeTests.live(.helix, frames: 120, particles: 4_096, organic: true) {
                $0.tuning[.coilFamily] = 1
                $0.tuning[.shapeProportions] = lever
            }
        }
        let steps = try made.map { try #require($0.lastStep) }
        let (coil, beads) = (steps[2].organicG, steps[2].organicF.w)
        #expect(coil.x > 0.1 && coil.w >= 3, "the coil shown \(coil)")
        #expect(abs(steps[1].organicG.x - 0.37 * coil.x) <= 1e-6)
        #expect(abs(steps[1].organicG.z - 0.37 * coil.z) <= 1e-6)
        #expect(abs(steps[1].organicF.w - 0.37 * beads) <= 1e-6)
        #expect(steps[0].organicG.x == 0 && steps[0].organicG.z == 0)
        #expect(steps[0].organicF.w == 0)
        #expect(steps[0].organicG.y == coil.y && steps[0].organicG.w == coil.w)
        // The coil alone and the beads alone each move the flock, the other held off in the
        // steer pass's uniforms.
        let held = try [(true, false), (false, false), (false, true)].map { coiled, beaded in
            try FlockShapeTests.live(.helix, frames: 120, particles: 4_096, organic: true) {
                $0.tuning[.coilFamily] = 1
                $0.steerUniforms = { u in
                    if !coiled { (u.organicG.x, u.organicG.z) = (0, 0) }
                    if !beaded { u.organicF.w = 0 }
                }
            }.readPositions()
        }
        let wound = Self.farthest(held[0], held[1])
        let clumped = Self.farthest(held[2], held[1])
        #expect(wound > 1e-3 && clumped > 1e-3, "the coil moved \(wound), the beads \(clumped)")
    }

    /// Coil Family (ADR 0335) multiplies the coil's radius, the loops' and the beads, apart
    /// from Shape Proportions: 0 is the old helix's uniforms, and a lever of 0 still is.
    @Test func theCoilFamilyReachesTheUniforms() throws {
        let steps = try [(1.0, 1.0), (0.4, 1.0), (0, 1.0), (1.0, 0)].map { family, lever in
            try #require(
                FlockShapeTests.live(.helix, frames: 120, particles: 4_096, organic: true) {
                    $0.tuning[.coilFamily] = family
                    $0.tuning[.shapeProportions] = lever
                }.lastStep)
        }
        let (coil, beads) = (steps[0].organicG, steps[0].organicF.w)
        #expect(coil.x > 0.1 && beads > 0, "the coil shown \(coil) \(beads)")
        #expect(abs(steps[1].organicG.x - 0.4 * coil.x) <= 1e-6)
        #expect(abs(steps[1].organicG.z - 0.4 * coil.z) <= 1e-6)
        #expect(abs(steps[1].organicF.w - 0.4 * beads) <= 1e-6)
        for old in [steps[2], steps[3]] {
            #expect(old.organicG.x == 0 && old.organicG.z == 0 && old.organicF.w == 0)
        }
    }

    /// The Form and Field lever (ADR 0282) reaches the steer kernel: with the director on, which
    /// can override any tune, the steer pass's uniforms carry the panel's value, and the
    /// kernel moves a field form's flock and a terrain's free particles differently at 0 and
    /// at 1.
    @Test func theFormAndFieldLeverReachesTheKernel() throws {
        let directed = try FlockShapeTests.live(.helix, frames: 3, particles: 1024, organic: true) {
            $0.tuning[.director] = 1
            $0.follow(track: OrganicStills.track("hard"), seed: 7)
            $0.tuning[.formAndField] = 0.37
        }
        #expect(try #require(directed.lastStep).oneBody.x == 0.37)
        for formation in [Formation.helix, .waveTerrain, .lattice] {
            let made = try [0.0, 1.0].map { lever in
                try FlockShapeTests.live(formation, frames: 30, particles: 4_096, organic: true) {
                    $0.tuning[.formAndField] = lever
                }
            }
            #expect(
                Self.farthest(try made[0].readPositions(), try made[1].readPositions()) > 1e-3,
                "\(formation)")
        }
    }

    /// A showing's measures for the older formations (ADR 0282), which the director draws with
    /// the formations' geometry, reach the steer pass's uniforms with the director on: in
    /// silence, the drawn split, stiffness and circulation as drawn, its unevenness three
    /// quarters of it, and its number.
    @Test func aShowingsFormationMeasuresReachTheKernel() throws {
        let made = try FlockShapeTests.live(.lattice, frames: 3, particles: 1024, organic: true) {
            $0.tuning[.director] = 1
            $0.follow(track: OrganicStills.track("hard"), seed: 7)
        }
        let measures = made.director.looks.geometry.measures
        let step = try #require(made.lastStep)
        #expect(measures.seed > 0)
        #expect(step.oneBody.w == measures.seed)
        #expect(
            step.formMeasures
                == SIMD4(
                    measures.split, 0.75 * measures.uneven, measures.stiffness,
                    measures.circulation))
    }

    /// The older formations draw bit for bit the same with the treatment on or off: untuned,
    /// it loosened them past their own tests, and run only with the shapes' kernel it switched
    /// in a frame as a shape of the library came or went. The columns' pillars and the rings'
    /// hoops (ADR 0353, 0354), which replace them under the treatment, are held back as while
    /// they await their stills: this is the older treatment alone.
    @Test(arguments: [Formation.sheets, .lattice, .rings, .columns])
    func anOlderFormationIsTheSameOnOrOff(_ formation: Formation) throws {
        let on = try FlockShapeTests.live(
            formation, frames: 240, particles: Self.particles, organic: true
        ) { $0.restingShapes.organic.showsAwaiting = false }
        let off = try FlockShapeTests.live(
            formation, frames: 240, particles: Self.particles, organic: false)
        #expect(try #require(on.lastStep).organicA.x > 0)
        #expect(try on.readPositions() == off.readPositions())
    }

    /// The Calm Structure lever at 0 (ADR 0291) leaves hard music as a structure of 0 does:
    /// with the director on, a showing that drew a structure, the lever at 0, steps the same
    /// particles bit for bit as one held at a structure of 0 with the lever at 1, with no
    /// firmness in the kernel.
    @Test(arguments: [Formation.lattice, .columns])
    func theLeverAtZeroLeavesHardMusicAsItWas(_ formation: Formation) throws {
        let off = try Self.heard(formation, music: "hard", frames: 240) {
            $0.tuning[.calmStructure] = 0
        }
        let none = try Self.heard(formation, music: "hard", frames: 240) {
            $0.formEased.heldStructure = 0
        }
        #expect(off.director.looks.geometry.measures.structure > 0)
        let step = try #require(off.lastStep)
        #expect(formation == .lattice ? step.form.y > 0 : step.form.w > 0)
        #expect(step.formFirm == .zero)
        #expect(try off.readPositions() == none.readPositions())
    }

    /// The Formation Light (ADR 0298) reaches the formations' lights through the director: on
    /// hard music, with the director on, the kernel gets the directed value, over 0, and the
    /// lattice's lights move from a run with the panel's value at 0, whose lane is 0, while
    /// its particles step bit for bit the same.
    @Test func theFormationLightReachesTheLights() throws {
        let on = try Self.heard(.lattice, music: "hard", frames: 240) { _ in }
        let off = try Self.heard(.lattice, music: "hard", frames: 240) {
            $0.tuning[.formationLight] = 0
        }
        let directed = DirectedTuning(base: on.tuning, direction: on.direction)
            .float(.formationLight)
        #expect(directed > 0)
        #expect(try #require(on.lastStep).shapeLight.w == directed)
        #expect(try #require(off.lastStep).shapeLight.w == 0)
        #expect(try on.readPositions() == off.readPositions())
        #expect(try on.readLights() != off.readLights())
    }

    /// The Formation Light reaches a free look's lights too, under a vivid palette of one
    /// family with no layers' gray and no hit's wash (ADR 0396): the shells on hard music, the
    /// steer's palette held to the hues, relight from a run with the panel's value at 0, while
    /// the particles step bit for bit the same. Fails if `relights` or the kernel leaves a free
    /// look out, or if `formationGray` gives such a palette 0.
    @Test func theFormationLightReachesAVividFreeLook() throws {
        let vivid: (inout FlockUniforms) -> Void = {
            $0.palette = SIMD4(Palette.hues.index, Palette.hues.index, 0, $0.palette.w)
            $0.tint.w = 1
            $0.flock.w = 0
        }
        let on = try Self.heard(.shells, music: "hard", frames: 240) { $0.steerUniforms = vivid }
        let off = try Self.heard(.shells, music: "hard", frames: 240) {
            $0.steerUniforms = vivid
            $0.tuning[.formationLight] = 0
        }
        let step = try #require(on.lastStep)
        #expect(step.form == .zero)
        #expect(step.shapeLook.w == 0)
        #expect(step.shapeLight.w > 0)
        #expect(try on.readPositions() == off.readPositions())
        #expect(try on.readLights() != off.readLights())
    }

    /// The Edge Swing (ADR 0330) reaches the bound's softness through the director, the
    /// renderer's follow and the calm share: on hard music the kernel's `body.x` is the
    /// showing's softness moved by the music's push as far as the directed value, and with
    /// the panel's value at 0 it is the drawn softness to the bit.
    @Test(arguments: PianoFormWiringTests.slowBodies)
    func theEdgeSwingReachesTheBound(slow: Double) throws {
        let on = try Self.heard(.lattice, music: "hard", frames: 240) {
            $0.tuning[.edgeSwing] = 0.8
            $0.tuning[.slowBody] = slow
        }
        let off = try Self.heard(.lattice, music: "hard", frames: 240) {
            $0.tuning[.edgeSwing] = 0
            $0.tuning[.slowBody] = slow
        }
        let directed = DirectedTuning(base: on.tuning, direction: on.direction)
            .float(.edgeSwing)
        let calm = try #require(on.direction).ambience.calm
        let shown = on.body.shown
        #expect(directed > 0)
        #expect(abs(shown.swing) > 0.05, "the music pushed the edge \(shown.swing)")
        #expect(
            try #require(on.lastStep).body.x
                == FormBody.softness(
                    FormBody.swung(shown.softness, swing: shown.swing, by: directed), calm: calm))
        #expect(
            try #require(off.lastStep).body.x
                == FormBody.softness(
                    off.body.shown.softness, calm: try #require(off.direction).ambience.calm))
        #expect(try #require(on.lastStep).body.x != off.lastStep?.body.x)
    }

    /// The Cymatics Bands value (ADR 0332) reaches the steer kernel through the director: on
    /// hard music the uniform's `dense.y` is the directed value, 0 with the panel's at 0, and
    /// the bands' weights on the standing waves move the flock. Fails if the uniform drops the
    /// value or the guide ignores it.
    @Test func theCymaticsBandsReachTheKernel() throws {
        let on = try Self.heard(.cymatics, music: "hard", frames: 120) { _ in }
        let off = try Self.heard(.cymatics, music: "hard", frames: 120) {
            $0.tuning[.cymaticsBands] = 0
        }
        let directed = DirectedTuning(base: on.tuning, direction: on.direction)
            .float(.cymaticsBands)
        #expect(directed > 0)
        #expect(try #require(on.lastStep).dense.y == directed)
        #expect(try #require(off.lastStep).dense.y == 0)
        let apart = Self.farthest(try on.readPositions(), try off.readPositions())
        print("CYMATICS BANDS farthest apart \(apart)")
        #expect(apart > 1e-3, "the flock moved \(apart)")
    }

    /// A hard track's quiet stretch holds a field form present (ADR 0359) through the
    /// director, the renderer and the uniforms: after 8 s of hard techno, 5 s of a quiet
    /// stretch, its kick and level dropped, gives the tunnel's walls at least `hardProminence`
    /// of prominence in the kernel and the particles' light at least a spread flock's, the
    /// occupancy light of `heldOccupancy`; the lattice, an older formation, gets no hold.
    /// Fails if the director drops the hardness or the renderer ignores the hold.
    @Test func hardMusicHoldsAFieldFormPresentAndLit() throws {
        func run(_ formation: Formation, frames: Int) throws -> FlockRenderer {
            let made = try FlockShapeTests.live(
                formation, frames: 1, particles: 1024, organic: true
            ) {
                $0.tuning[.director] = 1
                // The whole track's hardness, which the hold reads at Part Share 0 (ADR 0461).
                $0.tuning[.partShare] = 0
                $0.follow(track: OrganicStills.track("hard"), seed: 7)
            }
            var shaping = AudioShaping()
            for frame in 1..<frames {
                let seconds = Double(frame) / 60
                var heard = DirectorTests.hard(seconds)
                if seconds > 8 {
                    heard.bands *= 0.5
                    heard.level *= 0.5
                    heard.onsets = SIMD3(0, 0, heard.onsets.z)
                }
                let commands = try #require(made.makeCommandBuffer())
                let features = shaping.features(
                    live: heard, mode: .live, smoothingSeconds: made.tuning[.audioSmoothing],
                    dt: 1.0 / 60)
                made.encodeStep(features: features, dt: 1.0 / 60, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
            return made
        }
        let walls = try run(.tunnel, frames: 780)
        let hold = try #require(walls.direction).shapeOrganic.hardHold
        let prominence = try #require(walls.lastStep).organicA.x
        print(
            "HARD HOLD \(hold) prominence \(prominence) light \(walls.occupancyLight)"
                + " intensity \(walls.director.intensity.value)"
                + " hardness \(walls.director.shown.hardness)")
        #expect(hold > 0.99)
        #expect(prominence >= hold * ShapeOrganic.hardProminence - 1e-4)
        let lit = FlockRenderer.occupancyLight(
            hold * FlockRenderer.heldOccupancy, power: walls.tuning.float(.spreadLight))
        #expect(walls.occupancyLight >= 0.99 * lit, "\(walls.occupancyLight) against \(lit)")
        #expect(try #require(run(.lattice, frames: 60).direction).shapeOrganic.hardHold == 0)
    }

    /// The nova's body (ADR 0350) reaches the steer kernel through `NovaForm`, `ShapeMusic`'s
    /// burst, the Shape Proportions and Nova Burst values and the uniforms: with a showing
    /// pinned at a wide core and far, sharp lobes and a kick every bar, the uniform's `nova` is
    /// the lever times the offsets shown and Nova Burst times the burst's throw (CPU products,
    /// within 1e-6), 0 with both at 0, and the flock stands elsewhere than with both at 0.
    /// Fails if the uniform drops a value or the nova's guide or throw ignores it.
    @Test func theNovasValuesReachTheKernel() throws {
        func run(_ lever: Double, _ burst: Double) throws -> FlockRenderer {
            let made = try FlockShapeTests.live(.nova, frames: 1, particles: 4_096, organic: true) {
                $0.tuning[.director] = 1
                $0.follow(track: OrganicStills.track("hard"), seed: 7)
                $0.restingShapes.music.novaForm.pinned = .init(core: 0.5, reach: 1, lobing: 1)
                $0.tuning[.shapeProportions] = lever
                $0.tuning[.novaBurst] = burst
            }
            let source = OrganicStills.source("hard")
            var shaping = AudioShaping()
            var thrown = false
            for frame in 1..<300 {
                let commands = try #require(made.makeCommandBuffer())
                let features = shaping.features(
                    live: source(Double(frame) / 60), mode: .live,
                    smoothingSeconds: made.tuning[.audioSmoothing], dt: 1.0 / 60)
                made.encodeStep(features: features, dt: 1.0 / 60, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
                let step = try #require(made.lastStep)
                let directed = DirectedTuning(
                    base: made.tuning, direction: made.direction)
                let body = made.director.shapes.music.novaBody
                let shown = SIMD4(
                    directed.float(.shapeProportions) * SIMD3(body.x, body.y, body.z),
                    directed.float(.novaBurst) * body.w)
                #expect(simd_length(step.nova - shown) <= 1e-6, "\(step.nova) against \(shown)")
                if step.nova.w > 0 { thrown = true }
            }
            if burst > 0 { #expect(thrown, "no burst threw the flock") }
            return made
        }
        let on = try run(1, 1)
        let off = try run(0, 0)
        let body = on.director.shapes.music.novaBody
        #expect(body.x > 0.1 && body.y > 0.1 && body.z > 0.3, "the offsets shown \(body)")
        #expect(try #require(off.lastStep).nova == .zero)
        let apart = Self.farthest(try on.readPositions(), try off.readPositions())
        print("NOVA farthest apart \(apart)")
        #expect(apart > 1e-3, "the flock moved \(apart)")
    }

    /// With the organic treatment's prominence at 0 the nova is the old shell of places to the
    /// bit (ADR 0350): its body's lane and Nova Burst reach nothing it draws, so a nova with
    /// both at 0 steps every particle and light as one with them up. Fails if the places' path
    /// or the light reads the nova's field values.
    @Test func aNovaWithNoProminenceIsTheOldOne() throws {
        let made = try [1.0, 0].map { value in
            try FlockShapeTests.live(.nova, frames: 120, particles: Self.particles) {
                $0.tuning[.shapeProportions] = value
                $0.tuning[.novaBurst] = value
            }
        }
        let steps = try made.map { try #require($0.lastStep) }
        #expect(steps[0].organicA.x == 0)
        #expect(steps[0].nova != .zero && steps[1].nova == .zero)
        #expect(steps[0].shapeLook == steps[1].shapeLook)
        #expect(try made[0].readPositions() == made[1].readPositions())
        #expect(try made[0].readVelocities() == made[1].readVelocities())
        #expect(try made[0].readLights() == made[1].readLights())
    }

    /// Under the treatment the mirror is its planes (ADR 0351): the steer pass takes the mirror's
    /// kind, and the fold's share gives way to the planes by as far as the treatment frames
    /// them. Fails if the renderer drops the kind under the treatment or keeps the fold whole.
    @Test func theMirrorsFoldGivesWayToItsPlanes() throws {
        let made = try [true, false].map {
            try FlockShapeTests.live(.mirror, frames: 240, particles: 4_096, organic: $0)
        }
        let steps = try made.map { try #require($0.lastStep) }
        #expect(steps[0].organicA.x > 0)
        #expect(steps[0].shapeKinds.x == Float(ShapeKind.mirror.rawValue))
        #expect(steps[0].shapeWeights.x > 0)
        #expect(steps[1].fold.x > 0)
        #expect(steps[0].fold.x < 0.25 * steps[1].fold.x, "\(steps[0].fold.x)")
    }

    /// With the organic treatment's prominence at 0 the mirror is the old fold to the bit
    /// (ADR 0351): the renderer drops its kind, which has no places, so the steer pass sees no
    /// shape, as before the mirror had one, the fold is whole, and its planes' proportions reach
    /// nothing it draws. Fails if the kind, its weight or its proportions reach the kernel
    /// untreated.
    @Test func aMirrorWithNoProminenceIsTheOldOne() throws {
        let made = try [1.0, 0].map { value in
            try FlockShapeTests.live(.mirror, frames: 120, particles: Self.particles) {
                $0.restingShapes.organic.proportions.pinned = .init(ring: 1.15, girth: 1.6)
                $0.tuning[.shapeProportions] = value
            }
        }
        let steps = try made.map { try #require($0.lastStep) }
        for step in steps {
            #expect(step.organicA.x == 0)
            #expect(step.shapeKinds == .zero && step.shapeWeights.x == 0)
            #expect(step.shapeWeights.y == 0 && step.fold == steps[1].fold)
            #expect(step.shapeLook == steps[1].shapeLook)
        }
        #expect(steps[1].fold.x > 0)
        #expect(try made[0].readPositions() == made[1].readPositions())
        #expect(try made[0].readVelocities() == made[1].readVelocities())
        #expect(try made[0].readLights() == made[1].readLights())
    }

    /// The figure in the frame (ADR 0331) reads a field form where it stands, of its own
    /// radius, not the flock's ball: the helix on hard music, with the director on, is in the
    /// frame and measured off the flock's center by its stand.
    @Test func theFigureInTheFrameIsTheForm() throws {
        let made = try Self.heard(.helix, music: "hard", frames: 120) { _ in }
        let step = try #require(made.lastStep)
        let seen = FigureInFrame(step: step)
        let ball = FigureInFrame(
            center: .zero, radius: step.reach.x, viewProjection: step.viewProjection)
        #expect(step.organicA.x > 0)
        #expect(seen.inside > 0)
        #expect(seen != ball)
    }

    /// A showing's structure (ADR 0291) reaches the steer kernel past the director's calm
    /// give, and tightens the lattice's lines. With the director on, over calm music, a
    /// structure held at 1 sends the lattice the ambience's structured pull, its give taken
    /// back and stiffer, and the whole firmness; GPU floats, to 1e-4 of the value. With the
    /// director off, the particles' median distance from the nearest line at a structure of 1
    /// is under 0.8 of that at 0.
    @Test func aStructureReachesTheKernelAndTightensTheLines() throws {
        // The lattice is whole in the look by 6 s.
        let directed = try Self.heard(.lattice, music: "calm", frames: 360) {
            $0.formEased.heldStructure = 1
            // Slow Body lengthens a change of look (plan item 29), past these frames.
            $0.tuning[.slowBody] = 0
        }
        let direction = try #require(directed.direction)
        let ambience = direction.ambience
        let step = try #require(directed.lastStep)
        #expect(direction.look.shape.lattice > 0.9)
        #expect(ambience.calm > 0.5 && ambience.formationGive > 0)
        let pull =
            DirectedTuning(base: directed.tuning, direction: direction).float(.formationPull)
            * direction.look.shape.lattice * ambience.formationPull(firm: 1)
        #expect(abs(step.form.y - pull) <= 1e-4 * pull, "\(step.form.y) against \(pull)")
        #expect(ambience.formationPull(firm: 1) > 2 * ambience.formationPull)
        #expect(step.formFirm.x == 1)
        let spread = try [Float(0), 1].map { structure in
            let made = try FlockShapeTests.live(
                .lattice, frames: 240, particles: Self.particles, organic: true
            ) {
                $0.formEased.heldStructure = structure
            }
            return Self.offLines(try made.readPositions(), try #require(made.lastStep))
        }
        #expect(spread[1] < 0.8 * spread[0], "\(spread)")
    }

    /// A showing's bend of the lattice's lines (ADR 0388) reaches the steer kernel and moves
    /// the flock: on hard music, with the director on, the kernel gets the showing's bend and
    /// drift, and the particles step otherwise than with the Lattice Bend lever at 0, which
    /// sends none. Fails if the kernel drops the bend from the lines' places.
    @Test func theLatticeBendReachesTheKernel() throws {
        let bent = try Self.heard(.lattice, music: "hard", frames: 60) { _ in }
        let straight = try Self.heard(.lattice, music: "hard", frames: 60) {
            $0.tuning[.latticeBend] = 0
        }
        let measures = bent.director.looks.geometry.measures
        let step = try #require(bent.lastStep)
        #expect(step.form.y > 0)
        #expect(step.formBend == SIMD4(measures.bend, measures.drift, 0, 0))
        #expect(FormationMeasures.bends.contains(measures.bend))
        #expect(try #require(straight.lastStep).formBend == .zero)
        #expect(
            Self.farthest(try bent.readPositions(), try straight.readPositions()) > 1e-3)
    }

    /// A renderer of 1,024 particles with the director on and `formation` held, after
    /// `frames` of the synthetic hard or ambient music: in silence the director lets a
    /// formation go.
    static func heard(
        _ formation: Formation, music: String, frames: Int,
        configure: (FlockRenderer) -> Void
    ) throws -> FlockRenderer {
        let made = try FlockShapeTests.live(formation, frames: 1, particles: 1024, organic: true) {
            $0.tuning[.director] = 1
            $0.follow(track: OrganicStills.track(music), seed: 7)
            configure($0)
        }
        let source = OrganicStills.source(music)
        var shaping = AudioShaping()
        for frame in 1..<frames {
            let commands = try #require(made.makeCommandBuffer())
            let features = shaping.features(
                live: source(Double(frame) / 60), mode: .live,
                smoothingSeconds: made.tuning[.audioSmoothing], dt: 1.0 / 60)
            made.encodeStep(features: features, dt: 1.0 / 60, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
        }
        return made
    }

    /// Cymatics' field pushes the flock with no straight seam (ADR 0390). A flock spread
    /// evenly, under the field at full prominence, is stepped once; seen down each axis of the
    /// form's frame, in a 32 by 32 grid over the middle, each cell's mean way of the push along
    /// the view's two axes. A straight seam is a column of cells whose push steps the same way
    /// as its neighbor's down the whole column: no column of 16 cells or more steps by over
    /// 0.2 on average (0.13 after, 0.36 unbent). Fails if the standing wave isn't bent: each
    /// mode is even about the form's middle planes, and the nearest node jumps across planes
    /// of the frame.
    @Test func cymaticsPushesWithNoStraightSeam() throws {
        let made = try FlockShapeTests.live(
            .cymatics, frames: 1, particles: 100_000, organic: true
        ) { $0.steerUniforms = { $0.organicA.x = 1 } }
        let u = try #require(made.lastStep)
        let a = SIMD3(u.axis.x, u.axis.y, u.axis.z)
        let b = simd_normalize(simd_cross(a, abs(a.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)))
        let axes = [a, b, simd_cross(a, b)]
        let middle =
            SIMD3(u.thrown.x, u.thrown.y, u.thrown.z)
            + u.shapeWeights.z
            * (u.organicF.x * axes[0] + u.organicF.y * axes[1] + u.organicF.z * axes[2])
        let before = try made.readVelocities()
        try Self.step(made, frames: 1)
        let positions = try made.readPositions()
        let after = try made.readVelocities()
        let cells = 32
        var straightest: Float = 0
        for view in 0..<3 {
            let across = [0, 1, 2].filter { $0 != view }
            for way in across {
                var push = [Float](repeating: 0, count: cells * cells)
                var count = [Float](repeating: 0, count: cells * cells)
                for (p, (v0, v1)) in zip(positions, zip(before, after)) {
                    let from = SIMD3(p.x, p.y, p.z) - middle
                    let s = SIMD3(axes.map { simd_dot(from, $0) }) / u.shapeWeights.z
                    let cell = across.map {
                        Int(((s[$0] + 0.8) / 1.6 * Float(cells)).rounded(.down))
                    }
                    guard simd_length(s) < 0.8, cell.allSatisfy((0..<cells).contains) else {
                        continue
                    }
                    let dv = SIMD3(v1.x - v0.x, v1.y - v0.y, v1.z - v0.z)
                    push[cell[1] * cells + cell[0]] +=
                        simd_dot(dv, axes[way]) / max(simd_length(dv), 1e-9)
                    count[cell[1] * cells + cell[0]] += 1
                }
                func mean(_ x: Int, _ y: Int) -> Float? {
                    count[y * cells + x] > 20 ? push[y * cells + x] / count[y * cells + x] : nil
                }
                for column in 0..<(cells - 1) {
                    var step: Float = 0
                    var rows: Float = 0
                    for row in 0..<cells {
                        let pair =
                            way == across[0]
                            ? (mean(column, row), mean(column + 1, row))
                            : (mean(row, column), mean(row, column + 1))
                        guard let near = pair.0, let far = pair.1 else { continue }
                        step += far - near
                        rows += 1
                    }
                    if rows >= 16 { straightest = max(straightest, abs(step / rows)) }
                }
            }
        }
        print("CYMATICS straightest seam \(straightest)")
        #expect(straightest < 0.2)
    }

    /// The particles' median distance from the nearest line of a lattice no showing drew,
    /// which has no tilt, turn or shift.
    static func offLines(_ positions: [SIMD4<Float>], _ u: FlockUniforms) -> Float {
        let a = SIMD3(u.axis.x, u.axis.y, u.axis.z)
        let side: SIMD3<Float> = abs(a.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)
        let b = simd_normalize(simd_cross(a, side))
        let c = simd_cross(a, b)
        let spacing = u.fold.w
        let distances = positions.map { p -> Float in
            let q = SIMD3(p.x, p.y, p.z)
            let local = SIMD3(simd_dot(q, a), simd_dot(q, b), simd_dot(q, c))
            let off = local - spacing * (local / spacing).rounded(.toNearestOrEven)
            return min(
                simd_length(SIMD2(off.y, off.z)), simd_length(SIMD2(off.x, off.z)),
                simd_length(SIMD2(off.x, off.y)))
        }
        return distances.sorted()[distances.count / 2]
    }

    /// The steer kernel carries the fields' code exactly when `shapeHold` would run it: a field
    /// form in either slot with the prominence over 0. Without it, its registers cost every
    /// particle of a shape of places, and the places' code costs a field form alone, so with
    /// no shape of places up the kernel has the fields' code alone, and with no field form but
    /// the helix up, the sphere or the torus knot, its guide alone; with the landscape the only
    /// audio-reactive kind and no field, the landscape's code alone (ADR 0251).
    @Test func onlyAFieldFormRunsTheKernelWithTheFields() throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1024)
        let pipelines = try FlockPipelines.forDevice(made.device)
        let base = made.makeUniforms(.untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
        for first in ShapeKind.allCases where first != .none {
            for second in ShapeKind.allCases {
                for prominence: Float in [0, 0.5] {
                    var u = base
                    u.shapeWeights = SIMD4(1, second == .none ? 0 : 0.5, 1, 1)
                    u.shapeKinds = SIMD4(Float(first.rawValue), 0, Float(second.rawValue), 0)
                    u.organicA.x = prominence
                    let field = prominence > 0 && (first.organicField || second.organicField)
                    // The mirror's planes and the tunnel's walls (ADR 0351, 0352) take no
                    // audio-reactive kernel.
                    let music = [first, second].contains {
                        $0.rawValue >= ShapeKind.cymatics.rawValue && $0.hasPlaces
                    }
                    let places = !first.organicField || (second != .none && !second.organicField)
                    func alone(_ form: ShapeKind) -> Bool {
                        [first, second].allSatisfy { !$0.organicField || $0 == form }
                    }
                    let fields =
                        places
                        ? pipelines.fieldSteerPipeline
                        : alone(.helix)
                            ? pipelines.helixSteerPipeline
                            : alone(.sphere)
                                ? pipelines.sphereSteerPipeline
                                : alone(.torusKnot)
                                    ? pipelines.knotSteerPipeline
                                    : pipelines.fieldOnlySteerPipeline
                    let landscape = [first, second].allSatisfy { $0 == .landscape || $0 == .none }
                    let rebuilt =
                        field
                        && [first, second].contains {
                            [.mirror, .walls, .pillars, .hoops].contains($0)
                        }
                    // Alone, with no audio-reactive kind or shape of places beside it, on the
                    // kernel pinned to it (ADR 0363).
                    let pinned = [ShapeKind.mirror, .walls, .pillars, .hoops].first {
                        rebuilt && !music && !places && alone($0)
                    }
                    let expected =
                        rebuilt
                        ? pinned.map { pipelines.pinnedSteerPipeline($0) }
                            ?? pipelines.rebuiltSteerPipeline
                        : music
                            ? (field
                                ? pipelines.musicFieldSteerPipeline
                                : landscape
                                    ? pipelines.landscapeSteerPipeline
                                    : pipelines.musicSteerPipeline)
                            : (field ? fields : pipelines.shapeSteerPipeline)
                    #expect(
                        pipelines.steer(for: u) === expected,
                        "\(first), \(second), prominence \(prominence)")
                }
            }
        }
    }

    /// The largest difference between `a` and `b`, element by element.
    static func farthest(_ a: [SIMD4<Float>], _ b: [SIMD4<Float>]) -> Float {
        zip(a, b).reduce(Float(0)) { max($0, simd_reduce_max(simd_abs($1.0 - $1.1))) }
    }

    /// How far two steer kernels' particles may be apart after a step from the same particles,
    /// for kernels compiled from the same code with a branch they don't take removed: the
    /// compiler rounds them differently. Measured: 3.0e-8 at most (velocities, the spectrum
    /// landscape), a few units in the last place of values near 1, and 0 for the lights.
    static let rounding: Float = 1e-6
    /// The lights are half floats: one unit in their last place at 2.
    static let lightRounding: Float = 2e-3

    /// With the prominence at 0 the kernel with the fields' code steps as the one without it,
    /// from the same particles, to the rounding (ADR 0251): this stands in for the picture's
    /// digests, which the two don't keep bit for bit.
    @Test(arguments: [Formation.helix, .landscape, .nova])
    func theFieldKernelStepsAsThePlainOneWithNoProminence(_ formation: Formation) throws {
        let made = try (0..<2).map { _ in
            try FlockShapeTests.live(
                formation, frames: 60, particles: Self.particles, organic: false)
        }
        #expect(try #require(made[0].lastStep).organicA.x == 0)
        #expect(try made[0].readPositions() == made[1].readPositions())
        made[0].steerKernel = { pipelines, u in
            pipelines.steer(for: u) === pipelines.musicSteerPipeline
                ? pipelines.musicFieldSteerPipeline : pipelines.fieldSteerPipeline
        }
        made[1].steerKernel = { pipelines, u in
            pipelines.steer(for: u) === pipelines.musicSteerPipeline
                ? pipelines.musicSteerPipeline : pipelines.shapeSteerPipeline
        }
        for renderer in made { try Self.step(renderer, frames: 1) }
        let positions = Self.farthest(try made[0].readPositions(), try made[1].readPositions())
        let velocities = Self.farthest(
            try made[0].readVelocities(), try made[1].readVelocities())
        let lights = Self.farthest(try made[0].readLights(), try made[1].readLights())
        let apart = "positions \(positions), velocities \(velocities), lights \(lights)"
        #expect(positions <= Self.rounding && velocities <= Self.rounding, "\(apart)")
        #expect(lights <= Self.lightRounding, "\(apart)")
    }

    /// A field form alone steps on the kernel with the fields' code alone as on the one with
    /// the places' code too, from the same particles, to the rounding (ADR 0251): the places'
    /// code never runs for it. Measured: 0 apart, positions, velocities and lights (0.05 s).
    @Test func theFieldOnlyKernelStepsAsTheFieldOne() throws {
        let made = try (0..<2).map { _ in
            try FlockShapeTests.live(.helix, frames: 30, particles: 4_096, organic: true)
        }
        let u = try #require(made[0].lastStep)
        let pipelines = try FlockPipelines.forDevice(made[0].device)
        #expect(pipelines.steer(for: u) === pipelines.helixSteerPipeline)
        #expect(try made[0].readPositions() == made[1].readPositions())
        made[0].steerKernel = { pipelines, _ in pipelines.fieldOnlySteerPipeline }
        made[1].steerKernel = { pipelines, _ in pipelines.fieldSteerPipeline }
        try Self.expectStepAlike(made)
    }

    /// The helix alone steps on the kernel with its guide alone as on the one with every field
    /// form's guide, from the same particles, to the rounding (ADR 0251). Measured: 0 apart,
    /// positions, velocities and lights, here and at 2M; over 60 steps at 2M the two first part
    /// at the 37th to 41st, 1e-6, and then apart as any rounding grows.
    @Test func theHelixKernelStepsAsTheFieldOnlyOne() throws {
        let made = try (0..<2).map { _ in
            try FlockShapeTests.live(.helix, frames: 30, particles: 4_096, organic: true)
        }
        made[0].steerKernel = { pipelines, _ in pipelines.helixSteerPipeline }
        made[1].steerKernel = { pipelines, _ in pipelines.fieldOnlySteerPipeline }
        try Self.expectStepAlike(made)
    }

    /// How far the sphere's kernel may step its particles from the fields-only kernel's, a
    /// bound of its own: with the other guides' code compiled out the compiler orders the
    /// sphere's arithmetic otherwise, which it doesn't for the helix's. Measured one step from
    /// the same particles at 4,096 on an M5 Max: positions 3.0e-8, velocities 2.16e-6, lights
    /// 4.9e-4 (an M1 Max within them); these are about twice that. With soft speed limits on,
    /// the default, the bulk's floor lifts a slow particle at once and scales its step's
    /// rounding by the floor over its speed: velocities 5.79e-6 on an M5 Max, so their bound is
    /// 7e-6, which the owner allowed on 2026-12-15 (ADR 0294).
    static let sphereRounding = (
        positions: Float(1e-7), velocities: Float(7e-6), lights: Float(1e-3)
    )

    /// How far the sphere's kernel may step particles from the fields' kernel's in the fade
    /// `theKernelSwitchIsInvisibleInAFade` plays, at its first step on it, from the same
    /// particles: the worst particle's velocity, against speeds of several units a second, and
    /// the mean over the flock, which says the difference is a few particles and not the flock.
    /// Measured: worst 1.03e-4 on an M1 Max and 1.4e-6 on an M5 Max, mean 2.9e-8 and 4.2e-9;
    /// these are about twice the M1's. What holds the switch invisible is the test's check on
    /// each frame's change, which the sphere passes as the helix does.
    static let sphereFadeStep = (worst: Float(2e-4), mean: Float(6e-8))

    /// The mean distance between `a`'s and `b`'s vectors, element by element.
    static func meanApart(_ a: [SIMD4<Float>], _ b: [SIMD4<Float>]) -> Float {
        zip(a, b).reduce(Float(0)) { sum, pair in
            sum
                + simd_length(
                    SIMD3(pair.0.x, pair.0.y, pair.0.z) - SIMD3(pair.1.x, pair.1.y, pair.1.z))
        } / Float(max(a.count, 1))
    }

    /// The sphere alone steps on the kernel with its guide alone as on the one with every field
    /// form's guide, from the same particles, to the sphere's own rounding (ADR 0251).
    @Test func theSphereKernelStepsAsTheFieldOnlyOne() throws {
        let made = try (0..<2).map { _ in
            try FlockShapeTests.live(.sphere, frames: 30, particles: 4_096, organic: true)
        }
        let u = try #require(made[0].lastStep)
        let pipelines = try FlockPipelines.forDevice(made[0].device)
        #expect(pipelines.steer(for: u) === pipelines.sphereSteerPipeline)
        made[0].steerKernel = { pipelines, _ in pipelines.sphereSteerPipeline }
        made[1].steerKernel = { pipelines, _ in pipelines.fieldOnlySteerPipeline }
        try Self.expectStepAlike(made, within: Self.sphereRounding)
    }

    /// The torus knot alone steps on the kernel with its guide alone as on the one with every
    /// field form's guide, from the same particles, to the sphere's rounding (ADR 0251): its
    /// guide's arithmetic too is ordered otherwise with the others compiled out. Measured one
    /// step at 4,096 on an M5 Max: positions 3.0e-8, velocities 3.8e-7, lights 2.4e-4. The
    /// knot's kernel compiled with the helix's guide fixed in its place fails it.
    @Test func theKnotKernelStepsAsTheFieldOnlyOne() throws {
        let made = try (0..<2).map { _ in
            try FlockShapeTests.live(.torusKnot, frames: 30, particles: 4_096, organic: true)
        }
        let u = try #require(made[0].lastStep)
        let pipelines = try FlockPipelines.forDevice(made[0].device)
        #expect(pipelines.steer(for: u) === pipelines.knotSteerPipeline)
        made[0].steerKernel = { pipelines, _ in pipelines.knotSteerPipeline }
        made[1].steerKernel = { pipelines, _ in pipelines.fieldOnlySteerPipeline }
        try Self.expectStepAlike(made, within: Self.sphereRounding)
    }

    /// The landscape alone steps on the kernel with its code alone as on the one with every
    /// audio-reactive kind's, from the same particles, to the rounding (ADR 0251). Measured
    /// one step at 4,096 on an M5 Max: positions 3.7e-9, velocities 6.0e-8, lights 0. The
    /// landscape's kernel compiled with the wave terrain's code fixed in its place fails it.
    @Test func theLandscapeKernelStepsAsTheMusicOne() throws {
        let made = try (0..<2).map { _ in
            try FlockShapeTests.live(.landscape, frames: 30, particles: 4_096, organic: true)
        }
        let u = try #require(made[0].lastStep)
        let pipelines = try FlockPipelines.forDevice(made[0].device)
        #expect(pipelines.steer(for: u) === pipelines.landscapeSteerPipeline)
        made[0].steerKernel = { pipelines, _ in pipelines.landscapeSteerPipeline }
        made[1].steerKernel = { pipelines, _ in pipelines.musicSteerPipeline }
        try Self.expectStepAlike(made)
    }

    /// The mirror's planes, the tunnel's walls, the columns' pillars and the rings' hoops alone
    /// step on the rebuilt forms' kernel pinned to their guide as on the one with every guide,
    /// from the same particles, to the sphere's fade step (ADR 0363): with the other guides,
    /// the audio-reactive kinds' code and the places' compiled out the compiler orders their
    /// arithmetic otherwise, as it does the sphere's. Measured one step at 4,096 on an M5 Max:
    /// positions 6.1e-8, 8.9e-8, 3.7e-9 and 1.5e-8, velocities 3.7e-6, 4.9e-6, 6.0e-8 and
    /// 1.2e-7, lights 9.8e-4, 3.1e-5, 0 and 0, mirror, walls, pillars and hoops. The mirror and
    /// the walls each pinned to the other's guide fail it.
    @Test(arguments: [Formation.mirror, .tunnel, .columns, .rings])
    func aPinnedKernelStepsAsTheRebuiltOne(_ formation: Formation) throws {
        let form = Self.pinnedForm(formation)
        let made = try (0..<2).map { _ in
            try FlockShapeTests.live(formation, frames: 30, particles: 4_096, organic: true)
        }
        let u = try #require(made[0].lastStep)
        let pipelines = try FlockPipelines.forDevice(made[0].device)
        #expect(pipelines.steer(for: u) === pipelines.pinnedSteerPipeline(form))
        made[0].steerKernel = { pipelines, _ in pipelines.pinnedSteerPipeline(form) }
        made[1].steerKernel = { pipelines, _ in pipelines.rebuiltSteerPipeline }
        for renderer in made { try Self.step(renderer, frames: 1) }
        let (now, other) = (try made[0].readVelocities(), try made[1].readVelocities())
        let positions = Self.farthest(try made[0].readPositions(), try made[1].readPositions())
        let (worst, mean) = (Self.farthest(now, other), Self.meanApart(now, other))
        let lights = Self.farthest(try made[0].readLights(), try made[1].readLights())
        let apart = "positions \(positions), velocities \(worst), mean \(mean), lights \(lights)"
        #expect(
            positions <= Self.sphereFadeStep.worst && worst <= Self.sphereFadeStep.worst, "\(apart)"
        )
        #expect(mean <= Self.sphereFadeStep.mean, "\(apart)")
        #expect(lights <= Self.lightRounding, "\(apart)")
    }

    /// A lone mirror, tunnel, columns and rings over loud music step on the kernel pinned to
    /// their guide as on the rebuilt forms' kernel with every guide, to the same bound as
    /// `aPinnedKernelStepsAsTheRebuiltOne` (ADR 0363), so no audio-driven term is missing
    /// from the pinned one: hard techno's live features with the panel at its defaults (the
    /// level, the kick's hits and thump, the bass, the beat), and the breath's swell, the
    /// snare's shear, the hat's jolt, the build's rise and the drop's throw set on, which the
    /// director's score would. The lights to one unit in their last place (`lightPlaces`). The
    /// breath compiled out of the pinned kernels alone fails it.
    @Test(arguments: [Formation.mirror, .tunnel, .columns, .rings])
    func aPinnedKernelStepsLoudMusicAsTheRebuiltOne(_ formation: Formation) throws {
        let form = Self.pinnedForm(formation)
        let source = OrganicStills.source("hard")
        let made = try (0..<2).map { _ in
            let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4_096)
            made.restingShapes.organic.isOn = true
            made.restingShapes.organic.showsAwaiting = true
            made.tuning[.director] = 0
            // The bound was measured on the view before ADR 0446's glide, and the claim is about
            // the kernels' terms, not the camera: with the glide the kernels' known float
            // difference lands on loud-lit particles, 2 to 4 units on the mirror and tunnel.
            made.tuning[.cameraGlide] = 0
            // So too Density Drag (ADR 0483): its speeds put the kernels' lights 2 units apart
            // on the mirror and tunnel.
            made.tuning.holdFlockLevers()
            made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
            made.steerUniforms = { u in
                u.breath = SIMD4(0.8, 0.4, 0, 0)
                (u.snare, u.snareWay, u.snareAxis) = (
                    SIMD4(1.5, 0.6, 0.3, 0.5), SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0)
                )
                u.hat = SIMD4(2, 0.4, 0.3, 0.5)
                (u.pulse, u.lift) = (SIMD4(0.6, 0.3, 0, 0), SIMD4(0, 0.2, 0, 0))
                u.release = SIMD4(1, 0.5, 0, 0)
            }
            return made
        }
        var shaping = (0..<2).map { _ in AudioShaping() }
        func step(_ frame: Int) throws {
            for (index, renderer) in made.enumerated() {
                let commands = try #require(renderer.makeCommandBuffer())
                let features = shaping[index].features(
                    live: source(Double(frame) / 60), mode: .live,
                    smoothingSeconds: renderer.tuning[.audioSmoothing], dt: 1.0 / 60)
                renderer.encodeStep(features: features, dt: 1.0 / 60, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
        }
        for frame in 0..<60 { try step(frame) }
        let pipelines = try FlockPipelines.forDevice(made[0].device)
        #expect(try made[0].readVelocities() == made[1].readVelocities())
        made[0].steerKernel = { pipelines, _ in pipelines.pinnedSteerPipeline(form) }
        made[1].steerKernel = { pipelines, _ in pipelines.rebuiltSteerPipeline }
        try step(60)
        let u = try #require(made[0].lastStep)
        #expect(u.shapeKinds.x == Float(form.rawValue) && u.organicA.x > 0)
        // The music's own: the kick's hits and thump (the rest are set above, past `lastStep`).
        #expect(u.kick.x > 0 && u.hits.x > 0 && u.kick.y != 0)
        #expect(pipelines.steer(for: u) === pipelines.pinnedSteerPipeline(form))
        let (now, other) = (try made[0].readVelocities(), try made[1].readVelocities())
        let positions = Self.farthest(try made[0].readPositions(), try made[1].readPositions())
        let (worst, mean) = (Self.farthest(now, other), Self.meanApart(now, other))
        let lights = Self.lightPlaces(try made[0].readLights(), try made[1].readLights())
        let apart =
            "positions \(positions), velocities \(worst), mean \(mean), lights \(lights) units in the last place"
        #expect(
            positions <= Self.sphereFadeStep.worst && worst <= Self.sphereFadeStep.worst, "\(apart)"
        )
        #expect(mean <= Self.sphereFadeStep.mean, "\(apart)")
        #expect(lights <= 1, "\(apart)")
    }

    /// The field form a formation shows alone under the treatment, on the kernel pinned to it
    /// (ADR 0363).
    static func pinnedForm(_ formation: Formation) -> ShapeKind {
        switch formation {
        case .mirror: .mirror
        case .tunnel: .walls
        case .columns: .pillars
        default: .hoops
        }
    }

    /// The largest difference between `a`'s and `b`'s lights, element by element, in units in
    /// the last place of a half float at the larger of the two: the loud music lights particles
    /// past 4, where one unit is 0.0039, beyond `lightRounding`'s one unit at 2. Measured with
    /// the loud music: 1 unit on an M1 Max, the mirror's lights.
    static func lightPlaces(_ a: [SIMD4<Float>], _ b: [SIMD4<Float>]) -> Float {
        zip(a, b).reduce(Float(0)) { most, pair in
            (0..<4).reduce(most) { most, lane in
                let larger = max(abs(pair.0[lane]), abs(pair.1[lane]))
                let unit = Float(
                    sign: .plus, exponent: max(larger.exponent, -14) - 10, significand: 1)
                return max(most, abs(pair.0[lane] - pair.1[lane]) / unit)
            }
        }
    }

    /// Steps the two renderers once and expects their particles alike to the rounding.
    static func expectStepAlike(
        _ made: [FlockRenderer],
        within bound: (positions: Float, velocities: Float, lights: Float) = (
            rounding, rounding, lightRounding
        )
    ) throws {
        for renderer in made { try Self.step(renderer, frames: 1) }
        let positions = Self.farthest(try made[0].readPositions(), try made[1].readPositions())
        let velocities = Self.farthest(
            try made[0].readVelocities(), try made[1].readVelocities())
        let lights = Self.farthest(try made[0].readLights(), try made[1].readLights())
        let apart = "positions \(positions), velocities \(velocities), lights \(lights)"
        #expect(positions <= bound.positions && velocities <= bound.velocities, "\(apart)")
        #expect(lights <= bound.lights, "\(apart)")
    }

    /// The knot's share of the fade `theKernelSwitchIsInvisibleInAFade` plays at `frame`: whole
    /// and alone for 15 frames, the helix in over 20 from a weight above 0, whole for 5, out
    /// over 20 to a weight above 0, and the knot alone again.
    static func knotShare(_ frame: Int) -> Float {
        let f = Float(frame)
        if f < 15 { return 1 }
        if f < 35 { return 1 - (f - 14) / 20 }
        if f < 40 { return 0 }
        return min((f - 39) / 20, 1)
    }

    /// The pick of the steer kernel is invisible: through a fade from a shape of places into the
    /// helix and back, which picks the shapes' kernel, the fields' and, with the helix alone,
    /// the fields' alone, the kernels picked step every particle as the fields' kernel does
    /// throughout, to the rounding, and no frame's mean change of velocity stands out from its
    /// neighbours'. A pick a frame late, the knot's kernel for the frame the helix enters,
    /// put a particle 0.066 apart in that frame; one keyed to the first slot alone did the
    /// same, 6.9 apart three frames on, and as the helix left the first slot the mean jumped
    /// 2.7 times its neighbours'. The sphere and the torus knot, with kernels of their own
    /// too, are held to the sphere's rounding there. The landscape fades in the same way
    /// against the audio-reactive kernel, the tunnel dropped from its slot once out, as
    /// `ShapeMix` drops it, so the landscape's own kernel is picked, held to the rounding up
    /// to that kernel's first step (8.9e-8 on the M5 Max); past it the flocks part, up to
    /// 1.8e-4 at worst 20 frames on, the mean 7e-9. The mirror's planes and the tunnel's walls
    /// fade in the same way against the rebuilt forms' kernel with every guide, alone on the
    /// kernel pinned to them (ADR 0363), held to the sphere's fade step up to its first step:
    /// 1.2e-5 and 7.7e-7 at worst on an M5 Max, the mean 1.1e-8 and 6.3e-9; before it, the
    /// tunnel's places on the shapes' kernel and the mix on the rebuilt one, 0 apart.
    @Test(arguments: [Formation.helix, .sphere, .torusKnot, .landscape, .mirror, .tunnel])
    func theKernelSwitchIsInvisibleInAFade(_ formation: Formation) throws {
        let field: ShapeKind =
            switch formation {
            case .sphere: .sphere
            case .torusKnot: .torusKnot
            case .landscape: .landscape
            case .mirror: .mirror
            case .tunnel: .walls
            default: .helix
            }
        let rebuilt = [ShapeKind.mirror, .walls].contains(field)
        let made = try (0..<2).map { _ in
            try FlockShapeTests.live(formation, frames: 30, particles: 4_096, organic: true)
        }
        let clock = Clock()
        for renderer in made {
            renderer.steerUniforms = { u in
                let knot = Self.knotShare(clock.frame)
                let pull = u.shapeWeights.x + u.shapeWeights.y
                Self.trade(&u, from: field, share: knot, pull: pull)
                if knot >= 1 {
                    u.shapeKinds = SIMD4(Float(ShapeKind.tunnel.rawValue), 2, 0, 0)
                    (u.shapeWeights.x, u.shapeWeights.y) = (pull, 0)
                }
                if knot <= 0 && field == .landscape {
                    u.shapeKinds = SIMD4(Float(field.rawValue), u.shapeKinds.y, 0, 0)
                    (u.shapeWeights.x, u.shapeWeights.y) = (pull, 0)
                }
            }
        }
        let general = field == .landscape
        made[1].steerKernel = { pipelines, _ in
            rebuilt
                ? pipelines.rebuiltSteerPipeline
                : general ? pipelines.musicSteerPipeline : pipelines.fieldSteerPipeline
        }
        made[0].steerKernel = { pipelines, u in
            let picked = pipelines.steer(for: u)
            clock.picked = picked
            return picked
        }
        let pipelines = try FlockPipelines.forDevice(made[0].device)
        var last = try made[0].readVelocities()
        var changes: [Float] = []
        // The first frame the field form is alone, on its own kernel.
        let alone = try #require((0..<70).first { Self.knotShare($0) == 0 })
        for frame in 0..<70 {
            for renderer in made { try Self.step(renderer, frames: 1) }
            let knot = Self.knotShare(clock.frame)
            let expected =
                knot >= 1
                ? pipelines.shapeSteerPipeline
                : knot > 0
                    ? (rebuilt
                        ? pipelines.rebuiltSteerPipeline
                        : general ? pipelines.musicSteerPipeline : pipelines.fieldSteerPipeline)
                    : rebuilt
                        ? pipelines.pinnedSteerPipeline(field)
                        : field == .landscape
                            ? pipelines.landscapeSteerPipeline
                            : field == .sphere
                                ? pipelines.sphereSteerPipeline
                                : field == .torusKnot
                                    ? pipelines.knotSteerPipeline : pipelines.helixSteerPipeline
            #expect(clock.picked === expected, "frame \(frame): knot at \(knot)")
            clock.frame += 1
            let now = try made[0].readVelocities()
            let apart = Self.farthest(now, try made[1].readVelocities())
            if field == .sphere || field == .torusKnot || rebuilt {
                // Up to the sphere's, the knot's or the pinned kernel's first step, from the
                // same particles; past it the two flocks part as any rounding grows.
                if frame <= alone {
                    let mean = Self.meanApart(now, try made[1].readVelocities())
                    #expect(
                        apart <= Self.sphereFadeStep.worst && mean <= Self.sphereFadeStep.mean,
                        "frame \(frame): \(apart) at most, \(mean) on average from the fields' kernel"
                    )
                }
            } else if field == .helix || frame <= alone {
                // The landscape's kernel too, up to its first step.
                #expect(apart <= Self.rounding, "frame \(frame): \(apart) from the general kernel")
            }
            let change = zip(now, last).reduce(Float(0)) { sum, pair in
                sum
                    + simd_length(
                        SIMD3(pair.0.x, pair.0.y, pair.0.z) - SIMD3(pair.1.x, pair.1.y, pair.1.z))
            }
            changes.append(change / Float(now.count))
            last = now
        }
        // From frame 10, past the settling from the helix alone to the knot alone.
        for frame in 10..<(changes.count - 4) {
            let around = (Array(changes[(frame - 4)..<frame]) + changes[(frame + 1)...(frame + 4)])
                .sorted()
            let neighbours = (around[3] + around[4]) / 2
            #expect(
                changes[frame] < 2 * neighbours,
                "frame \(frame): \(changes[frame]) against \(neighbours) around it")
        }
    }

    /// The frame a step is on, for a fade the steer uniforms play, and the steer kernel the
    /// step picked.
    final class Clock {
        var frame = 0
        var picked: MTLComputePipelineState?
    }

    /// `u`'s shapes `field`, the helix unless said, and `other`, `other` at `share` of the
    /// shapes' `pull`, the stronger in the first slot, as `ShapeMix` puts them: the slots swap
    /// halfway.
    // The "knot" of these fades is the tunnel, a shape of places; the torus knot and the
    // Möbius strip are field forms (ADR 0302, 0304).
    static func trade(
        _ u: inout FlockUniforms, from field: ShapeKind = .helix, to other: ShapeKind = .tunnel,
        share: Float, pull: Float
    ) {
        let helix = SIMD2(Float(field.rawValue), u.shapeKinds.y)
        let next = SIMD2(Float(other.rawValue), 2)
        let nextLeads = share > 0.5
        u.shapeKinds = SIMD4(
            lowHalf: nextLeads ? next : helix, highHalf: nextLeads ? helix : next)
        let weights = SIMD2(pull * (1 - share), pull * share)
        u.shapeWeights.x = nextLeads ? weights.y : weights.x
        u.shapeWeights.y = nextLeads ? weights.x : weights.y
    }

    /// The largest frame's change in the particles' velocities while the helix and the knot
    /// trade weights over 2 s, leaving the helix or `entering` it, against the median frame's:
    /// a field form falling back to its places, or switching on in a frame, jumps every
    /// particle at once. A field that fell back to its places in the second slot measured
    /// 11.5 times the median leaving the helix. 5,000 particles after 2 s settle as 20,000
    /// after 5 s do for this, in under half the time.
    static let fadeParticles = 5_000
    static func jump(entering: Bool) throws -> (most: Float, median: Float) {
        let made = try FlockShapeTests.live(
            .helix, frames: 120, particles: Self.fadeParticles, organic: true)
        let clock = Clock()
        clock.frame = -120
        made.steerUniforms = { u in
            let t = min(max(Float(clock.frame) / 120, 0), 1)
            let knot = entering ? 1 - t : t
            let pull = u.shapeWeights.x + u.shapeWeights.y
            Self.trade(&u, share: knot, pull: pull)
        }
        try step(made, frames: 120)
        clock.frame = 0
        var last = try made.readVelocities()
        var changes: [Float] = []
        for _ in 0..<150 {
            try Self.step(made, frames: 1)
            clock.frame += 1
            let now = try made.readVelocities()
            let change = zip(now, last).reduce(Float(0)) { sum, pair in
                sum
                    + simd_length(
                        SIMD3(pair.0.x, pair.0.y, pair.0.z) - SIMD3(pair.1.x, pair.1.y, pair.1.z))
            }
            changes.append(change / Float(now.count))
            last = now
        }
        let sorted = changes.sorted()
        return (sorted.last!, sorted[sorted.count / 2])
    }

    @Test(arguments: [false, true])
    func aFieldFormsFadeIsContinuous(_ entering: Bool) throws {
        let jump = try Self.jump(entering: entering)
        #expect(jump.most < 4 * jump.median, "\(jump)")
    }

    /// The organic shaders' functions alone, for particles at fixed places and velocities.
    static let probes = """

        kernel void probeShapeHold(constant FlockUniforms &u [[buffer(0)]],
                                   constant float4 *points [[buffer(1)]],
                                   constant float4 *velocities [[buffer(2)]],
                                   device float4 *out [[buffer(3)]],
                                   uint id [[thread_position_in_grid]]) {
            ShapeHold hold = shapeHold(points[id].xyz, velocities[id].xyz, id, u);
            out[2 * id] = float4(hold.pull, hold.bound);
            out[2 * id + 1] = float4(hold.give, 0.0, 0.0, 0.0);
        }

        kernel void probeHelixField(constant FlockUniforms &u [[buffer(0)]],
                                    constant float4 *points [[buffer(1)]],
                                    constant float4 *velocities [[buffer(2)]],
                                    device float4 *out [[buffer(3)]],
                                    uint id [[thread_position_in_grid]]) {
            float3 a = u.axis.xyz;
            float3 b = sideOf(a);
            ShapeHold hold = organicField(points[id].xyz, velocities[id].xyz, id, 1u, 1.0,
                                          u.shapeWeights.x + u.shapeWeights.y, a, b, cross(a, b), u);
            out[id] = float4(hold.pull, 0.0);
        }

        kernel void probeOrganicLight(constant FlockUniforms &u [[buffer(0)]],
                                      constant float4 *points [[buffer(1)]],
                                      constant float4 *velocities [[buffer(2)]],
                                      device float4 *out [[buffer(3)]],
                                      uint id [[thread_position_in_grid]]) {
            ShapeHold hold = shapeHold(points[id].xyz, velocities[id].xyz, id, u);
            out[id] = float4(organicLight(float3(1.0), hold, id, 2.0, 1.0, u), hold.organic);
        }
        """

    /// A kernel of `probes` over `count` particles, 4,096 unless given, at fixed places and
    /// velocities, in balls of 1.2 and 0.5 shape radii, with the helix's uniforms from the
    /// panel, the treatment in.
    struct Probe {
        let count: Int
        var u: FlockUniforms
        let pipeline: MTLComputePipelineState
        let queue: MTLCommandQueue
        let points: MTLBuffer
        let velocities: MTLBuffer
        let out: MTLBuffer
        let outputs: Int

        init(kernel: String, outputs: Int, count: Int = 4_096) throws {
            self.count = count
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: count)
            renderer.tuning[.director] = 0
            renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .helix)!)
            for _ in 0..<2 {
                _ = renderer.makeUniforms(.untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
            }
            u = renderer.makeUniforms(.untapped, dt: 1 / 60, headroom: 1, width: 64, height: 64)
            u.organicA.x = 1
            let radius = u.shapeWeights.z
            var random = SeededRandom(seed: 11)
            func ball(_ radius: Float) -> SIMD4<Float> {
                while true {
                    let p = SIMD3(random.next(), random.next(), random.next()) * 2 - 1
                    if simd_length(p) <= 1 { return SIMD4(p * radius, 0) }
                }
            }
            let device = renderer.device
            let options = MTLCompileOptions()
            options.languageVersion = .version2_4
            let library = try device.makeLibrary(
                source: FlockShaders.source + OrganicShapeTests.probes, options: options)
            let values = FlockPipelines.steerValues(
                FlockPipelines.steerCode(shapes: true, music: false, field: true, places: true))
            pipeline = try device.makeComputePipelineState(
                function: library.makeFunction(name: kernel, constantValues: values))
            queue = try #require(device.makeCommandQueue())
            func buffer(_ values: [SIMD4<Float>]) throws -> MTLBuffer {
                try #require(
                    values.withUnsafeBytes {
                        device.makeBuffer(
                            bytes: $0.baseAddress!, length: $0.count, options: .storageModeShared)
                    })
            }
            points = try buffer((0..<count).map { _ in ball(1.2 * radius) })
            velocities = try buffer((0..<count).map { _ in ball(0.5 * radius) })
            out = try buffer([SIMD4<Float>](repeating: .zero, count: outputs * count))
            self.outputs = outputs
        }

        /// The kernel's `outputs` values for each particle, one after another, under `u`.
        func run() throws -> [SIMD4<Float>] {
            var u = u
            let commands = try #require(queue.makeCommandBuffer())
            let encoder = try #require(commands.makeComputeCommandEncoder())
            encoder.setComputePipelineState(pipeline)
            encoder.setBytes(&u, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.setBuffer(points, offset: 0, index: 1)
            encoder.setBuffer(velocities, offset: 0, index: 2)
            encoder.setBuffer(out, offset: 0, index: 3)
            encoder.dispatchThreads(
                MTLSize(width: count, height: 1, depth: 1),
                threadsPerThreadgroup: MTLSize(width: 64, height: 1, depth: 1))
            encoder.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
            let total = outputs * count
            let pointer = out.contents().bindMemory(to: SIMD4<Float>.self, capacity: total)
            return Array(UnsafeBufferPointer(start: pointer, count: total))
        }
    }

    /// Each particle's hold from the shapes, at a fixed place and velocity, while the helix
    /// and `other` trade weights over 300 steps, leaving the helix or `entering` it, at
    /// `prominence`. The wipe hands each particle from one shape to the other over 15% of the
    /// fade, so its pull, how bound it is and how much of its steering it gives up move by at
    /// most a fifth of their largest in a step. A field that ignored its share would let go of
    /// a particle in one step at the wipe's end, and one that fell back to its places in the
    /// second slot, when the slots swap. From the helix to the sphere, a field in both slots,
    /// a give set by the second slot alone stepped from the prominence to 1 at the wipe's
    /// start, the whole of its largest. The field's give is the prominence, so the step shows
    /// only under 1.
    @Test(arguments: [
        (ShapeKind.torusKnot, false, Float(1)), (.torusKnot, true, 1), (.sphere, false, 0.5),
        (.sphere, true, 0.5),
    ])
    func eachParticlesHoldFollowsItsShare(
        _ other: ShapeKind, _ entering: Bool, _ prominence: Float
    ) throws {
        // 1,024 particles: each fails under either change above as 4,096 do, in a quarter of
        // the time, which keeps VisualizerTests inside its GPU budget.
        var probe = try Probe(kernel: "probeShapeHold", outputs: 2, count: 1_024)
        probe.u.organicA.x = prominence
        let count = probe.count
        let pull = probe.u.shapeWeights.x + probe.u.shapeWeights.y
        // Each particle's pull, how bound it is and how much of its steering it keeps, 1 less
        // its give: their largest and their largest step.
        func sizes(_ out: [SIMD4<Float>], _ id: Int) -> SIMD3<Float> {
            let hold = out[2 * id]
            return SIMD3(simd_length(SIMD3(hold.x, hold.y, hold.z)), hold.w, 1 - out[2 * id + 1].x)
        }
        var largest = [SIMD3<Float>](repeating: .zero, count: count)
        var steps = [SIMD3<Float>](repeating: .zero, count: count)
        var last: [SIMD4<Float>]?
        let fade = 300
        for index in 0...fade {
            let t = Float(index) / Float(fade)
            Self.trade(&probe.u, to: other, share: entering ? 1 - t : t, pull: pull)
            let now = try probe.run()
            for id in 0..<count {
                largest[id] = simd_max(largest[id], sizes(now, id))
                guard let before = last else { continue }
                let moved = now[2 * id] - before[2 * id]
                let kept = abs(sizes(now, id) - sizes(before, id))
                steps[id] = simd_max(
                    steps[id], SIMD3(simd_length(SIMD3(moved.x, moved.y, moved.z)), kept.y, kept.z))
            }
            last = now
        }
        let floor = 1e-3 * (largest.map(\.x).max() ?? 0)
        let worst = zip(steps, largest).reduce(SIMD3<Float>.zero) { worst, pair in
            let (step, size) = pair
            return simd_max(
                worst,
                SIMD3(
                    size.x > floor ? step.x / size.x : 0, size.y > 1e-3 ? step.y / size.y : 0,
                    size.z > 1e-3 ? step.z / size.z : 0))
        }
        #expect(
            worst.x < 0.2 && worst.y < 0.2 && worst.z < 0.2, "a step moved \(worst) of the largest")
    }

    /// The helix field's pull on particles at fixed places and velocities as the strand count
    /// grows from 1.9 to 2.1 in steps of 0.001: the mean change of pull in the steps around a
    /// new strand's birth, at 2.001, stays within a few times the median step's. Every step
    /// moves a few particles across the line between two strands, from one's pull to the
    /// other's; one such particle lifted a step elsewhere to 3.7 times the median, so the test
    /// reads only the birth's steps. A new strand is born on the first, so the particles that
    /// find it nearer keep their pull; one weighted by its fraction took it from them there,
    /// 183 times the median.
    @Test func aNewStrandKeepsItsParticlesPull() throws {
        var probe = try Probe(kernel: "probeHelixField", outputs: 1)
        var changes: [Float] = []
        var last: [SIMD4<Float>]?
        for index in 0...200 {
            probe.u.organicE.w = 1.9 + Float(index) * 0.001
            let now = try probe.run()
            if let last {
                let change = zip(now, last).reduce(Float(0)) { sum, pair in
                    sum
                        + simd_length(
                            SIMD3(pair.0.x, pair.0.y, pair.0.z)
                                - SIMD3(pair.1.x, pair.1.y, pair.1.z))
                }
                changes.append(change / Float(now.count))
            }
            last = now
        }
        // The steps from 1.998 to 2.005, where the count's whole number changes.
        let birth = changes[98..<105].max()!
        let median = changes.sorted()[changes.count / 2]
        #expect(birth < 4 * median, "\((birth, median))")
    }

    /// The free flock's light, 2 world units from the lens with no depth dimming, with the
    /// form fully present: 0.08 of its own with the camera outside, so the form has black
    /// round it, and raised to `organicFreeLightInside`'s 0.2 with the camera inside or close,
    /// where the flock round the camera is the frame's depth and not grain round an object.
    /// Inside, the light is the hold's: the mean of the particles held by over a tenth is over
    /// 20 times the free flock's (8.6 times when the free light rose to 0.6 and the among gain
    /// was 5), so the strands read brighter than the haze.
    @Test func theFreeFlockLightsUpWithTheCameraInside() throws {
        var probe = try Probe(kernel: "probeOrganicLight", outputs: 1)
        probe.u.organicE.y = 0
        func lights(inward: Float) throws -> (free: Float, held: Float) {
            probe.u.organicE.z = inward
            let run = try probe.run()
            let free = run.filter { $0.w == 0 }
            let held = run.filter { $0.w > 0.1 }
            #expect(free.count > 100 && held.count > 50)
            func mean(_ lights: [SIMD4<Float>]) -> Float {
                lights.map(\.x).reduce(0, +) / Float(max(lights.count, 1))
            }
            return (mean(free), mean(held))
        }
        let outside = try lights(inward: 0)
        let inside = try lights(inward: 1)
        #expect(abs(outside.free - 0.08) < 0.01, "outside \(outside)")
        #expect(abs(inside.free - 0.2) < 0.02, "inside \(inside)")
        #expect(inside.held > 20 * inside.free, "inside \(inside)")
    }

    /// The helix's skeleton held 6 s at 10 to 120 frames a second turns its particles
    /// about as hard, its mean acceleration over a step: one that chattered across its line at
    /// a slow frame rate would throw them back and forth each step there.
    @Test func itsSkeletonHoldsAtAnyFrameRate() throws {
        func speed(_ fps: Float) throws -> Float {
            let made = try FlockShapeTests.live(
                .helix, frames: 1, particles: Self.particles, organic: true)
            // Every particle on the skeleton, at full prominence.
            made.steerUniforms = { u in u.organicA = SIMD4(1, 1, u.organicA.z, u.organicA.w) }
            try Self.step(made, frames: Int(6 * fps), dt: 1 / fps)
            let before = try made.readVelocities()
            try Self.step(made, frames: 1, dt: 1 / fps)
            let after = try made.readVelocities()
            let change = zip(after, before).reduce(Float(0)) { sum, pair in
                sum
                    + simd_length(
                        SIMD3(pair.0.x, pair.0.y, pair.0.z) - SIMD3(pair.1.x, pair.1.y, pair.1.z))
            }
            return change / Float(after.count) * fps
        }
        let speeds = try [10, 15, 30, 60, 120].map { try speed(Float($0)) }
        #expect(speeds.max()! < 1.25 * speeds.min()!, "\(speeds)")
    }
}
