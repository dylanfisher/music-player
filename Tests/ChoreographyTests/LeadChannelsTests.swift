import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The lead voice on the shape, the orbs and the place (99u2, ADR 0271): each owned value
/// follows its lead and stops wandering while owned; one channel follows events on hard
/// music; the pulls stand down for the director's own events; a handover glides.
@Suite(.largeStack) struct LeadChannelsTests {
    static let fps = LeadVoiceTests.fps
    static let dt = Float(1 / fps)
    /// The melody's keys, 6 s each: low, high, middle, upper middle.
    static let keys: [Float] = [45, 84, 60, 72]

    /// Calm music with a clear melody on each of `keys` for 6 s in turn, or on `note`, at
    /// `confidence`.
    static func sung(_ seconds: Double, confidence: Float = 0.9, note: Float? = nil)
        -> LiveFeatures
    {
        var features = DirectorTests.ambient(seconds)
        features.melody = MelodyReading(
            key: note ?? keys[Int(seconds / 6) % keys.count], confidence: confidence)
        return features
    }

    /// The panel with the helix held, a form the organic treatment leans, at `strength`.
    static func helix(strength: Double = 1) -> TuningValues {
        var base = TuningValues()
        base[.formation] = Double(Formation.allCases.firstIndex(of: .helix)!)
        base[.leadVoice] = strength
        return base
    }

    /// Pearson's correlation of `a` and `b`.
    static func correlation(_ a: [Float], _ b: [Float]) -> Float {
        let n = Float(a.count)
        let (ma, mb) = (a.reduce(0, +) / n, b.reduce(0, +) / n)
        var (ab, aa, bb): (Float, Float, Float) = (0, 0, 0)
        for (x, y) in zip(a, b) {
            ab += (x - ma) * (y - mb)
            aa += (x - ma) * (x - ma)
            bb += (y - mb) * (y - mb)
        }
        return ab / max((aa * bb).squareRoot(), 1e-9)
    }

    static func range(_ values: ArraySlice<Float>) -> Float {
        values.max()! - values.min()!
    }

    /// One run's owned values a step: the cover's lean and the form's aim across, and what
    /// the leads give for them.
    struct Run {
        var lean: [Float] = []
        var ledLean: [Float] = []
        var aim: [Float] = []
        var ledAim: [Float] = []
    }

    /// `seed` over the four notes (24 s), one note held 12 s more, then 26 s with no melody.
    static func run(seed: UInt32, strength: Double, seconds: Double = 62) -> Run {
        var director = Director(seed: seed)
        director.startTrack(nil, seed: seed)
        var run = Run()
        LeadVoiceTests.play(
            &director, to: seconds, base: helix(strength: strength),
            heard: { time in
                time < 24
                    ? sung(time) : sung(time, confidence: time < 36 ? 0.9 : 0, note: 84)
            },
            each: { _, direction, director in
                run.lean.append(direction.shapeOrganic.c.y)
                run.ledLean.append(director.leadChannels.lean)
                run.aim.append(direction.body.aim.x)
                run.ledAim.append(director.leadChannels.aim.x)
            })
        return run
    }

