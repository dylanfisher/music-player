import Testing

@testable import Analysis
@testable import Choreography

/// The camera's rows locked to a lead besides the kick (99v2c, ADR 0365): the backbeat on the
/// sure bar, the riff's changes, and the build counted back from the planned drop.
@Suite struct CameraLeadTests {
    static let dt: Float = 1 / 60

    /// What a run did: the beats it cut on, the beats an eased move started on, the patterns
    /// its sequences started with, the beats a tween ran on, and each cut's frame and the
    /// distance it cut to.
    struct Run {
        var cuts: [Float] = []
        var cutFrames: [(frame: CameraCuts.Frame, distance: Float)] = []
        var eases: [Float] = []
        var started: [(beat: Float, pattern: CameraCuts.Pattern)] = []
        var tweening: [Float] = []
    }

    /// Steps `CameraCuts` at 60 frames a second for `beats` clock beats of `beatSeconds`,
    /// heard on the beat, phrases of 16 with a section every 64, the leads and the
    /// preparation `moment` gives at each beat and frame into it, a burst on `burst`, and the
    /// seconds left of an opening, `opening` (ADR 0428).
    static func run(
        beats: Int, beatSeconds: Float = 0.5, hardness: Float = 0.9, burst: Int? = nil,
        formation: Formation = .director, planned: CameraPlan.Pick? = nil, seed: UInt32 = 5,
        opening: Float? = nil,
        moment: (Int, Int) -> (leads: CameraCuts.Leads, preparation: Float)
    ) -> Run {
        let perBeat = Int((beatSeconds / dt).rounded())
        var cuts = CameraCuts(seed: seed)
        var run = Run()
        for index in 0..<(beats * perBeat) {
            let (beat, into) = index.quotientAndRemainder(dividingBy: perBeat)
            let heard = into == 0
            let (leads, preparation) = moment(beat, into)
            let sinceBurst = burst.map {
                beat >= $0 ? Float(index - $0 * perBeat) / Float(perBeat) : .infinity
            }
            let frame = cuts.step(
                dt: dt,
                moment: CameraCuts.Moment(
                    beatBegan: heard, barLine: heard && beat % 4 == 0,
                    downbeat: heard && beat % 16 == 0, sectionStart: heard && beat % 64 == 0,
                    burst: heard && beat == burst, beatsSinceBurst: sinceBurst ?? .infinity,
                    preparation: preparation, hardness: hardness, calm: 0.1,
                    formation: formation, beatSeconds: beatSeconds, turnCeiling: 2.5,
                    beats: beat, phraseBeats: 16, planned: planned, leads: leads,
                    opening: opening),
                rate: 1)
            let at = Float(index) / Float(perBeat)
            if frame.cut {
                run.cuts.append(at)
                run.cutFrames.append((frame, cuts.cutDistance))
            }
            if let tween = cuts.tween {
                if tween.elapsed <= dt * 1.01 { run.eases.append(at) }
                run.tweening.append(at)
            }
            if let pattern = cuts.started { run.started.append((at, pattern)) }
        }
        return run
    }

    /// The build's leads: the drop on clock beat `drop`, prepared for from `from`.
    /// The music rests from beat `rest` on.
    static func build(drop: Int, from: Int, rest: Int? = nil) -> (Int, Int) -> (
        CameraCuts.Leads, Float
    ) {
        { beat, into in
            guard beat >= from, beat < drop else { return (CameraCuts.Leads(), 0) }
            var leads = CameraCuts.Leads()
            leads.toDrop = Float(drop - beat) - Float(into) / 30
            leads.resting = rest.map { beat >= $0 } ?? false
            return (leads, Float(beat - from + 1) / Float(drop - from))
        }
    }

    /// The beats a build's jumps fall on before a drop: the gaps halve, 4 beats, 2, 1 and a
    /// half, and the last beat before the drop holds.
    static let buildBeats: [Float] = [24, 20, 16, 12, 10, 8, 7, 6, 5, 4, 3.5, 3, 2.5, 2, 1.5]

    /// `cuts` within a frame of `expected`.
    static func near(_ cuts: [Float], _ expected: [Float], within: Float) -> Bool {
        cuts.count == expected.count && zip(cuts, expected).allSatisfy { abs($0 - $1) <= within }
    }

