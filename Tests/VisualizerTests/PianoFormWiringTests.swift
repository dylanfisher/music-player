import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// A piano note's answer on the form (ADR 0441) from the director to the steer pass, on this
/// Mac's GPU: each kind moves the particles of the form near the note's place the way it
/// should, and lets them come back. Each run is the director over 4 s of a piano held sure,
/// then one note held; against the same run with Piano Notes at 0 from the note on, so the
/// moves are the answer's own. The figures, with each kind's affine share (`HitStills`), go to
/// `.build/piano-form-wiring.txt`.
@Suite(.largeStack, .serialized) struct PianoFormWiringTests {
    static let dt: Float = 1.0 / 60
    static let particles = 32768
    /// The frames after the note the sphere's runs keep: each kind's peak, the punch's reading
    /// of its move back (half a second on), and 2.5 s on.
    static let sphereFrames = [11, 15, 18, 30, 150]
    /// The sphere's run with Piano Notes at 0 from the note, which every kind is measured
    /// against: from the note on no lane is lit, so the kind held makes no difference. One at
    /// each of `slowBodies`.
    static let sphereOffs = slowBodies.map { slow in
        seeds(slow).map { seed in
            Result {
                try run(
                    .swell, on: .sphere, frames: sphereFrames, answered: false, slow: slow,
                    seed: seed)
            }
        }
    }
    /// The track seeds a Slow Body is read over, their particles together: one at 0; over it the
    /// flow carries a pair of runs apart as far as the move, and one seed reads by the GPU's
    /// rounding (a press 0.8 back on `mbp2021`, 0.4 on the primary Mac).
    static func seeds(_ slow: Double) -> [UInt32] { slow == 0 ? [1] : [1, 2, 3, 4, 5, 6, 7, 8] }

