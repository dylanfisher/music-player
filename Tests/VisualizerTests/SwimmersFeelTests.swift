import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The swimmers feeling the body (ADR 0440), on this Mac's GPU: 16k particles under a swimmers
/// draw the director is held to, to `SwimmersWiringTests`' music, a kick each half second and a
/// snare between.
@Suite(.largeStack) struct SwimmersFeelTests {
    typealias Wiring = SwimmersWiringTests
    static let share: Float = 0.4
    static let draw = Swimmers.Draw(share: share, drums: 1)
    /// The ceiling on each test's GPU runs, timed in the body.
    static let ceiling = Duration.seconds(90)

    static func timed<T>(_ body: () throws -> T) rethrows -> T {
        var result: T?
        let took = try ContinuousClock().measure { result = try body() }
        #expect(took < ceiling, "took \(took)")
        return result!
    }

    /// A renderer at Swimmers feel the body `feel`; `hold` holds its draw and the snare's
    /// target.
    static func renderer(feel: Double) throws -> FlockRenderer {
        let made = try Wiring.renderer()
        made.tuning[.swimmersFeel] = feel
        // A bare drum loop with no hats can read as a swell (ADR 0550), which moves the body.
        (made.tuning[.swellStir], made.tuning[.wobbleRock]) = (0, 0)
        // The drums' floor starts a throw before a test's own, which a running throw ignores.
        made.tuning[.drumPresence] = 0
        // It turns the body's own headings, which the hits here are measured along (ADR 0585).
        made.tuning[.sharedDrift] = 0
        return made
    }

    static func hold(_ made: FlockRenderer, target: SnareTarget.Who?) -> (Int) -> Void {
        { frame in
            if frame == 1 {
                made.director.heardSnare.swimmers.pinned = draw
                made.director.heardSnare.target.pinned = target
            }
        }
    }

    static func swims(_ index: Int) -> Bool { Swimmers.released(UInt32(index), share: share) }

    /// The swimmers' moves from `a` to `b`, and where they were in `a`.
    static func moves(_ a: [SIMD3<Float>], _ b: [SIMD3<Float>], swimmers: Bool) -> (
        moves: [SIMD3<Float>], at: [SIMD3<Float>]
    ) {
        var moves: [SIMD3<Float>] = []
        var at: [SIMD3<Float>] = []
        for index in a.indices where swims(index) == swimmers {
            moves.append(b[index] - a[index])
            at.append(a[index])
        }
        return (moves, at)
    }

