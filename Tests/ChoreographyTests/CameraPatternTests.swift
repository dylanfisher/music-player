import Testing

@testable import Choreography

/// The camera's patterns as data (99v2c, ADR 0319).
@Suite struct CameraPatternTests {
    /// The table draws each row by its odds, and the two old patterns keep their old split of
    /// the draws below 0.85. Mutation: the jump-and-ease row left out of the table fails.
    @Test func theTableDrawsEachRowByItsOdds() {
        var counts: [CameraCuts.Pattern: Int] = [:]
        for index in 0..<1000 { counts[CameraPattern.drawn(Float(index) / 1000), default: 0] += 1 }
        for row in CameraPattern.table {
            #expect(abs(Float(counts[row.pattern] ?? 0) / 1000 - row.odds) < 0.002, "\(row)")
        }
        #expect(CameraPattern.drawn(0.549) == .nudgeAndFlip)
        #expect(CameraPattern.drawn(0.551) == .everyFourBeats)
    }

    /// Jump and ease, with a shape's views and without: over a sequence's first four bars the
    /// camera jumps on each bar's first beat and nowhere else, and from each bar's third beat
    /// an eased move lasts the two beats to the next bar's first. Mutations: the row's ease made a
    /// rest fails the eases; the ease's length a beat fails the arrival.
    @Test func aJumpAndEaseJumpsOnTheBarAndArrivesOnTheNext() throws {
        let perBeat = CameraTierTests.framesPerBeat
        for formation in [Formation.torus, .director] {
            var found = false
            for seed in UInt32(1)..<200 where !found {
                var cuts = CameraCuts(seed: seed)
                var start: Int?
                var (jumps, eases, lengths) = ([Int](), [Int](), [Float]())
                for index in 0..<(48 * perBeat) {
                    let moment = CameraTierTests.moment(
                        index, hardness: 0.9, calm: 0.1, sectionBeats: 16, formation: formation)
                    let tweening = cuts.isTweening
                    let frame = cuts.step(dt: CameraTierTests.dt, moment: moment, rate: 1)
                    if start == nil, let sequence = cuts.activeSequence {
                        guard sequence.pattern == .jumpEase else { break }
                        start = index
                    }
                    guard let first = start, index < first + 16 * perBeat else { continue }
                    let at = index - first
                    if frame.cut { jumps.append(at) }
                    if !tweening, cuts.isTweening {
                        eases.append(at)
                        lengths.append(try #require(cuts.tween).duration)
                    }
                }
                guard start != nil else { continue }
                found = true
                let bars = (0..<4).map { $0 * 4 * perBeat }
                #expect(jumps == bars, "\(formation): jumps at \(jumps)")
                #expect(eases == bars.map { $0 + 2 * perBeat }, "\(formation): eases at \(eases)")
                // Each ease, started on its beat, lasts the two beats to the next bar's jump.
                let bar = 2 * Float(perBeat) * CameraTierTests.dt
                #expect(
                    lengths.allSatisfy { abs($0 - bar) < 1e-3 }, "\(formation): \(lengths) s")
            }
            #expect(found, "no seed drew the row for \(formation)")
        }
    }

    /// What a run of the first sequence drawing `pattern` did, in the clock's beats from its
    /// start: where it cut, where an eased move started, and each frame's distance.
    struct Run {
        var cuts: [Float] = []
        var eases: [Float] = []
        var distances: [(beat: Float, distance: Float, cut: Bool)] = []
    }

    /// Steps `CameraCuts` over hard music with a beat of `beatSeconds` at 60 frames a second,
    /// phrases of `phraseBeats` with a downbeat on each, until a seed's first sequence draws
    /// `pattern`, and returns what it did over its first `beats` clock beats.
    static func run(
        _ pattern: CameraCuts.Pattern, formation: Formation = .director, phraseBeats: Int = 16,
        beatSeconds: Float = 0.5, beats: Int = 16
    ) -> Run? {
        let dt: Float = 1 / 60
        let perBeat = Int((beatSeconds / dt).rounded())
        for seed in UInt32(1)..<400 {
            var cuts = CameraCuts(seed: seed)
            var start: Int?
            var run = Run()
            for index in 0..<((3 * phraseBeats + beats) * perBeat) {
                let (beat, into) = index.quotientAndRemainder(dividingBy: perBeat)
                let heard = into == 0
                let moment = CameraCuts.Moment(
                    beatBegan: heard, barLine: heard && beat % 4 == 0,
                    downbeat: heard && beat % phraseBeats == 0,
                    sectionStart: heard && beat % (2 * phraseBeats) == 0, hardness: 0.9,
                    calm: 0.1, formation: formation, beatSeconds: beatSeconds, turnCeiling: 2.5,
                    beats: beat, phraseBeats: phraseBeats)
                let frame = cuts.step(dt: dt, moment: moment, rate: 1)
                if start == nil, let sequence = cuts.activeSequence {
                    guard sequence.pattern == pattern else { break }
                    start = index
                }
                guard let first = start else { continue }
                guard index < first + beats * perBeat else { return run }
                let at = Float(index - first) / Float(perBeat)
                if frame.cut { run.cuts.append(at) }
                // An eased move started this frame, cut in on another or not.
                if let tween = cuts.tween, tween.elapsed <= dt * 1.01 { run.eases.append(at) }
                run.distances.append((at, cuts.cutDistance, frame.cut))
            }
        }
        return nil
    }