    /// Rule 13 on the shape and the place: while the melody leads them, the helix's cover
    /// leans to each note's end of its axis and the form's aim goes to the note's place, a
    /// higher note higher and to the right, the track's lowest and highest notes
    /// `placeReach` either side, alike for two seeds, and neither wanders while a note holds;
    /// once the melody goes they wander again. At a Lead voice of 0 the seeds part. Fails
    /// without the lean's hold (`case .lean:` in `ShapeOrganic.aim`), the aim's
    /// (`direction.body.aim = leadChannels.place.mixed(…)` in `driveShapes`) or the track's
    /// notes (`PitchMap.side(of: key)` for the side in `LeadChannels.side`).
    @Test func theShapeAndThePlaceFollowTheirLeadAlikeWithAnotherSeed() {
        let first = Self.run(seed: 3, strength: 1)
        let second = Self.run(seed: 11, strength: 1)
        let perNote = Int(6 * Self.fps)
        // The second half of each note from the second on, once the form has leaned to it.
        let led = (1...3).flatMap { (($0 * 2 + 1) * perNote / 2)..<(($0 + 1) * perNote) }
        for run in [first, second] {
            for note in 1...3 {
                let end = perNote * (note + 1) - 2
                let side = PitchMap.side(of: Self.keys[note])
                #expect(abs(run.lean[end] - side) < 0.05, "note \(note): \(run.lean[end]), \(side)")
                #expect(abs(run.aim[end] - run.ledAim[end]) < 0.03, "note \(note): \(run.aim[end])")
            }
            // Once the lowest note (45) has sounded, the highest (84) takes the aim the place's
            // reach to the right: a tenth of the frame's width from the middle.
            let highest = run.aim[2 * perNote - 2]
            #expect(abs(highest - LeadChannels.placeReach.x) < 0.03, "\(highest)")
            let lean = Self.correlation(led.map { run.lean[$0] }, led.map { run.ledLean[$0] })
            let aim = Self.correlation(led.map { run.aim[$0] }, led.map { run.ledAim[$0] })
            #expect(lean > 0.9 && aim > 0.9, "lean \(lean), aim \(aim)")
            // Held on one note from 28 to 36 s; free from 42 s on.
            let held = Int(28 * Self.fps)..<Int(36 * Self.fps)
            let free = Int(42 * Self.fps)..<Int(62 * Self.fps)
            let (heldLean, freeLean) = (Self.range(run.lean[held]), Self.range(run.lean[free]))
            let (heldAim, freeAim) = (Self.range(run.aim[held]), Self.range(run.aim[free]))
            #expect(heldLean < 0.2 * freeLean && freeLean > 0.02, "\(heldLean), \(freeLean)")
            #expect(heldAim < 0.2 * freeAim && freeAim > 0.02, "\(heldAim), \(freeAim)")
        }
        let apart = zip(first.aim, second.aim).dropFirst(2 * perNote).prefix(2 * perNote)
            .map { abs($0 - $1) }.max()!
        let leanApart = zip(first.lean, second.lean).dropFirst(2 * perNote).prefix(2 * perNote)
            .map { abs($0 - $1) }.max()!
        #expect(apart < 0.04 && leanApart < 0.06, "aim \(apart), lean \(leanApart)")
        let off = (
            Self.run(seed: 3, strength: 0, seconds: 24),
            Self.run(seed: 11, strength: 0, seconds: 24)
        )
        let offAim = zip(off.0.aim, off.1.aim).dropFirst(perNote).map { abs($0 - $1) }.max()!
        let offLean = zip(off.0.lean, off.1.lean).dropFirst(perNote).map { abs($0 - $1) }.max()!
        #expect(offAim > 0.05 && offLean > 0.05, "aim \(offAim), lean \(offLean)")
    }

    /// Rule 13 on the orbs: a hold with an aim takes the paths' radius across the character's
    /// range to the aim, alike for two seeds; a hold with none keeps the radius at rest where
    /// it is; let go, both wander again. Fails without the aim (`: min(max(baseVal +
    /// offsets[index] * span …` for both in `ParameterOrchestrator.step`) or without the hold
    /// (`moment.holds.amounts[lane] > 2`).
    @Test func theOrbsFollowTheLayersAlikeWithAnotherSeed() {
        let base = TuningValues()
        func run(seed: UInt32, held: Bool) -> (path: [Float], rest: [Float], aims: [Float]) {
            var orchestrator = ParameterOrchestrator(seed: seed)
            var out: ([Float], [Float], [Float]) = ([], [], [])
            for index in 0..<Int(330 * Self.fps) {
                let seconds = Float(index) / Float(Self.fps)
                // The layers come in and go over 120 s, held to 250 s, then let go.
                let aim = 0.5 + 0.5 * sin(2 * .pi * seconds / 120)
                var holds = ParameterOrchestrator.Holds()
                if held && seconds < 250 {
                    holds.hold(.orbRadius, by: 1)
                    holds.hold(.pathRadius, by: 1, toward: aim)
                }
                let values = orchestrator.step(
                    base: base,
                    moment: ParameterOrchestrator.Moment(
                        dt: Self.dt, driftRate: 1, fade: 1, depth: 0.6, calm: 0.5, hardness: 0,
                        drive: 0.3, isBreakdown: false, build: 0, sectionKind: nil,
                        holds: holds))
                out.0.append(values.pathRadius)
                out.1.append(values.orbRadius)
                out.2.append(aim)
            }
            return out
        }
        let (first, second) = (run(seed: 3, held: true), run(seed: 11, held: true))
        let led = Int(20 * Self.fps)..<Int(240 * Self.fps)
        for run in [first, second] {
            let r = Self.correlation(Array(run.path[led]), Array(run.aims[led]))
            #expect(r > 0.9, "\(r)")
            let held = Self.range(run.rest[Int(60 * Self.fps)..<Int(240 * Self.fps)])
            let free = Self.range(run.rest[Int(260 * Self.fps)...])
            #expect(held < 0.2 * free, "\(held) against \(free)")
        }
        let apart = zip(first.path[led], second.path[led]).map { abs($0 - $1) }.max()!
        let free = (run(seed: 3, held: false), run(seed: 11, held: false))
        let freeApart = zip(free.0.path[led], free.1.path[led]).map { abs($0 - $1) }.max()!
        #expect(apart < 0.2 * freeApart, "\(apart) against \(freeApart)")
    }