    /// At Swimmers feel the body 0 the coupling's lane is 0 and the snare takes the body
    /// whatever the look drew: a run with the snare's target held to the swimmers steps and
    /// draws bit for bit as one held to the body, through kicks and snares. Mutations: the lane
    /// not taking the lever, or the target not falling back to the body at 0, fails.
    @Test func atFeelZeroTheSnareTakesTheBodyAndNothingCouples() throws {
        try Self.timed {
            func run(_ target: SnareTarget.Who) throws -> (
                positions: [SIMD4<Float>], feel: SIMD4<Float>
            ) {
                let made = try Self.renderer(feel: 0)
                try Wiring.steps(
                    made, 0..<(Wiring.settled + 30), change: Self.hold(made, target: target))
                return (try made.readPositions(), try #require(made.lastStep).swimFeel)
            }
            let body = try run(.body)
            let swimmers = try run(.swimmers)
            #expect(body.feel == .zero && swimmers.feel == .zero)
            #expect(body.positions == swimmers.positions)
        }
    }

    /// Coupled, the swimmers are drawn in toward the body: their mean distance from the
    /// body's centre, over the body's own, falls by a twentieth or more against Swimmers feel
    /// the body 0, where the body's density pushes them out toward a shell round it. Mutation: the gather's share at 0
    /// fails.
    @Test func coupledSwimmersAreDrawnIn() throws {
        try Self.timed {
            func run(feel: Double) throws -> SwimmerPlacement.Measure {
                let made = try Self.renderer(feel: feel)
                // Slow Body weakens the forces (plan item 29), the gather with them, so the
                // swimmers are drawn in less by these frames.
                made.tuning[.slowBody] = 0
                // The music coming in at once reads as a crash that rings on through these
                // frames, whose shell (ADR 0471) throws the outer swimmers back out.
                made.tuning[.crashAnswer] = 0
                try Wiring.steps(
                    made, 0..<(Wiring.settled + 120), change: Self.hold(made, target: nil))
                let step = try #require(made.lastStep)
                return SwimmerPlacement.measure(
                    positions: try made.readPositions(), velocities: try made.readVelocities(),
                    share: Self.share, settle: step.steer.z,
                    top: SwimmerShaders.topShare * step.softSpeed.z,
                    viewProjection: try #require(made.pose).viewProjection)
            }
            let off = try run(feel: 0)
            let on = try run(feel: 1)
            print("swimmers placed, feel 0: \(off.line)\nfeel 1: \(on.line)")
            #expect(on.radius < 0.95 * off.radius, "radius \(off.radius) to \(on.radius)")
        }
    }

    /// A piano's struck note lights the coupled swimmers near it as it lights the body: 4 s of
    /// piano with the note struck for the last 0.2 s against the same run with none, the
    /// swimmers near the line of sight through the place the note landed (`FlockUniforms.notes`,
    /// which a note's drawn place moves, ADR 0450) over a third brighter, their brightest
    /// hundredth. Mutation: the glint's light left off the swimmers fails.
    @Test func aStruckNoteLightsTheSwimmers() throws {
        try Self.timed {
            func run(struck: Bool) throws -> (
                lights: [Float], positions: [SIMD3<Float>], step: FlockUniforms?
            ) {
                let made = try Self.renderer(feel: 1)
                // Over 0 the note's light is a chain at its rift, not a glint's (ADR 0460).
                made.tuning[.flashTravel] = 0
                let commands = try #require(made.makeCommandBuffer())
                let change = Self.hold(made, target: nil)
                let steps = 4 * 60
                for frame in 0..<steps {
                    change(frame)
                    var features = PianoKeysTests.heard(piano: 0.9)
                    features.notes =
                        struck && frame >= steps - 12 ? SIMD8(81, 1, 0, 0, 0, 0, 0, 0) : .zero
                    made.encodeStep(features: features, dt: Wiring.step, on: commands)
                }
                commands.commit()
                commands.waitUntilCompleted()
                let lights = try made.readLights()
                return (
                    lights.map { $0.x + $0.y + $0.z }, Wiring.xyz(try made.readPositions()),
                    made.lastStep
                )
            }
            let on = try run(struck: true)
            let off = try run(struck: false)
            let step = try #require(on.step)
            let note = SIMD3(step.notes.0.x, step.notes.0.y, step.notes.0.z)
            let look = SIMD3(step.noteShape.x, step.noteShape.y, step.noteShape.z)
            #expect(step.notes.0.w > 0, "no note lit")
            // The swimmers within twice the glint's reach of the line of sight through it.
            let near = on.positions.indices.filter { index in
                guard Self.swims(index) else { return false }
                let offset = on.positions[index] - note
                let aside = offset - simd_dot(offset, look) * look
                return simd_length(aside) < 2 * step.noteShape.w
            }
            func brightest(_ lights: [Float]) -> Float {
                let sorted = near.map { lights[$0] }.sorted()
                let top = sorted.suffix(max(sorted.count / 100, 1))
                return top.reduce(0, +) / Float(max(top.count, 1))
            }
            let (dark, lit) = (brightest(off.lights), brightest(on.lights))
            print("swimmers near the note: \(near.count), brightest \(dark) to \(lit)")
            #expect(near.count >= 20, "\(near.count) swimmers near the note")
            #expect(lit > 1.3 * dark, "\(dark) to \(lit)")
        }
    }

    /// One step from the same flock with the orbs' attraction at 0 moves the swimmers when
    /// coupled; at 0 `SwimmersWiringTests.theReleasedFeelNoFormationPull` holds them bit for
    /// bit. Mutation: the orbs' share at 0 fails.
    @Test func coupledSwimmersFeelTheOrbs() throws {
        try Self.timed {
            func run(orbsOff: Bool) throws -> [SIMD3<Float>] {
                let made = try Self.renderer(feel: 1)
                made.tuning[.orbAttraction] = 0.5
                try Wiring.steps(made, 0..<Wiring.settled, change: Self.hold(made, target: nil))
                if orbsOff { made.tuning[.orbAttraction] = 0 }
                try Wiring.steps(made, Wiring.settled..<(Wiring.settled + 1))
                return Wiring.xyz(try made.readPositions())
            }
            let on = try run(orbsOff: false)
            let off = try run(orbsOff: true)
            var swimmers = 0
            var moved = 0
            for index in on.indices where Self.swims(index) {
                swimmers += 1
                if on[index] != off[index] { moved += 1 }
            }
            #expect(moved > swimmers / 2, "\(moved) of \(swimmers) swimmers felt the orbs")
        }
    }

    /// The rms of the swimmers' moves between two runs, and those moves' affine share.
    static func apart(_ a: [SIMD3<Float>], _ b: [SIMD3<Float>], swimmers: Bool = true) -> (
        rms: Double, affine: Double
    ) {
        let (moves, at) = Self.moves(b, a, swimmers: swimmers)
        let rigidity = HitStills.rigidity(moves, at: at)
        return (rigidity.rms, rigidity.affine)
    }

    /// The renderer's own hits held out from `from` on, and at `at` the step's direction
    /// changed by `hit`: so a run's one hit is the test's, as large as it asks.
    static func hitAt(
        _ made: FlockRenderer, at: Int, hit: @escaping (inout Direction) -> Void
    ) -> (Int) -> Void {
        { frame in
            let now = frame == at
            made.directing = { direction in
                direction.kickWave = 0
                direction.snareTwist = 0
                if now { hit(&direction) }
            }
        }
    }

    /// A kick's throw moves the coupled swimmers each its own way and they settle back to
    /// their own pace: against the same run with no kick, the swimmers are moved several times
    /// as far as at Swimmers feel the body 0, where only the body's density reaches them, the
    /// best affine map of the flock explains little of it, and 0.4 s on the change the
    /// kick made to their velocities is under half what it was as the throw went out.
    /// Mutation: the kick's share at 0 fails the move.
    @Test func aKickDisturbsTheSwimmersAndTheyComeBack() throws {
        try Self.timed {
            let kick = Wiring.settled + 10
            // As the throw goes out, at its height, and 0.4 s on.
            let reads = [kick + 2, kick + 8, kick + 24]
            func run(feel: Double, thrown: Bool) throws -> [[SIMD4<Float>]] {
                let made = try Self.renderer(feel: feel)
                try Wiring.steps(made, 0..<Wiring.settled, change: Self.hold(made, target: nil))
                let hit = Self.hitAt(made, at: kick) { $0.kickWave = thrown ? 1 : 0 }
                var read: [[SIMD4<Float>]] = []
                var from = Wiring.settled
                for until in reads {
                    try Wiring.steps(made, from..<until, change: hit)
                    read.append(
                        until == reads[1] ? try made.readPositions() : try made.readVelocities())
                    from = until
                }
                return read
            }
            func change(_ a: [SIMD4<Float>], _ b: [SIMD4<Float>]) -> Double {
                var sum = 0.0
                var count = 0
                for index in a.indices where Self.swims(index) {
                    sum += Double(
                        simd_length_squared(Wiring.xyz([a[index]])[0] - Wiring.xyz([b[index]])[0]))
                    count += 1
                }
                return (sum / Double(max(count, 1))).squareRoot()
            }
            var peaks: [Double] = []
            for feel in [0.0, 1.0] {
                let thrown = try run(feel: feel, thrown: true)
                let still = try run(feel: feel, thrown: false)
                let peak = Self.apart(Wiring.xyz(thrown[1]), Wiring.xyz(still[1]))
                let out = change(thrown[0], still[0])
                let after = change(thrown[2], still[2])
                print(
                    "kick on swimmers, feel \(feel): move rms \(peak.rms) affine \(peak.affine), "
                        + "velocity change \(out) going out, \(after) 0.4 s on")
                peaks.append(peak.rms)
                if feel == 1 {
                    #expect(peak.affine < 0.3, "affine share \(peak.affine)")
                    #expect(after < 0.5 * out, "velocity change \(out) to \(after)")
                }
            }
            #expect(peaks[1] > 3 * peaks[0], "the kick's move \(peaks[0]) to \(peaks[1])")
        }
    }

    /// With the snare's target the swimmers alone, the snare throws the swimmers along their
    /// own headings and leaves the body: against the same run with no snare, the body moves
    /// under a fifth as far as with the target the body, and the swimmers' moves point along
    /// their own velocities, where the body's throw sends them across the frame. Mutations:
    /// the body's lanes kept with the swimmers alone fails the body; the swimmers' throw not
    /// started fails the headings.
    @Test func theSnareThrowsTheSwimmersAloneWhenDrawnSo() throws {
        try Self.timed {
            let snare = Wiring.settled + 10
            let read = snare + 5
            func run(_ target: SnareTarget.Who, thrown: Bool) throws -> FlockRenderer {
                let made = try Self.renderer(feel: 1)
                try Wiring.steps(made, 0..<Wiring.settled, change: Self.hold(made, target: nil))
                let hit = Self.hitAt(made, at: snare) { $0.snareTwist = thrown ? 1 : 0 }
                try Wiring.steps(made, Wiring.settled..<read) { frame in
                    hit(frame)
                    let directing = made.directing
                    made.directing = { direction in
                        directing?(&direction)
                        direction.swimmers.snare = target
                    }
                }
                return made
            }
            let still = try run(.body, thrown: false)
            let places = Wiring.xyz(try still.readPositions())
            let headings = Wiring.xyz(try still.readVelocities())
            func along(_ moved: [SIMD3<Float>]) -> Double {
                var sum = 0.0
                var count = 0
                for index in places.indices where Self.swims(index) {
                    let move = moved[index] - places[index]
                    let speed = simd_length(headings[index])
                    guard speed > 1e-6, simd_length(move) > 1e-7 else { continue }
                    sum += Double(simd_dot(move, headings[index]) / (speed * simd_length(move)))
                    count += 1
                }
                return sum / Double(max(count, 1))
            }
            let alone = Wiring.xyz(try run(.swimmers, thrown: true).readPositions())
            let body = Wiring.xyz(try run(.body, thrown: true).readPositions())
            let aloneBody = Self.apart(alone, places, swimmers: false).rms
            let bodyBody = Self.apart(body, places, swimmers: false).rms
            let aloneSwim = Self.apart(alone, places)
            print(
                "snare: body moved \(aloneBody) alone against \(bodyBody); swimmers \(aloneSwim), "
                    + "along their way \(along(alone)) against \(along(body))")
            #expect(aloneBody < 0.2 * bodyBody, "body \(aloneBody) against \(bodyBody)")
            #expect(along(alone) > 0.4, "along \(along(alone))")
            #expect(along(body) < 0.35, "along \(along(body))")
            #expect(aloneSwim.affine < 0.3, "affine \(aloneSwim.affine)")
        }
    }
}