    /// A creep, with a shape's views and without: over a phrase its jumps on the bar give way
    /// to rotations, a jump on the first two bars, a rotation from the second bar's third beat
    /// and on each half of the third bar, one over the whole fourth. Mutation: the creep's
    /// form cut to its first bar fails the rotations.
    @Test func aCreepsRotationsReplaceItsJumps() throws {
        for formation in [Formation.torus, .director] {
            let run = try #require(Self.run(.creep, formation: formation), "\(formation)")
            #expect(run.cuts == [0, 4], "\(formation): cuts at \(run.cuts)")
            #expect(run.eases == [6, 8, 10, 12], "\(formation): eases at \(run.eases)")
        }
    }

    /// A fill jumps on the bar and on each beat of the phrase's last bar; laid over a phrase
    /// of eight bars, its last part is the last two bars, eight jumps. Mutation: the form
    /// counted by the sequence's bars, not laid over the phrase, fails the long phrase.
    @Test func aFillJumpsOnEachBeatOfThePhrasesLastBar() throws {
        let short = try #require(Self.run(.fill))
        #expect(short.cuts == [0, 4, 8, 12, 13, 14, 15], "cuts at \(short.cuts)")
        let long = try #require(Self.run(.fill, phraseBeats: 32, beats: 32))
        #expect(
            long.cuts == [0, 4, 8, 12, 16, 20] + (24..<32).map(Float.init),
            "cuts at \(long.cuts)")
    }

    /// A stutter, in the phrase's second half: it closes the distance in three steps on the
    /// 8ths after its beat, none a cut and none over a tenth of the distance, and its snap
    /// back on the bar's fourth beat cuts to the distance it started from. Mutations: the
    /// steps a beat apart fails the 8ths; the snap without a cut fails.
    @Test func aStutterStepsOnTheEighthsAndSnapsBack() throws {
        let run = try #require(Self.run(.stutterSnap, formation: .torus))
        #expect(run.cuts == [0, 4, 8, 11, 12, 15], "cuts at \(run.cuts)")
        var steps: [Float] = []
        for (before, after) in zip(run.distances, run.distances.dropFirst())
        where after.beat > 9 && after.beat < 11 && after.distance != before.distance {
            #expect(!after.cut)
            #expect(abs(after.distance / before.distance - 1) < 0.1)
            steps.append(after.beat)
        }
        let eighths: [Float] = [9.5, 10, 10.5]
        #expect(steps.count == 3, "steps at \(steps)")
        for (step, eighth) in zip(steps, eighths) {
            #expect(abs(step - eighth) <= 1.5 / 30, "a step at \(step), the 8th at \(eighth)")
        }
        let started = try #require(run.distances.first { $0.beat == 9 }).distance
        let snapped = try #require(run.distances.first { $0.beat == 11 })
        #expect(snapped.cut && abs(snapped.distance - started) < 1e-5, "\(snapped), \(started)")
    }

    /// A clock that counts 200 beats a minute is folded by two: every four beats jumps every
    /// eight of its beats, 2.4 s, as at 100; at 120 it is not folded. Mutation: no folding
    /// fails.
    @Test func aFastClockIsFoldedByTwos() throws {
        #expect(CameraPattern.Count.stride(0.5) == 1)
        #expect(CameraPattern.Count.stride(0.3) == 2)
        #expect(CameraPattern.Count.stride(0.18) == 4)
        let fast = try #require(Self.run(.everyFourBeats, beatSeconds: 0.3, beats: 32))
        #expect(fast.cuts == [0, 8, 16, 24], "cuts at \(fast.cuts)")
        let even = try #require(Self.run(.everyFourBeats, beats: 16))
        #expect(even.cuts == [0, 4, 8, 12], "cuts at \(even.cuts)")
    }
}