    /// The layers' lead takes the paths' radius across the character's range on calm music,
    /// and on hard music leaves it to the director's wanderers whatever the layers' share: a held
    /// form stays as tight as with no lead. Fails without the aimed hold's giving way to the
    /// hard weight (`* (1 - hardMix)` in `ParameterOrchestrator.step`).
    @Test func theOrbsLeadMovesThePathsOnCalmMusicAndNotOnHard() {
        func settled(aim: Float?, calm: Float, hardness: Float) -> Float {
            var orchestrator = ParameterOrchestrator(seed: 3)
            var holds = ParameterOrchestrator.Holds()
            if let aim { holds.hold(.pathRadius, by: 1, toward: aim) }
            var last: Float = 0
            for _ in 0..<Int(30 * Self.fps) {
                last =
                    orchestrator.step(
                        base: TuningValues(),
                        moment: ParameterOrchestrator.Moment(
                            dt: Self.dt, driftRate: 1, fade: 1, depth: 1, calm: calm,
                            hardness: hardness, drive: 0.3, isBreakdown: false, build: 0,
                            sectionKind: nil, holds: holds)
                    ).pathRadius
            }
            return last
        }
        let calm = settled(aim: 1, calm: 1, hardness: 0) - settled(aim: 0, calm: 1, hardness: 0)
        let unled = settled(aim: nil, calm: 0, hardness: 1)
        #expect(calm > 0.1, "calm \(calm)")
        for aim: Float in [0, 1] {
            let led = settled(aim: aim, calm: 0, hardness: 1)
            #expect(abs(led - unled) < 1e-4, "aim \(aim): \(led) against \(unled)")
        }
    }