    /// `kind`'s runs on the sphere at `slow`, a seed each, beside those with no note answered.
    static func spherePairs(_ kind: PianoForm.Kind, slow: Double) throws -> [(on: Run, off: Run)] {
        let offs = sphereOffs[try #require(slowBodies.firstIndex(of: slow))]
        return try zip(seeds(slow), offs).map { seed, off in
            let on = try run(
                kind, on: .sphere, frames: sphereFrames, answered: true, slow: slow, seed: seed)
            return (on, try off.get())
        }
    }
    /// The Slow Body (plan item 29) a hit's answer holds at: its default, the owner's candidate
    /// and its top.
    static let slowBodies = [0, 0.75, 1]
    /// The frame the note is struck, after the glints have come in.
    static let strike = 240
    /// A key a little right of and above the frame's middle, on the form.
    static let key: Float = {
        let range = LiveFeatures.noteKeys
        return Float(range.lowerBound) + 0.55 * Float(range.upperBound - range.lowerBound)
    }()

    static func features(_ frame: Int) -> LiveFeatures {
        var made = LiveFeatures(
            bands: SIMD16(repeating: 0.2), level: 0.4, onsets: .zero, isTapped: true,
            notes: .zero, piano: 0.9)
        if frame >= strike {
            made.notes = SIMD8(key, 0.9 * exp(-Float(frame - strike) * dt / 2), 0, 0, 0, 0, 0, 0)
        }
        return made
    }

    struct Run {
        /// The positions at the frame before the note, then at each of `frames`.
        var positions: [[SIMD3<Float>]]
        /// The uniforms of the note's first frame.
        var step: FlockUniforms
    }

    /// The director over `frames.max()` frames on `formation`, `kind` pinned for every note
    /// (nil for Piano Answers at 0, the glint) unless not `pinned`, as the director draws them,
    /// with the piano leading by `lead` (`NoteLead`) where one is given,
    /// and Piano Notes at 0 from the note on when not `answered`.
    static func run(
        _ kind: PianoForm.Kind?, on formation: Formation, frames: [Int], answered: Bool,
        slow: Double = TuningValues()[.slowBody], seed: UInt32 = 1, pinned: Bool = true,
        lead: Float? = nil
    ) throws -> Run {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: particles)
        made.tuning.silenceSwarm()
        made.tuning.holdNewLevers()
        // The note's move is read against a run of the same body: Swimmer Showings, Escape
        // Strands and Edge Patches (ADRs 0488, 0490, 0491) move the body's own particles, and
        // together they carry the two runs apart as far as the note's move.
        made.tuning[.swimmerShowings] = 0
        made.tuning[.escapeStrands] = 0
        made.tuning[.edgePatches] = 0
        // What drifts out to an empty view goes by a count that comes late (ADR 0578).
        made.tuning[.largerWorld] = 0
        made.tuning[.slowBody] = slow
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        made.tuning[.pianoAnswers] = kind == nil ? 0 : 1
        if let lead { made.directing = { $0.pianoLanes.lead = lead } }
        made.follow(track: VisualizedTrack(title: "piano", artist: nil, genre: nil), seed: seed)
        var positions: [[SIMD3<Float>]] = []
        var step: FlockUniforms?
        let wanted = Set([strike - 1] + frames.map { strike + $0 })
        var commands = try #require(made.makeCommandBuffer())
        for frame in 0...(wanted.max()!) {
            if frame == 1, pinned, let kind {
                made.director.piano.form.pinned = PianoForm.Draw(
                    first: kind, second: kind, every: 0)
            }
            if frame == strike, !answered { made.tuning[.pianoNotes] = 0 }
            made.encodeStep(features: features(frame), dt: dt, on: commands)
            if frame == strike { step = made.lastStep }
            if wanted.contains(frame) {
                commands.commit()
                commands.waitUntilCompleted()
                positions.append(try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) })
                commands = try #require(made.makeCommandBuffer())
            }
        }
        commands.commit()
        commands.waitUntilCompleted()
        return Run(positions: positions, step: try #require(step))
    }

    /// The note's place, the way the camera looks, and each particle's way across the line of
    /// sight through the place, before the note.
    struct Place {
        var note: SIMD3<Float>
        var look: SIMD3<Float>
        var asides: [SIMD3<Float>]

        init(_ step: FlockUniforms, before: [SIMD3<Float>]) {
            note = SIMD3(step.notes.0.x, step.notes.0.y, step.notes.0.z)
            look = SIMD3(step.noteShape.x, step.noteShape.y, step.noteShape.z)
            asides = before.map { [note, look] p in
                let offset = p - note
                return offset - simd_dot(offset, look) * look
            }
        }
    }

    static func mean(_ values: [Float]) -> Float {
        values.isEmpty ? 0 : values.reduce(0, +) / Float(values.count)
    }

    /// The middle of `values`, for a move 2.5 s on: by then the flock's own flow has carried a
    /// third of the particles near the place 0.05 to 0.6 apart between the two runs, either
    /// way, as far after a swell a hundredth the size (a mean of -0.008 then, against the
    /// swell's 0.0008 on this Mac and 0.019 on mbp2021), and which way each goes the GPU's
    /// rounding decides. The middle is the surface's own move, which that tail leaves alone.
    static func median(_ values: [Float]) -> Float {
        values.isEmpty ? 0 : values.sorted()[values.count / 2]
    }

    static func report(_ line: String) {
        let url = URL(fileURLWithPath: ".build/piano-form-wiring.txt")
        let kept = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (kept + line + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    /// The affine share and size of the moves over the whole flock at frame `index`.
    static func rigidity(_ on: Run, _ off: Run, at index: Int) -> (rms: Double, affine: Double) {
        let moves = zip(on.positions[index], off.positions[index]).map { $0 - $1 }
        let figure = HitStills.rigidity(moves, at: on.positions[0])
        return (figure.rms, figure.affine)
    }

    /// A swell and a punch on the sphere move the particles on its near side around the
    /// note's place out along the sphere's normal, the punch narrower and each particle more
    /// its own way, and later (the swell 2.5 s after the note, the punch half a second) most of
    /// the move is gone (`median`). The far
    /// particles barely move. Mutations: the swell pushing across the line of sight
    /// (`aside`) in place of the normal (the move out is under a third); `outAndBack` held at
    /// 1 (the move does not come back). Not at a Slow Body of 1, whose form has come in too
    /// little by the note to hold its surface.
    @Test(arguments: [PianoForm.Kind.swell, .punch], slowBodies.dropLast())
    func aSwellOrAPunchMovesTheSurfaceOutAndBack(_ kind: PianoForm.Kind, slow: Double) throws {
        let started = Date()
        let peak = 1 + Self.sphereFrames.firstIndex(of: kind == .swell ? 18 : 11)!
        // The punch's move is gone within half a second, and its late reading scatters faster
        // than the swell's: 2.5 s on, the particles near its place are 0.1 apart between the
        // two runs, a quarter of them past 0.08 either way, and the middle of 69 of them
        // lay at -0.033 on mbp2021 against a move of 0.041. At 0.5 s the move has gone and
        // the scatter has not yet grown.
        let late =
            kind == .punch ? 1 + Self.sphereFrames.firstIndex(of: 30)! : Self.sphereFrames.count
        let reach = kind == .swell ? PianoFormShaders.swellReach : PianoFormShaders.punchReach
        var (out, back, across, far): ([Float], [Float], [Float], [Float]) = ([], [], [], [])
        var figure = (rms: 0.0, affine: 0.0)
        let pairs = try Self.spherePairs(kind, slow: slow)
        for (on, off) in pairs {
            let place = Place(on.step, before: on.positions[0])
            let center = SIMD3(on.step.thrown.x, on.step.thrown.y, on.step.thrown.z)
            for (index, p) in on.positions[0].enumerated() {
                let normal = simd_normalize(p - center)
                let peakMove = on.positions[peak][index] - off.positions[peak][index]
                let aside = simd_length(place.asides[index])
                if aside < 0.6 * reach, simd_dot(normal, place.look) < -0.3 {
                    out.append(simd_dot(peakMove, normal))
                    across.append(simd_length(peakMove - simd_dot(peakMove, normal) * normal))
                    back.append(
                        simd_dot(on.positions[late][index] - off.positions[late][index], normal))
                } else if aside > 4 * reach {
                    far.append(simd_length(peakMove))
                }
            }
            let (own, share) = (Self.rigidity(on, off, at: peak), 1 / Double(pairs.count))
            figure = (figure.rms + share * own.rms, figure.affine + share * own.affine)
        }
        let (moved, left) = (Self.mean(out), Self.median(back))
        Self.report(
            String(
                format: "%@ at Slow Body \(slow) on the sphere: %d near, out %.4f, across %.4f,"
                    + " back %.4f, far %.4f; affine %.3f of an rms %.4f",
                "\(kind)", out.count, moved, Self.mean(across), left, Self.mean(far),
                figure.affine, figure.rms))
        try #require(out.count > 20, "\(out.count) particles near the note")
        #expect(moved > 0.01, "moved out \(moved)")
        #expect(moved > 5 * Self.mean(far), "out \(moved), far \(Self.mean(far))")
        // A slow body's particles settle slower too: 0.44 of a swell is left at 0.75. A punch at 0
        // is read off 38 particles, whose middle lay at 0.55 of the move.
        let most: Float = slow > 0 ? 0.5 : kind == .punch ? 0.65 : 0.4
        #expect(abs(left) < most * moved, "\(left) of \(moved) left")
        if kind == .punch {
            #expect(Self.mean(across) > 0.3 * moved, "across \(Self.mean(across))")
        }
        #expect(figure.affine < 0.2, "affine \(figure.affine)")
        #expect(Date().timeIntervalSince(started) < 120)
    }

    /// Under Slow Body at the owner's candidate (plan item 29) a note moves the particles around
    /// its place about as far as at 0 (over eight seeds 0.98 of it for a swell, 0.93 for a
    /// press), and the body with no note to move it is still
    /// slow.
    @Test(arguments: [PianoForm.Kind.swell, .press])
    func aNoteKeepsItsPaceOnASlowBody(_ kind: PianoForm.Kind) throws {
        let peak = 1 + Self.sphereFrames.firstIndex(of: kind == .swell ? 18 : 15)!
        let reach = kind == .swell ? PianoFormShaders.swellReach : PianoFormShaders.pressReach
        let read = try [0, 0.75].map { slow in
            var (moves, body): ([Float], [Float]) = ([], [])
            for seed in Self.seeds(0.75) {
                func run(_ answered: Bool) throws -> Run {
                    try Self.run(
                        kind, on: .sphere, frames: Self.sphereFrames, answered: answered,
                        slow: slow, seed: seed)
                }
                let (on, off) = (try run(true), try run(false))
                let place = Place(on.step, before: on.positions[0])
                for (index, aside) in place.asides.enumerated()
                where simd_length(aside) < 0.5 * reach {
                    moves.append(
                        simd_length(on.positions[peak][index] - off.positions[peak][index]))
                }
                body += zip(off.positions[2], off.positions[1]).map { simd_length($0 - $1) }
            }
            return (moved: Self.mean(moves), body: Self.mean(body))
        }
        let (moved, body) = (read[1].moved / read[0].moved, read[1].body / read[0].body)
        Self.report("\(kind) under Slow Body on the sphere: moved \(moved), the body \(body)")
        #expect(moved > (kind == .swell ? 0.6 : 0.72), "\(read)")
        #expect(body < 0.85, "\(read)")
    }

    /// A press on the sphere moves the particles around the note's place in from the side of
    /// the frame the key sits on, and 2.5 s after the note most of the move is gone (`median`).
    /// Mutation: the press's sign turned (they move out).
    @Test(arguments: slowBodies) func aPressMovesTheSideIn(slow: Double) throws {
        let started = Date()
        let (peak, late) = (1 + Self.sphereFrames.firstIndex(of: 15)!, Self.sphereFrames.count)
        var (inward, back, far): ([Float], [Float], [Float]) = ([], [], [])
        var figure = (rms: 0.0, affine: 0.0)
        let pairs = try Self.spherePairs(.press, slow: slow)
        for (on, off) in pairs {
            let place = Place(on.step, before: on.positions[0])
            let center = SIMD3(on.step.thrown.x, on.step.thrown.y, on.step.thrown.z)
            var side = place.note - center
            side = simd_normalize(side - simd_dot(side, place.look) * place.look)
            for (index, aside) in place.asides.enumerated() {
                let peakMove = on.positions[peak][index] - off.positions[peak][index]
                if simd_length(aside) < 0.5 * PianoFormShaders.pressReach {
                    inward.append(-simd_dot(peakMove, side))
                    back.append(
                        -simd_dot(on.positions[late][index] - off.positions[late][index], side))
                } else if simd_length(aside) > 3 * PianoFormShaders.pressReach {
                    far.append(simd_length(peakMove))
                }
            }
            let (own, share) = (Self.rigidity(on, off, at: peak), 1 / Double(pairs.count))
            figure = (figure.rms + share * own.rms, figure.affine + share * own.affine)
        }
        let (moved, left) = (Self.mean(inward), Self.median(back))
        Self.report(
            String(
                format: "press at Slow Body \(slow) on the sphere: %d near, in %.4f, back %.4f,"
                    + " far %.4f; affine %.3f of an rms %.4f",
                inward.count, moved, left, Self.mean(far), figure.affine, figure.rms))
        try #require(inward.count > 20, "\(inward.count) particles near the note")
        #expect(moved > 0.01, "moved in \(moved)")
        #expect(moved > 5 * Self.mean(far), "in \(moved), far \(Self.mean(far))")
        #expect(abs(left) < 0.4 * moved, "\(left) of \(moved) left")
        #expect(figure.affine < 0.25, "affine \(figure.affine)")
        #expect(Date().timeIntervalSince(started) < 120)
    }

    /// A run on the field's filaments: its front moves out from the note's place, so a ring
    /// near the place moves most early and a ring further out later, each away from the place
    /// along the form, and the far flock barely moves. The field stands in for the helix, the
    /// one formation drawn a run, whose strands a fixed place may miss. Mutation: the front
    /// held at the place (`runSpeed` out of the band: the outer ring moves 0.005 late, under
    /// the floor of 0.009; 0.017 with the front running).
    @Test func aRunMovesOutAlongTheForm() throws {
        let started = Date()
        let (early, late) = (12, 33)
        let frames = [early, late]
        let on = try Self.run(.run, on: .field, frames: frames, answered: true)
        let off = try Self.run(.run, on: .field, frames: frames, answered: false)
        let place = Place(on.step, before: on.positions[0])
        func ring(_ index: Int, _ range: ClosedRange<Float>) -> (size: Float, away: Float) {
            var (sizes, aways): ([Float], [Float]) = ([], [])
            for (particle, aside) in place.asides.enumerated()
            where range.contains(simd_length(aside)) {
                let move = on.positions[index][particle] - off.positions[index][particle]
                sizes.append(simd_length(move))
                aways.append(simd_dot(move, simd_normalize(aside)))
            }
            return (Self.mean(sizes), Self.mean(aways))
        }
        let (inner, outer) = (Float(0.04)...0.1, Float(0.17)...0.24)
        let farAway = ring(1, 0.6...2)
        let (innerEarly, outerEarly) = (ring(1, inner), ring(1, outer))
        let outerLate = ring(2, outer)
        let figure = Self.rigidity(on, off, at: 2)
        Self.report(
            String(
                format: "run on the field: inner early %.4f (away %.4f), outer early %.4f,"
                    + " outer late %.4f (away %.4f), far %.4f; affine %.3f of an rms %.4f",
                innerEarly.size, innerEarly.away, outerEarly.size, outerLate.size,
                outerLate.away, farAway.size, figure.affine, figure.rms))
        #expect(innerEarly.size > 3 * farAway.size, "inner \(innerEarly), far \(farAway)")
        #expect(innerEarly.away > 0, "inner away \(innerEarly.away)")
        #expect(outerLate.size > 1.5 * outerEarly.size, "outer \(outerEarly) then \(outerLate)")
        #expect(outerLate.size > 3 * farAway.size + 0.009, "outer late \(outerLate)")
        #expect(figure.affine < 0.2, "affine \(figure.affine)")
        #expect(Date().timeIntervalSince(started) < 120)
    }

    /// A pulse on the cells: the lane holds it (5 × 4 plus its age), its ring moves the
    /// branches near the place more than the far flock, an inner ring before an outer one, and
    /// not as one sheet.
    @Test func aPulseRunsOutOverTheCellsBranches() throws {
        let started = Date()
        let frames = [6, 24]
        let on = try Self.run(.pulse, on: .cells, frames: frames, answered: true)
        let off = try Self.run(.pulse, on: .cells, frames: frames, answered: false)
        #expect(on.step.noteAnswers.x >= 20 && on.step.noteAnswers.x < 24, "\(on.step.noteAnswers)")
        let place = Place(on.step, before: on.positions[0])
        func ring(_ index: Int, _ range: ClosedRange<Float>) -> Float {
            Self.mean(
                place.asides.indices.filter { range.contains(simd_length(place.asides[$0])) }
                    .map { simd_length(on.positions[index][$0] - off.positions[index][$0]) })
        }
        let (inner, outer, far) = (Float(0)...0.08, Float(0.22)...0.32, Float(0.5)...2)
        let figure = Self.rigidity(on, off, at: 2)
        Self.report(
            String(
                format: "pulse on the cells: inner early %.4f, outer early %.4f, outer late"
                    + " %.4f, far %.4f; affine %.3f of an rms %.4f",
                ring(1, inner), ring(1, outer), ring(2, outer), ring(2, far), figure.affine,
                figure.rms))
        #expect(ring(1, inner) > 3 * ring(1, far), "inner \(ring(1, inner))")
        #expect(ring(2, outer) > 3 * ring(2, far), "outer \(ring(2, outer))")
        #expect(ring(1, inner) > ring(1, outer), "inner \(ring(1, inner)), outer \(ring(1, outer))")
        #expect(figure.affine < 0.2, "affine \(figure.affine)")
        #expect(Date().timeIntervalSince(started) < 120)
    }

    /// A phrase at the default, a note every quarter second with a chord among them (ADR 0450),
    /// 32k particles for 360 frames on the sphere, against the same run with Piano Notes at 0:
    /// nothing is NaN, the answers move the flock, and the notes' places spread in two
    /// dimensions, not along `PitchMap`'s diagonal, with more than one kind and size. At Piano
    /// Answers 0 the lanes are the glints' and leave the places and lights as they were.
    @Test func aPhraseAtTheDefaultSpreadsOverTheForm() throws {
        let started = Date()
        func features(_ frame: Int) -> LiveFeatures {
            var made = LiveFeatures(
                bands: SIMD16(repeating: 0.2), level: 0.4, onsets: .zero, isTapped: true,
                notes: .zero, piano: 0.9)
            guard frame >= Self.strike else { return made }
            let note = (frame - Self.strike) / 15
            let age = Float((frame - Self.strike) % 15) * Self.dt
            let key = Float(LiveFeatures.noteKeys.lowerBound + 8 + 3 * (note % 9))
            let strength: Float = [0.9, 0.2, 0.6, 0.5][note % 4] * exp(-age)
            made.notes = SIMD8(key, strength, key - 7, note % 5 == 3 ? strength : 0, 0, 0, 0, 0)
            return made
        }
        func run(notes: Double, answers: Double = 1) throws -> (
            positions: [SIMD3<Float>], lanes: [(PianoForm.Lanes, SIMD16<Float>)]
        ) {
            let made = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: Self.particles)
            made.tuning.silenceSwarm()
            made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .sphere)!)
            made.tuning[.pianoAnswers] = answers
            made.follow(track: VisualizedTrack(title: "piano", artist: nil, genre: nil), seed: 1)
            var lanes: [(PianoForm.Lanes, SIMD16<Float>)] = []
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<(Self.strike + 120) {
                if frame == Self.strike { made.tuning[.pianoNotes] *= notes }
                made.encodeStep(features: features(frame), dt: Self.dt, on: commands)
                if let direction = made.direction, frame >= Self.strike {
                    lanes.append((direction.pianoLanes, direction.glints))
                }
            }
            commands.commit()
            commands.waitUntilCompleted()
            return (try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) }, lanes)
        }
        let on = try run(notes: 1)
        let off = try run(notes: 0)
        #expect(on.positions.allSatisfy { !$0.x.isNaN && !$0.y.isNaN && !$0.z.isNaN })
        let moved = zip(on.positions, off.positions).filter { simd_length($0 - $1) > 1e-3 }
        #expect(moved.count > Self.particles / 100, "\(moved.count) moved")
        let places = on.lanes.map { lanes, glints in
            let placed = lanes.placed(glints)
            return SIMD2(placed[0], placed[1])
        }.filter { $0 != .zero }
        let offDiagonal = places.map { abs($0.y - $0.x * PitchMap.height / PitchMap.across) }
        #expect(offDiagonal.max() ?? 0 > 0.1, "places \(Set(places.map { "\($0)" }).count)")
        let kinds = Set(on.lanes.map(\.0.kinds.x))
        #expect(kinds.count >= 2, "kinds \(kinds)")
        let scales = on.lanes.map(\.0.scales.x)
        #expect((scales.max() ?? 0) > 1.3 * (scales.min() ?? 0), "scales \(scales)")
        let glinted = try run(notes: 1, answers: 0)
        for (lanes, glints) in glinted.lanes {
            #expect(lanes == .glints && lanes.placed(glints) == glints)
        }
        #expect(Date().timeIntervalSince(started) < 90)
    }
}