    /// Over the 24 beats a planned drop is prepared for, while the flock gathers, the build's
    /// jumps halve their gaps toward it and hold its last beat; each cuts along the line of
    /// sight, in to `buildIn` and back out by turns, the last out; it ends on the drop with no
    /// ease back, and nothing cuts in the drop's burst's 8 beats. Mutations: the form counted
    /// forward from its first bar fails the gaps; no exception to rule 8 fails the jumps;
    /// the build ending with the ease back fails the drop; its jumps landing on shots fails
    /// the line of sight; the 8th cutting in fails the turns.
    @Test func theBuildsGapsHalveTowardTheDrop() throws {
        let run = Self.run(beats: 76, burst: 64, moment: Self.build(drop: 64, from: 40))
        let cuts = run.cuts.filter { $0 >= 40 }
        #expect(
            Self.near(cuts, Self.buildBeats.map { 64 - $0 }, within: 1.5 / 30), "cuts at \(cuts)")
        #expect(run.started.contains { $0.beat == 40 && $0.pattern == .build })
        let built = run.cutFrames.suffix(cuts.count)
        let first = try #require(built.first)
        #expect(
            built.allSatisfy {
                $0.frame.angle == first.frame.angle && $0.frame.elevation == first.frame.elevation
            }, "the build's cuts turned")
        let out = try #require(built.last).distance
        for (index, cut) in built.reversed().enumerated() {
            let wanted = index % 2 == 0 ? out : CameraCuts.buildIn * out
            #expect(
                abs(cut.distance - wanted) < 1e-5, "cut \(index) from the last: \(cut.distance)")
        }
        #expect(!run.tweening.contains { $0 >= 63 && $0 < 66 }, "an ease at the drop")
    }

    /// A clock that counts 200 a minute is folded by two: the build's beats are twice as many
    /// of the clock's. Mutation: the build not folded fails.
    @Test func theBuildIsFoldedOnAFastClock() {
        let run = Self.run(
            beats: 136, beatSeconds: 0.3, burst: 128,
            moment: { beat, into in
                guard beat >= 80, beat < 128 else { return (CameraCuts.Leads(), 0) }
                var leads = CameraCuts.Leads()
                leads.toDrop = Float(128 - beat) - Float(into) / 18
                return (leads, Float(beat - 79) / 48)
            })
        let cuts = run.cuts.filter { $0 >= 80 }
        #expect(
            Self.near(cuts, Self.buildBeats.map { 128 - 2 * $0 }, within: 1.5 / 18),
            "cuts at \(cuts)")
    }

    /// The build gives way as the other rows do: a burst in it holds the cuts for 8 beats,
    /// and music that isn't hard gets none; and it holds on the rest, the silence before the
    /// drop. Mutations: the build exempt from the burst's hold fails; the rest not held fails.
    @Test func theBuildGivesWayToABurstAndTheTier() {
        let burst = Self.run(beats: 64, burst: 50, moment: Self.build(drop: 64, from: 40))
        let cuts = burst.cuts.filter { $0 >= 40 }
        let expected = [Float(40), 44, 48] + Self.buildBeats.map { 64 - $0 }.filter { $0 >= 58 }
        #expect(Self.near(cuts, expected, within: 1.5 / 30), "cuts at \(cuts)")
        let medium = Self.run(
            beats: 64, hardness: 0.3, moment: Self.build(drop: 64, from: 40))
        #expect(medium.cuts.filter { $0 >= 40 }.isEmpty, "cuts at \(medium.cuts)")
        let rested = Self.run(beats: 64, moment: Self.build(drop: 64, from: 40, rest: 60))
        let held = rested.cuts.filter { $0 >= 40 }
        let before = Self.buildBeats.map { 64 - $0 }.filter { $0 < 60 }
        #expect(Self.near(held, before, within: 1.5 / 30), "cuts at \(held)")
    }

    /// Where the deep map's bar is sure and the kick isn't four on the floor, a sequence takes
    /// the backbeat and jumps on the bar's second and fourth beats, counted from the sure bar
    /// whose downbeat falls a beat before the clock's bar line; on four on the floor the kick
    /// keeps its rows, and the plan's hold still holds. Mutation: the sure bar's beat left out
    /// of the count (`barStart` 0) fails the beats.
    @Test func theBackbeatJumpsOnTheSureBarsTwoAndFour() throws {
        func leads(kick: Float) -> (Int, Int) -> (CameraCuts.Leads, Float) {
            { beat, into in
                var leads = CameraCuts.Leads(kick: kick, downbeat: 0.7)
                leads.barBeat = (beat + (into >= 15 ? 1 : 0) + 1) % 4
                return (leads, 0)
            }
        }
        let run = Self.run(beats: 96, moment: leads(kick: 0))
        let first = try #require(run.started.first)
        #expect(first.pattern == .backbeat)
        let cuts = run.cuts.filter { $0 >= first.beat && $0 < first.beat + 16 }
        #expect(cuts == (0..<8).map { first.beat + 2 * Float($0) }, "cuts at \(cuts)")
        let kicked = Self.run(beats: 96, moment: leads(kick: 1))
        #expect(!kicked.started.isEmpty && !kicked.started.contains { $0.pattern == .backbeat })
        let held = Self.run(
            beats: 96, planned: CameraPlan.Pick(pattern: nil, sizes: [.full], fills: false),
            moment: leads(kick: 0))
        #expect(held.started.isEmpty && held.cuts.isEmpty)
    }

    /// The lead a sequence locks to: the most confident, over the kick's, never two summed.
    /// Mutations: the kick left out of the comparison fails; the riff taken from any
    /// confidence fails.
    @Test func aSequenceLocksToTheMostConfidentLead() {
        let cuts = CameraCuts(seed: 1)
        func lock(_ leads: CameraCuts.Leads) -> CameraPattern.Lock {
            cuts.lock(CameraCuts.Moment(leads: leads))
        }
        #expect(lock(CameraCuts.Leads()) == .kick)
        #expect(lock(CameraCuts.Leads(downbeat: 0.7)) == .kick, "no sure bar")
        #expect(lock(CameraCuts.Leads(barBeat: 0, downbeat: 0.2)) == .kick, "unsure")
        #expect(lock(CameraCuts.Leads(barBeat: 0, downbeat: 0.7)) == .backbeat)
        #expect(lock(CameraCuts.Leads(kick: 0.9, barBeat: 0, downbeat: 0.7)) == .kick)
        #expect(lock(CameraCuts.Leads(riff: 0.4)) == .kick, "a riff that doesn't lead")
        #expect(lock(CameraCuts.Leads(barBeat: 0, downbeat: 0.7, riff: 0.8)) == .riff)
        #expect(lock(CameraCuts.Leads(barBeat: 0, downbeat: 0.9, riff: 0.8)) == .backbeat)
        var off = cuts
        off.offRows = [.backbeat]
        #expect(
            off.lock(CameraCuts.Moment(leads: CameraCuts.Leads(barBeat: 0, downbeat: 0.7))) == .kick
        )
    }

    /// The riff's changes every 4 beats, each heard a few frames after its beat.
    static func riff(beat: Int, into: Int) -> (CameraCuts.Leads, Float) {
        (CameraCuts.Leads(riff: 0.8, riffBeats: 4, riffChanged: beat % 4 == 0 && into == 3), 0)
    }

    /// Where the riff leads, a hard sequence takes its row: an arrival on the beat after each
    /// change, over the three beats to the next, and no cut. Mutation: the row turning on
    /// every beat, not after a change, fails.
    @Test func aHardSequenceTurnsWithTheRiff() throws {
        let run = Self.run(beats: 64, formation: .torus, moment: Self.riff)
        let first = try #require(run.started.first)
        #expect(first.pattern == .riff)
        let eases = run.eases.filter { $0 >= first.beat && $0 < first.beat + 16 }
        #expect(eases == [1, 5, 9, 13].map { first.beat + $0 }, "eases at \(eases)")
        #expect(run.cuts.filter { $0 > first.beat && $0 < first.beat + 16 }.isEmpty)
    }

    /// Medium music where the riff leads turns on the beat after each change in place of the
    /// phrase's downbeats. Mutation: the medium tier never led by the riff fails.
    @Test func mediumMusicTurnsWithTheRiff() {
        let run = Self.run(beats: 64, hardness: 0.3, formation: .torus, moment: Self.riff)
        let eases = run.eases.filter { $0 >= 20 && $0 < 60 }
        #expect(eases.count >= 8, "eases at \(eases)")
        #expect(eases.allSatisfy { Int($0) % 4 == 1 }, "eases at \(eases)")
    }

    /// The sure bar's beat nearest a time, in the pattern's beats, folded; a bar of two
    /// (drum and bass's on its tempo grid against the felt one); none for another length, a
    /// beat off the fold or before the first phrase; the backbeat's confidence falls with
    /// half time on a bar of four and not on one of two. Mutations: the bar's length left
    /// unchecked fails the bar of 5.3 beats; the fold left out fails the folded beats.
    @Test func theSureBarsBeatIsCountedInThePatternsBeats() throws {
        func bars(halfTime: Float) -> DeepMap.Bars {
            DeepMap.Bars(
                grid: BeatGrid(firstSeconds: 0, beatSeconds: 0.5, count: 120, confidence: 0.9),
                beatsPerBar: 4, firstDownbeat: 0, meterConfidence: 0.9, downbeatConfidence: 0.7,
                phraseBars: 8, phraseFirstBar: 2, phraseConfidence: 0.6, doubledByMids: 0,
                halfTimeFeel: halfTime)
        }
        let phrases = try #require(SongPlan.Phrases(bars(halfTime: 0)))
        func beat(_ seconds: Double, _ beatSeconds: Float, _ stride: Int = 1) -> Int? {
            phrases.backbeat(at: seconds, beatSeconds: beatSeconds, stride: stride)?.beat
        }
        #expect(beat(4, 0.5) == 0)
        #expect(beat(4.49, 0.5) == 1)
        #expect(beat(5, 0.5) == 2)
        #expect(beat(7.5, 0.5) == 3)
        #expect(beat(2, 0.5) == nil, "before the first phrase")
        #expect(beat(4.5, 0.25, 2) == 1)
        #expect(beat(4.25, 0.25, 2) == nil, "off the fold")
        #expect(beat(4.5, 0.375) == nil, "a bar of 5.3 beats")
        #expect(beat(5, 1) == 1, "a bar of two")
        #expect(phrases.backbeat(at: 4, beatSeconds: 0.5, stride: 1)?.confidence == 0.7)
        let halfTime = try #require(SongPlan.Phrases(bars(halfTime: 1)))
        #expect(halfTime.backbeat(at: 4, beatSeconds: 0.5, stride: 1)?.confidence == 0)
        #expect(halfTime.backbeat(at: 4, beatSeconds: 1, stride: 1)?.confidence == 0.7)
    }
}
