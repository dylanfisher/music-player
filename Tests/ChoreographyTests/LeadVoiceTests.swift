import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The lead voice (99u2): one lead a channel by the drivers' order and floors, chosen at a
/// section's start or when the lead falls under its keep, its shares eased; and the director
/// stepping it, reading and logging only.
@Suite(.largeStack) struct LeadVoiceTests {
    static let dt: Float = 1.0 / 60

    /// Steps `voice` for `seconds` with the drivers at `values`, the rest at 0, a section
    /// starting at the first step if `section`; returns the largest change of any share in
    /// one step.
    @discardableResult
    static func run(
        _ voice: inout LeadVoice, seconds: Float, _ values: [LeadVoice.Driver: Float],
        section: Bool = false
    ) -> Float {
        var reports = LeadVoice.Reports()
        for (driver, value) in values { reports[driver] = value }
        var largest: Float = 0
        for step in 0..<Int((seconds / dt).rounded()) {
            let before = voice.shares
            _ = voice.step(reports, sectionStart: section && step == 0, dt: dt)
            for (old, new) in zip(before, voice.shares) {
                largest = max(largest, (new - old).max(), (old - new).max())
            }
        }
        return largest
    }

    /// With the melody and the key both confident, the melody, first in the order, leads the
    /// hue: its share comes to 1 and the key's stays 0. Fails if every confident driver gets
    /// a share of 1 (`target[driver.rawValue] = 1` for each over its floor).
    @Test func twoConfidentDriversGiveOneLead() {
        var voice = LeadVoice()
        Self.run(&voice, seconds: 10, [.melody: 0.9, .key: 0.9], section: true)
        #expect(voice.lead(of: .hue) == .melody)
        #expect(voice.share(of: .melody, in: .hue) > 0.99)
        #expect(voice.share(of: .key, in: .hue) == 0)
        #expect(voice.lead(of: .orbs) == nil, "neither may lead the orbs")
        #expect(
            voice.line
                == "lead  hue: melody 0.90 · shape: melody 0.90 · orbs: none · place: melody 0.90")
    }

    /// At a section's start the piano takes the hue from the melody, and the shares cross over
    /// `easeSeconds` with no step larger than one frame's ease. Fails if the shares jump to
    /// the target (`shares[index] = target`).
    @Test func aHandoverIsEased() {
        var voice = LeadVoice()
        Self.run(&voice, seconds: 10, [.melody: 0.9], section: true)
        let largest = Self.run(
            &voice, seconds: 3 * LeadVoice.easeSeconds, [.melody: 0.9, .piano: 0.9], section: true)
        #expect(voice.lead(of: .hue) == .piano)
        #expect(largest <= Self.dt / LeadVoice.easeSeconds * 1.01, "\(largest)")
        #expect(voice.share(of: .piano, in: .hue) > 0.9)
        #expect(voice.share(of: .melody, in: .hue) < 0.1)
    }

    /// The element layers, confident alone, lead the orbs and never the hue: they have no hue
    /// of their own. Fails with the hue in their row (`[.hue, .orbs]`).
    @Test func theLayersLeadTheOrbsAndNeverTheHue() {
        var voice = LeadVoice()
        Self.run(&voice, seconds: 5, [.layers: 1], section: true)
        #expect(voice.lead(of: .orbs) == .layers)
        #expect(voice.lead(of: .hue) == nil)
        #expect(voice.owned(.hue) == 0)
    }

    /// A lead between its keep and its floor holds; under its keep the channel is the
    /// director's own and every share eases to 0; and a section with no driver over its floor
    /// starts as the director's. Fails if a lead must stay over its floor
    /// (`reports[$0] >= $0.floor` in `holds`).
    @Test func underTheKeepTheChannelReturnsToTheDirector() {
        var voice = LeadVoice()
        Self.run(&voice, seconds: 5, [.melody: 0.9], section: true)
        Self.run(&voice, seconds: 5, [.melody: 0.4])
        #expect(voice.lead(of: .hue) == .melody, "held between its keep and its floor")
        var reports = LeadVoice.Reports()
        reports[.melody] = 0.2
        let line = voice.step(reports, sectionStart: false, dt: Self.dt)
        #expect(
            line == "lead hue: melody → none (melody under 0.30), shape: melody → none"
                + " (melody under 0.30), place: melody → none (melody under 0.30)")
        let largest = Self.run(&voice, seconds: 10 * LeadVoice.easeSeconds, [.melody: 0.2])
        #expect(LeadVoice.Channel.allCases.allSatisfy { voice.lead(of: $0) == nil })
        #expect(voice.shares.allSatisfy { $0.max() < 0.01 })
        #expect(largest <= Self.dt / LeadVoice.easeSeconds * 1.01)
        var quiet = LeadVoice()
        Self.run(&quiet, seconds: 1, [.key: 0.45, .timbre: 0.2], section: true)
        #expect(quiet.lead(of: .hue) == nil)
    }

    /// Mid-section the melody keeps the hue though the piano, before it in the order, grows
    /// confident; the next section's start hands it to the piano. Fails if every step chooses
    /// again (`if true` for `if sectionStart || !holds`).
    @Test func aSectionStartMayChangeTheLeadAndMidSectionItHolds() {
        var voice = LeadVoice()
        Self.run(&voice, seconds: 5, [.melody: 0.9], section: true)
        Self.run(&voice, seconds: 20, [.melody: 0.9, .piano: 0.9])
        #expect(voice.lead(of: .hue) == .melody)
        var reports = LeadVoice.Reports()
        reports[.melody] = 0.9
        reports[.piano] = 0.9
        let line = voice.step(reports, sectionStart: true, dt: Self.dt)
        #expect(voice.lead(of: .hue) == .piano)
        #expect(line?.hasSuffix(", section start") == true, "\(line ?? "nil")")
    }

    /// Tapped features with the synth's motif at `motif` and the piano at `piano`.
    static func heard(motif: Float, piano: Float) -> LiveFeatures {
        var features = LiveFeatures(
            bands: SIMD16(repeating: 0.5), level: 0.5, onsets: .zero, isTapped: true,
            notes: SIMD8(64, 0.8, 0, 0, 0, 0, 0, 0), piano: piano)
        features.synth.motifConfidence = motif
        return features
    }

    /// A new track lets every channel choose again: the motif holds the shape though the
    /// piano, before it in the order, came in mid-section, and after `startTrack` the piano
    /// leads it, logged as a restart. Fails without `leadVoice.restart()` in
    /// `restartMelody`.
    @Test func aNewTrackRestartsTheLeads() throws {
        var director = Director(seed: 3)
        director.startTrack(nil, seed: 3)
        let base = TuningValues()
        func run(_ seconds: Float, piano: Float) {
            for _ in 0..<Int(seconds / Self.dt) {
                _ = director.step(
                    features: Self.heard(motif: 0.9, piano: piano), occupancy: nil, dt: Self.dt,
                    base: base)
            }
        }
        run(1, piano: 0)
        run(5, piano: 0.9)
        try #require(director.piano.weight > PianoKeys.sure)
        try #require(director.leadVoice.lead(of: .shape) == .motif)
        director.startTrack(nil, seed: 4)
        run(Self.dt, piano: 0.9)
        #expect(director.leadVoice.lead(of: .shape) == .piano)
        #expect(director.log.lines.last { $0.contains("lead ") }?.hasSuffix(", restart") == true)
    }

    /// Music where every driver of the hue, the shape and the place has something to say:
    /// a hard kick, a held melody, a piano, a synth motif and a C major chord.
    static func voiced(_ seconds: Double) -> LiveFeatures {
        var features = DirectorTests.hard(seconds)
        features.melody = MelodyReading(key: 64, confidence: seconds < 3 ? 0.9 : 0.1)
        features.piano = seconds > 1 ? 0.9 : 0
        features.notes = SIMD8(64, 0.8, 0, 0, 0, 0, 0, 0)
        features.synth.motifConfidence = 0.8
        for pitch in [0, 4, 7] { features.pitchClasses[pitch] = 1 }
        return features
    }

    /// The same seed and signal give the same leads and the same log lines at every step.
    /// Fails if the choice draws from the system's randomness
    /// (`Driver.allCases.shuffled().first`).
    @Test func theSameSeedAndSignalGiveTheSameLeads() {
        var first = Director(seed: 5)
        var second = Director(seed: 5)
        first.startTrack(nil, seed: 5)
        second.startTrack(nil, seed: 5)
        let base = TuningValues()
        for index in 0..<480 {
            let features = Self.voiced(Double(index) * Double(Self.dt))
            _ = first.step(features: features, occupancy: nil, dt: Self.dt, base: base)
            _ = second.step(features: features, occupancy: nil, dt: Self.dt, base: base)
            #expect(first.leadVoice == second.leadVoice)
        }
        #expect(first.log.lines == second.log.lines)
        #expect(first.log.lines.contains { $0.contains("lead hue:") })
    }

    /// At a Lead voice of 0 the picture is the one without a lead voice: the director's
    /// `Direction` at every step is the same whatever the lead voice holds, here every channel
    /// led with full shares against the leads it would have chosen. Its step changes only the
    /// lead voice and the log. With the helix held, the form's lean, its aim and the
    /// orchestrator's held values are the same too. Fails if the hue's share ignores the panel
    /// (`let owned = voice.owned(.hue)` in `HueLead.step`) or a channel's does (`pull: strength
    /// * …` made `pull: voice.owned(channel) * …` in `LeadChannels.step`), or cymatics' note
    /// is the lead's at 0 (`shapeNote(features) ?? ownNote(features)` in `driveShapes`).
    /// With cymatics held, its note is the director's own at 0, whatever leads the shape.
    @Test(arguments: [Formation?.none, .helix, .cymatics])
    func atNoStrengthThePictureIsTheSameWhateverTheLeadVoiceHolds(formation: Formation?) {
        var scrambled = LeadVoice()
        var all = LeadVoice.Reports()
        all.confidences = SIMD16(repeating: 1)
        for _ in 0..<600 { _ = scrambled.step(all, sectionStart: true, dt: Self.dt) }
        var plain = Director(seed: 3)
        var other = Director(seed: 3)
        plain.startTrack(nil, seed: 3)
        other.startTrack(nil, seed: 3)
        var base = TuningValues()
        if let formation {
            base[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        }
        base[.leadVoice] = 0
        var differing = 0
        for index in 0..<400 {
            let features = Self.voiced(Double(index) * Double(Self.dt))
            other.leadVoice = scrambled
            let direction = plain.step(features: features, occupancy: nil, dt: Self.dt, base: base)
            if direction != other.step(features: features, occupancy: nil, dt: Self.dt, base: base)
            {
                differing += 1
            }
        }
        #expect(differing == 0)
        #expect(plain.leadVoice.lead(of: .hue) != nil, "a driver led the hue")
        #expect(plain.leadVoice != scrambled)
    }

    // The hue through the lead voice.

    static let notes: [Float] = [64, 67, 60, 69]

    /// The hard signal with a melody at `confidence`, held on each of `notes` for 6 s in turn
    /// or on `note`, over a C major chord when `keyed`, so the key is found too.
    static func sung(
        _ seconds: Double, confidence: Float = 0.9, note: Float? = nil, keyed: Bool = true
    ) -> LiveFeatures {
        var features = DirectorTests.hard(seconds)
        features.melody = MelodyReading(
            key: note ?? notes[Int(seconds / 6) % notes.count], confidence: confidence)
        if keyed { for pitch in [0, 4, 7] { features.pitchClasses[pitch] = 1 } }
        return features
    }

    /// The frames a second these tests step the director at.
    static let fps = 15.0

    /// The gap between two hues around the wheel, 0 to 0.5.
    static func gap(_ a: Float, _ b: Float) -> Float { abs(KeyHue.wrapped(a - b)) }

    /// The base hue's largest change in a step allowed while the lead's hue glides: its
    /// glide's at the widest gap, with some room for the director's own motion.
    static let glideStep = 0.6 * Float(1 / fps) / LeadVoice.easeSeconds

    /// `director` stepped at `fps` from `from` to `to` seconds with `base` and `heard`,
    /// `each` called after every step with the time, the direction and the director; returns
    /// the largest change of the base hue in one step.
    @discardableResult
    static func play(
        _ director: inout Director, from: Double = 0, to: Double,
        base: TuningValues = TuningValues(), position: Bool = false,
        heard: (Double) -> LiveFeatures,
        each: (Double, Direction, Director) -> Void = { _, _, _ in }
    ) -> Float {
        let dt = 1 / fps
        var largest: Float = 0
        var last: Float?
        for index in 1...Int(((to - from) / dt).rounded()) {
            let time = from + Double(index) * dt
            let direction = director.step(
                features: heard(time), occupancy: nil, dt: Float(dt), base: base,
                position: position ? time : nil)
            if let last { largest = max(largest, gap(direction.baseHue, last)) }
            last = direction.baseHue
            each(time, direction, director)
        }
        return largest
    }

    /// Rule 13: while the melody leads the hue, the base hue is its note's hue, note after
    /// note, and two seeds give the same hue; at a Lead voice of 0 the seeds' wanderers part
    /// them. Fails if the lead's hue is never taken (`guard owned > 0` made `guard owned > 2`
    /// in `HueLead.step`).
    @Test func theHueFollowsItsLeadAlikeWithAnotherSeed() {
        func hues(seed: UInt32, strength: Double, seconds: Double = 24) -> [Float] {
            var director = Director(seed: seed)
            director.startTrack(nil, seed: seed)
            var base = TuningValues()
            base[.leadVoice] = strength
            // Answer Budget slows the hue in quiet music before a peak (`QuietBuild`), and a track's
            // own scheme takes a note's turn less far, from its own home (ADR 0567).
            base[.answerBudget] = 0
            base[.colorSchemes] = 0
            var hues: [Float] = []
            Self.play(
                &director, to: seconds, base: base, heard: { Self.sung($0) },
                each: { time, direction, director in
                    hues.append(direction.baseHue)
                    if time > 6 { #expect(director.leadVoice.lead(of: .hue) == .melody) }
                })
            return hues
        }
        let first = hues(seed: 3, strength: 1)
        let second = hues(seed: 11, strength: 1)
        // The last step of each 6 s note, from the second note on.
        let perNote = Int(6 * Self.fps)
        for note in 1...3 {
            let end = perNote * (note + 1) - 2
            let hue = PitchMap.hue(ofKey: Self.notes[note % Self.notes.count])
            #expect(Self.gap(first[end], hue) < 0.02, "note \(note): \(first[end]) to \(hue)")
            #expect(Self.gap(second[end], hue) < 0.02, "note \(note): \(second[end]) to \(hue)")
        }
        let apart = zip(first, second).dropFirst(perNote * 2).map { Self.gap($0, $1) }.max()!
        #expect(apart < 0.02, "\(apart)")
        let off = zip(
            hues(seed: 3, strength: 0, seconds: 16), hues(seed: 11, strength: 0, seconds: 16)
        ).dropFirst(perNote).map { Self.gap($0, $1) }.max()!
        #expect(off > 0.05, "\(off)")
    }

    /// The panel's Lead voice reaches the hue: at 0.5 the director's wanderers act by half of
    /// what they would with no lead, and the hue is neither that of a Lead voice of 0 nor of
    /// 1. Fails if the step reads a fixed strength (`strength: 1` in `Director.leadHue`).
    @Test func thePanelsStrengthReachesTheHue() {
        func play(_ strength: Double) -> (hue: Float, free: Float) {
            var director = Director(seed: 3)
            director.startTrack(nil, seed: 3)
            var base = TuningValues()
            base[.leadVoice] = strength
            var hue: Float = 0
            Self.play(
                &director, to: 8, base: base, heard: { Self.sung($0) },
                each: { _, direction, _ in hue = direction.baseHue })
            return (hue, director.hueLead.free)
        }
        let (none, full, half) = (play(0), play(1), play(0.5))
        #expect(abs(half.free - 0.5) < 0.02, "\(half.free)")
        #expect(none.free == 1)
        #expect(Self.gap(half.hue, none.hue) > 0.01, "\(half.hue) against \(none.hue)")
        #expect(Self.gap(half.hue, full.hue) > 0.01, "\(half.hue) against \(full.hue)")
    }

    /// The direction carries the hue's free share, and the band it gives the renderer acts by
    /// it: while the melody owns the hue the swing is all but gone, and at a Lead voice of 0 it
    /// is the band to the bit. Fails if the director leaves the share out (`direction.hueFree =
    /// hueLead.free` dropped in `Director.step`).
    @Test func theHuesSwingActsByItsFreeShare() {
        func play(_ strength: Double) -> (direction: Direction, free: Float) {
            var director = Director(seed: 3)
            director.startTrack(nil, seed: 3)
            var base = TuningValues()
            base[.leadVoice] = strength
            var last = Direction(base: base)
            Self.play(
                &director, to: 8, base: base, heard: { Self.sung($0) },
                each: { _, direction, _ in last = direction })
            return (last, director.hueLead.free)
        }
        let led = play(1)
        #expect(led.free < 0.1, "\(led.free)")
        #expect(led.direction.hueFree == led.free)
        #expect(led.direction.value(of: .hueBand) == led.direction.hueBand * led.free)
        let none = play(0).direction
        #expect(none.hueFree == 1)
        #expect(none.value(of: .hueBand) == none.hueBand)
    }

    /// When the melody fades the key takes the hue mid-section, and the hue glides from the
    /// melody's note's to the key's, the cast's home hue of the key heard, with no step larger
    /// than the glide allows. Fails if the hue shown for the lead jumps to the new lead's
    /// (`hue = goal` in `HueLead.step`).
    @Test func aHandoverOfTheHueHasNoJump() throws {
        var director = Director(seed: 3)
        director.startTrack(nil, seed: 3)
        // The key leads to the cast's home hue only with the cast on and the scheme's off.
        var base = TrackCastTests.casting()
        base[.colorSchemes] = 0
        Self.play(&director, to: 12, base: base) { Self.sung($0, note: 64) }
        try #require(director.leadVoice.lead(of: .hue) == .melody)
        let from = director.melody.hue
        let largest = Self.play(&director, from: 12, to: 24, base: base) {
            Self.sung($0, confidence: 0.1, note: 64)
        }
        try #require(director.leadVoice.lead(of: .hue) == .key)
        let cast = try #require(director.cast)
        let tonic = try #require(director.colorist.key.tonic)
        let key = cast.homeHue(tonic: tonic, minorness: director.colorist.key.minorness)
        try #require(Self.gap(from, key) > 0.1, "a handover across the wheel")
        #expect(Self.gap(director.hueLead.hue, key) < 0.01)
        #expect(largest < Self.glideStep, "\(largest)")
    }

    /// While the melody owns the hue the director's turn, wander and jumps stand still, and
    /// once it goes they move again. Fails without the hold on the turn (`* hueLead.free` on
    /// `hueTurns`), on the wander (on `w(11)`) or on a phrase's jump (in `fire`).
    @Test func theWanderersStopWhileALeadOwnsTheHue() {
        var director = Director(seed: 3)
        director.startTrack(nil, seed: 3)
        let base = TuningValues()
        /// How far the wandered hue and the turn move over 4 s from `from` hearing `heard`, and
        /// a jump's size.
        func moves(from: Double, heard: (Double) -> LiveFeatures) -> (
            wandered: Float, turns: Float, jump: Float
        ) {
            let (wandered, turns) = (director.hueLead.wandered, director.hueTurns)
            Self.play(&director, from: from, to: from + 4, heard: heard)
            let moved = (Self.gap(director.hueLead.wandered, wandered), director.hueTurns - turns)
            let jump = director.hueJump.target
            var direction = Direction(base: base)
            director.fire(
                .hueJump, why: "test", into: &direction,
                orchestrated: ParameterOrchestrator.Values(base: base))
            return (moved.0, moved.1, abs(director.hueJump.target - jump))
        }
        // The melody leads on the hard signal; the calm one, with no melody, key or piano,
        // leaves the hue to the director.
        Self.play(&director, to: 14) { Self.sung($0, keyed: false) }
        let owned = moves(from: 14) { Self.sung($0, keyed: false) }
        Self.play(&director, from: 18, to: 36, heard: DirectorTests.ambient)
        #expect(director.leadVoice.owned(.hue) < 0.01, "\(director.leadVoice.line)")
        let free = moves(from: 36, heard: DirectorTests.ambient)
        #expect(free.wandered > 0.005 && free.turns > 0 && free.jump > 0.01, "\(free)")
        #expect(owned.wandered < 0.05 * free.wandered, "\(owned) against \(free)")
        #expect(owned.turns < 0.05 * free.turns, "\(owned) against \(free)")
        #expect(owned.jump < 0.05 * free.jump, "\(owned) against \(free)")
    }

    /// A recall's and a mingle's starts and ends, with a handover of the hue in their run (the
    /// piano taking it at the recalled section's start; the melody fading as the mingle
    /// starts), move the base hue by no more in a step than the lead's glide allows: the look's
    /// palettes change on their own and the lead's hue goes on through them. Fails if the hue
    /// shown for the lead jumps (`hue = goal` in `HueLead.step`).
    @Test(arguments: [true, false])
    func aRecallOrAMingleComposesWithTheLeadsHue(recall: Bool) {
        let beat = SongPlanTests.beat
        var director =
            recall
            ? DirectorPhraseTests.director(DirectorRecallTests.map(), at: 0)
            : DirectorPhraseTests.director(LookMingleTests.map(calm: 0.5), at: 6)
        if !recall { director.sinceLook = 200 }
        let start = recall ? DirectorRecallTests.third : LookMingleTests.downbeat
        let end = recall ? start + 4 : start + 33 * 4 * beat
        var recalled = false
        var mingled = false
        var leads: Set<String> = []
        let largest = Self.play(
            &director, from: recall ? 0 : 6, to: end,
            base: recall ? TuningValues() : LookMingleTests.base(), position: true,
            heard: { time in
                var features = Self.sung(
                    time, confidence: !recall && time > start ? 0.1 : 0.9, note: 64)
                if recall && time > DirectorRecallTests.second {
                    features.piano = 0.9
                    features.notes = SIMD8(67, 0.8, 0, 0, 0, 0, 0, 0)
                }
                return features
            },
            each: { time, _, director in
                if director.looks.lastReason == .recall { recalled = true }
                if director.mingleState != nil { mingled = true }
                if time > 3 { leads.insert(director.leadVoice.lead(of: .hue)?.label ?? "none") }
            })
        #expect(recall ? recalled : mingled, "the look changed as asked")
        #expect(leads.count > 1, "\(leads)")
        #expect(largest < Self.glideStep, "\(largest)")
    }

    /// With no driver leading the hue, the default gives the old hue to the bit, the key's and
    /// the timbre's pulls whole: every direction's base hue and color equal those of a Lead
    /// voice of 0. The layers lead the orbs here, and every other field is the old one too
    /// but `orchestrated.pathRadius` and `orchestrated.orbRadius`, the rows their lead holds.
    /// Fails if the pulls shrink by the panel's strength (`*= 1 - strength`, not `*= free`,
    /// in `HueLead.step`), or the place's pull acts with no lead of it (`place.mixed` taking
    /// the orbs' pull in `driveShapes`).
    @Test func withNoLeadTheDefaultIsTheOldHue() {
        var plain = Director(seed: 3)
        var old = Director(seed: 3)
        plain.startTrack(nil, seed: 3)
        old.startTrack(nil, seed: 3)
        var zero = TuningValues.trackOnly
        zero[.leadVoice] = 0
        var (differing, otherwise) = (0, 0)
        for index in 0..<Int(20 * Self.fps) {
            let features = DirectorTests.hard(Double(index) / Self.fps)
            let dt = Float(1 / Self.fps)
            let direction = plain.step(
                features: features, occupancy: nil, dt: dt, base: .trackOnly)
            let before = old.step(features: features, occupancy: nil, dt: dt, base: zero)
            if direction.baseHue != before.baseHue || direction.color != before.color {
                differing += 1
            }
            // Every other field too, but the orbs' two rows the layers' lead holds.
            var rest = direction
            rest.orchestrated.pathRadius = before.orchestrated.pathRadius
            rest.orchestrated.orbRadius = before.orchestrated.orbRadius
            if rest != before { otherwise += 1 }
            #expect(plain.leadVoice.owned(.hue) == 0)
        }
        #expect(plain.leadVoice.lead(of: .orbs) == .layers)
        #expect(differing == 0)
        #expect(otherwise == 0)
        #expect(plain.colorist.ramp == 1, "the timbre's pull came in")
    }

    /// With no driver leading any channel, the default's whole direction is that of a Lead
    /// voice of 0, step by step: a lead voice that leads nothing moves nothing. Fails if a
    /// channel's pull doesn't wait for a lead (`pull: strength * (1 - standing)` in
    /// `LeadChannels.step`).
    @Test func withNoLeadOnAnyChannelTheDefaultIsTheOldDirection() {
        var plain = Director(seed: 3)
        var old = Director(seed: 3)
        plain.startTrack(nil, seed: 3)
        old.startTrack(nil, seed: 3)
        var zero = LeadChannelsTests.helix(strength: 0)
        zero[.leadVoice] = 0
        var differing = 0
        for index in 0..<Int(20 * Self.fps) {
            let features = DirectorTests.ambient(Double(index) / Self.fps)
            let dt = Float(1 / Self.fps)
            let direction = plain.step(
                features: features, occupancy: nil, dt: dt, base: LeadChannelsTests.helix())
            if direction != old.step(features: features, occupancy: nil, dt: dt, base: zero) {
                differing += 1
            }
            #expect(LeadVoice.Channel.allCases.allSatisfy { plain.leadVoice.lead(of: $0) == nil })
        }
        #expect(differing == 0)
    }

    /// Moving the Lead voice from 0 to 1 and back while the melody leads moves the hue by
    /// under half a turn a second, here across the far side of the wheel from the director's
    /// own hue. Fails if the hue takes the panel's value at once (`strength = panel` in
    /// `HueLead.step`), or mixes along the shorter way (`KeyHue.glide(own, toward: hue, share:
    /// owned)`).
    @Test func aMoveOfTheSliderEasesTheHue() {
        var director = Director(seed: 3)
        director.startTrack(nil, seed: 3)
        var base = TuningValues.trackOnly
        base[.colorSchemes] = 0
        base[.leadVoice] = 0
        Self.play(&director, to: 10, base: base) { Self.sung($0, note: 64) }
        base[.leadVoice] = 1
        let up = Self.play(&director, from: 10, to: 20, base: base) { Self.sung($0, note: 64) }
        let led = director.hueLead.hue
        base[.leadVoice] = 0
        let down = Self.play(&director, from: 20, to: 30, base: base) { Self.sung($0, note: 64) }
        let most = Float(1 / Self.fps) / 2
        #expect(up < most && down < most, "\(up), \(down)")
        #expect(Self.gap(led, director.melody.hue) < 0.02)
    }

    /// Piano music with no note struck this track gives the piano no lead of the hue, which
    /// would have no note's hue to give; a new track forgets the last one's notes. Fails if
    /// the piano reports before a note (`features.isTapped ? features.piano : 0` in
    /// `leadReports`) or without `piano.restart()` in `restartMelody`.
    @Test func thePianoLeadsTheHueOnlyOnceANoteIsStruck() {
        var director = Director(seed: 3)
        director.startTrack(nil, seed: 3)
        func heard(notes: Bool) -> (Double) -> LiveFeatures {
            { seconds in
                var features = DirectorTests.ambient(seconds)
                features.piano = 0.9
                if notes { features.notes = SIMD8(64, 0.8, 0, 0, 0, 0, 0, 0) }
                return features
            }
        }
        Self.play(&director, to: 6, heard: heard(notes: false))
        #expect(director.leadVoice.lead(of: .hue) == nil)
        Self.play(&director, from: 6, to: 10, heard: heard(notes: true))
        #expect(director.leadVoice.lead(of: .hue) == .piano)
        director.startTrack(nil, seed: 4)
        Self.play(&director, to: 6, heard: heard(notes: false))
        #expect(director.leadVoice.lead(of: .hue) == nil)
    }

    /// The drivers 99v-c adds, by their place in the order and their floor: the melody before
    /// the riff, which takes the orbs the melody can't lead; the layers before the accents;
    /// the accents and the surge on the orbs alone, and only at `TrackerRun.leading`. Fails
    /// with the accents before the layers in `Driver`'s order, or their floor at
    /// `LeadVoice.keep`.
    @Test func theNewDriversTakeTheirPlaceInTheOrder() {
        func leads(_ values: [LeadVoice.Driver: Float]) -> [LeadVoice.Driver?] {
            var voice = LeadVoice()
            Self.run(&voice, seconds: 1, values, section: true)
            return LeadVoice.Channel.allCases.map { voice.lead(of: $0) }
        }
        #expect(leads([.melody: 0.9, .riff: 0.9]) == [.melody, .melody, .riff, .melody])
        #expect(leads([.layers: 0.9, .accents: 0.9]) == [nil, nil, .layers, nil])
        #expect(leads([.accents: 0.9]) == [nil, nil, .accents, nil])
        #expect(leads([.surge: TrackerRun.leading]) == [nil, nil, .surge, nil])
        #expect(leads([.accents: 0.45, .surge: 0.45]) == [nil, nil, nil, nil])
    }

    /// The sweep leads the shape and the orbs when it is sure, never the hue, which it has no
    /// hue of its own for, or the place; and from the director, a resonance moving over hard
    /// music at `SweepReading.trust`, the most its tracker gives, reaches the lead voice and
    /// leads nothing over 34 s, a section's start included. Fails with the sweep's floor at
    /// the cap (`floor: SweepReading.trust` on its row) or with the hue in its row.
    @Test func theSweepUnderItsFloorNeverLeads() {
        var voice = LeadVoice()
        Self.run(&voice, seconds: 5, [.sweep: 0.9], section: true)
        let leads = LeadVoice.Channel.allCases.map { voice.lead(of: $0) }
        #expect(leads == [nil, .sweep, .sweep, nil], "\(voice.line)")
        var director = Director(seed: 3)
        director.startTrack(nil, seed: 3)
        var led = false
        Self.play(&director, to: 34) { seconds in
            var features = DirectorTests.hard(seconds)
            features.sweep = SweepReading(
                resonanceHz: Float(400 * pow(2, sin(seconds))), bassHz: 55, prominenceDB: 8,
                extentOctaves: 0.8, cycleSeconds: 6.28, confidence: SweepReading.trust)
            return features
        } each: { _, _, director in
            led =
                led
                || LeadVoice.Channel.allCases.contains {
                    director.leadVoice.lead(of: $0) == .sweep
                }
        }
        #expect(director.leadVoice.reports[.sweep] == SweepReading.trust)
        #expect(!led)
    }

    /// A melody of seeded random notes, three a second, which no riff repeats, over ambient
    /// music.
    static func wandering(_ seconds: Double) -> LiveFeatures {
        var x = UInt32(truncatingIfNeeded: Int(seconds * 3) &* 31 &+ 5) &* 0x9E37_79B9
        x ^= x >> 15
        x &*= 0x85EB_CA6B
        x ^= x >> 13
        return DirectorTests.ambient(seconds).with(
            melody: MelodyReading(key: Float(55 + x % 24), confidence: 0.8))
    }

    /// With the riff, the sweep, the accents and the surge silent, the director gives the
    /// frames it gave before they were drivers: over hard music, where the layers lead the
    /// orbs, and over a wandering melody, which leads the hue, the shape and the place, the
    /// base hue, the paths' radius and the formation's pull match values recorded before the
    /// change. Fails if a silent driver leads (`floor: 0` on the riff's row).
    @Test func withTheNewDriversSilentTheDirectionIsAsBefore() {
        let silent: [LeadVoice.Driver] = [.riff, .sweep, .accents, .surge]
        let fps = DirectorTests.fps
        let cases: [((Double) -> LiveFeatures, [Float])] = [
            (
                DirectorTests.hard,
                [0.84329283, 0.6978572, 0.25132564, 763.33984, 906.19464, 50085.973]
            ),
            (Self.wandering, [0.51866144, 0.08421589, 0.25427258, 560.08466, 915.57086, 48463.35]),
        ]
        // Recorded before Answer Budget slowed the hue in quiet music (`QuietBuild`), and before
        // values drifted together (ADR 0585) and tracks drew their wiring (ADR 0587).
        var base = TuningValues.trackOnly
        (base[.answerBudget], base[.sharedDrift], base[.drawnWiring]) = (0, 0, 0)
        // Nor sections that move the hue, the order and the spread (ADR 0645).
        base[.scenePressures] = 0
        for (source, recorded) in cases {
            var director = Director(seed: 3)
            var shaping = AudioShaping()
            var directions: [Direction] = []
            for index in 0..<Int(20 * fps) {
                let time = Double(index) / fps
                let features = shaping.features(
                    live: source(time), mode: .live,
                    smoothingSeconds: TuningValues()[.audioSmoothing], dt: 1 / fps)
                directions.append(
                    director.step(
                        features: features, occupancy: nil, dt: Float(1 / fps),
                        base: base))
                #expect(silent.allSatisfy { director.leadVoice.reports[$0] == 0 })
            }
            let hues = stride(from: 300, to: directions.count, by: 300).map {
                directions[$0].baseHue
            }
            for (hue, value) in zip(hues, recorded) {
                #expect(abs(hue - value) < 1e-5, "base hue \(hue), recorded \(value)")
            }
            let sums = [
                directions.reduce(Float(0)) { $0 + $1.baseHue },
                directions.reduce(Float(0)) { $0 + $1.orchestrated.pathRadius },
                directions.reduce(Float(0)) { $0 + $1.orchestrated.formationPull },
            ]
            for (sum, value) in zip(sums, recorded.suffix(3)) {
                #expect(abs(sum - value) < 1e-2, "sum \(sum), recorded \(value)")
            }
        }
    }
}