    /// The director holds the orbs' values while the layers lead the orbs, by the orbs' pull.
    /// Fails without the orbs' holds (`holds.hold(.pathRadius, …)` in `LeadChannels.holds`).
    @Test func theLayersLeadingTheOrbsHoldTheirValues() throws {
        var director = Director(seed: 3)
        director.startTrack(nil, seed: 3)
        LeadVoiceTests.play(&director, to: 20, base: .trackOnly, heard: DirectorTests.hard)
        try #require(director.leadVoice.lead(of: .orbs) == .layers)
        let holds = director.leadChannels.holds
        let lane = try #require(ParameterOrchestrator.Holds.tunes.firstIndex(of: .pathRadius))
        #expect(holds.amounts[lane] > 0.5 || director.leadChannels.standing > 0.5)
        #expect(holds.isAimed(lane))
        #expect(
            abs(director.leadChannels.orbs.value - director.colorist.layers.presence.sum() / 4)
                < 0.2)
    }

    /// A voice with the piano leading the shape and the place, stepped `seconds`.
    static func pianoLeads(_ voice: inout LeadVoice) {
        var reports = LeadVoice.Reports()
        reports[.piano] = 0.9
        for step in 0..<Int(10 * fps) { _ = voice.step(reports, sectionStart: step == 0, dt: dt) }
    }

    /// A new track or a seek mid-pull moves the aim no faster than the notes' ease allows:
    /// the old notes ease to the new track's, no step. Fails if `restart` forgets the notes
    /// shown too (`notes = nil` in `LeadChannels.restart`).
    @Test func aRestartMidPullMovesTheAimWithoutAStep() {
        var voice = LeadVoice()
        Self.pianoLeads(&voice)
        var channels = LeadChannels()
        var keys: [Float] = []
        for index in 0..<Int(20 * Self.fps) { keys.append(index % 60 < 30 ? 40 : 52) }
        func play(_ keys: [Float]) -> Float {
            var largest: Float = 0
            for key in keys {
                let before = channels.aim.x
                channels.step(
                    voice: voice, targets: (nil, nil, key), strength: 1, busy: false,
                    onsetRate: 1, dt: Self.dt)
                largest = max(largest, abs(channels.aim.x - before))
            }
            return largest
        }
        _ = play(keys)
        #expect(channels.place.pull > 0.98)
        channels.restart()
        let largest = play(Array(repeating: 84, count: Int(4 * Self.fps)))
        // A whole swing over the ease's own pace, with room for the notes' ends moving too.
        let bound = 2 * LeadChannels.placeReach.x * 2 * Self.dt / LeadVoice.easeSeconds
        #expect(largest < bound, "\(largest) against \(bound)")
    }

    /// A lead with no note heard yet pulls nothing, so the lean and the aim don't go to the
    /// low end of the keyboard; the first note's pull then eases in. Fails if the pull acts
    /// before a note (`self.pull = pull`, not `pull * heard`, in `Follow.step`).
    @Test func noPullBeforeTheFirstNote() {
        var voice = LeadVoice()
        Self.pianoLeads(&voice)
        var channels = LeadChannels()
        for _ in 0..<Int(5 * Self.fps) {
            channels.step(
                voice: voice, targets: (nil, nil, nil), strength: 1, busy: false, onsetRate: 1,
                dt: Self.dt)
        }
        #expect(channels.shape.pull == 0 && channels.place.pull == 0)
        var largest: Float = 0
        for _ in 0..<Int(10 * Self.fps) {
            let before = channels.place.pull
            channels.step(
                voice: voice, targets: (70, nil, 70), strength: 1, busy: false, onsetRate: 1,
                dt: Self.dt)
            largest = max(largest, channels.place.pull - before)
        }
        #expect(channels.place.pull > 0.98)
        #expect(largest <= Self.dt / LeadVoice.easeSeconds * 1.01, "\(largest)")
    }

    /// One stray low note widens the place's notes at once, and a minute of a line between
    /// keys 60 and 72 draws them back in, so the line's ends take the frame's sides again
    /// rather than sitting near its middle. Fails if the notes never draw in (`inward` 0 in
    /// `LeadChannels.step`).
    @Test func thePlacesNotesAreTheRegisterOfLate() {
        var channels = LeadChannels()
        func play(_ key: Float, seconds: Float) {
            for _ in 0..<Int(seconds * Float(Self.fps)) {
                channels.step(
                    voice: LeadVoice(), targets: (nil, nil, key), strength: 1, busy: false,
                    onsetRate: 1, dt: Self.dt)
            }
        }
        play(30, seconds: 1)
        play(72, seconds: 3)
        #expect(channels.side(of: 72) > 0.9)
        #expect(channels.side(of: 60) > 0.2, "the stray note puts 60 above the middle")
        for _ in 0..<30 {
            play(60, seconds: 1)
            play(72, seconds: 1)
        }
        #expect(channels.side(of: 72) > 0.9)
        #expect(channels.side(of: 60) < -0.6, "\(channels.side(of: 60))")
    }

    /// One channel follows the notes one by one at a hard tempo, the shape, the first; at a
    /// calm one, events 0.7 s apart or more, two do. Fails if every led channel follows them
    /// (`granted < capacity` dropped) or two always may (`capacity` returning 2).
    @Test func oneChannelFollowsTheEventsAtAHardTempo() {
        var voice = LeadVoice()
        Self.pianoLeads(&voice)
        var channels = LeadChannels()
        for (rate, fast) in [(Float(4), 1), (1, 2)] {
            channels.step(
                voice: voice, targets: (60, nil, 60), strength: 1, busy: false, onsetRate: rate,
                dt: Self.dt)
            let following = [channels.shape, channels.orbs, channels.place].filter(\.fast)
            #expect(following.count == fast, "at \(rate) onsets a second")
            #expect(channels.shape.fast)
        }
    }

    /// A handover from a low note's lead to a high one's glides the place's key over the
    /// ease, never in a step, and the shape, following events, reaches each note quickly.
    /// Fails if a new target is taken at once (`value = target` in `Follow.step`).
    @Test func aHandoverOfTheShapeAndThePlaceHasNoJump() {
        var voice = LeadVoice()
        Self.pianoLeads(&voice)
        var channels = LeadChannels()
        func step(_ key: Float, seconds: Float) -> Float {
            var largest: Float = 0
            for _ in 0..<Int(seconds / Self.dt) {
                let before = channels.place.value
                channels.step(
                    voice: voice, targets: (key, nil, key), strength: 1, busy: false,
                    onsetRate: 4, dt: Self.dt)
                largest = max(largest, abs(channels.place.value - before))
            }
            return largest
        }
        _ = step(40, seconds: 4)
        let largest = step(90, seconds: 14)
        #expect(largest <= 50 * Self.dt / LeadVoice.easeSeconds * 1.01, "\(largest)")
        #expect(abs(channels.place.value - 90) < 0.1)
        _ = step(40, seconds: 1)
        #expect(abs(channels.shape.value - 40) < 0.1, "the shape follows the note quickly")
        #expect(channels.place.value > 60, "the place glides")
    }

    /// While the director's own event holds the picture the pulls ease to nothing, and they
    /// come back after, never a step larger than the ease allows. The director stands them
    /// down for a drop's morph, its compression closing in and a burst's scatter. Fails if
    /// `busy` is ignored (`(1 - standing)` dropped in `LeadChannels.step`) or a clause of
    /// `leadsStandDown` is dropped.
    @Test func nothingPullsWhileTheDirectorsOwnEventRuns() throws {
        var voice = LeadVoice()
        Self.pianoLeads(&voice)
        var channels = LeadChannels()
        func step(busy: Bool, seconds: Float) -> Float {
            var largest: Float = 0
            for _ in 0..<Int(seconds / Self.dt) {
                let before = channels.place.pull
                channels.step(
                    voice: voice, targets: (60, 0.5, 60), strength: 1, busy: busy, onsetRate: 1,
                    dt: Self.dt)
                largest = max(largest, abs(channels.place.pull - before))
            }
            return largest
        }
        // Long enough for the first note's ease in as well.
        _ = step(busy: false, seconds: 10)
        #expect(channels.place.pull > 0.98 && channels.shape.pull > 0.98)
        let down = step(busy: true, seconds: 3)
        #expect(channels.place.pull < 0.01 && channels.shape.pull < 0.01)
        let up = step(busy: false, seconds: 10)
        #expect(channels.place.pull > 0.97)
        #expect(
            down <= Self.dt / LeadChannels.standSeconds && up <= Self.dt / LeadVoice.easeSeconds)
        // A planned drop's burst at 10 s (`DirectorDropTests`).
        var director = DirectorPhraseTests.director(DirectorDropTests.map(before: .main), at: 8)
        var burst = false
        for index in 1...Int(4 * 20) {
            let time = 8 + Double(index) / 20
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: 0.05,
                base: TuningValues(), position: time)
            if direction.burst > 0 { burst = director.leadsStandDown(direction) }
        }
        #expect(burst, "a burst stands the leads down")
        let direction = Direction(base: TuningValues())
        let calm = Director(seed: 3)
        #expect(!calm.leadsStandDown(direction))
        var morph = calm
        morph.dropMoves.morphLeft = 2
        var closing = calm
        closing.dropMoves.closing = 0.5
        #expect(morph.leadsStandDown(direction) && closing.leadsStandDown(direction))
    }
}
