import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// A piano's struck notes as glints (ADR 0253).
@Suite struct PianoKeysTests {
    /// Two notes, a low one soft and a high one hard, at a piano confidence of `piano`.
    static func heard(piano: Float) -> LiveFeatures {
        LiveFeatures(
            bands: .zero, level: 0.5, onsets: .zero, isTapped: true,
            notes: SIMD8(84, 1, 40, 0.5, 0, 0, 0, 0), piano: piano)
    }

    /// The glints come in only once the track has sounded piano-like for a while, and go once
    /// it hasn't; a low key glints left of a high one, a hard note brighter, a soft one within
    /// `sizes` of it (ADR 0432); 0 turns them off.
    @Test func glintsComeInWhileThePianoHoldsAndSitByPitch() {
        var keys = PianoKeys()
        let dt: Float = 1.0 / 60
        func run(_ seconds: Float, piano: Float, amount: Float = 1) -> SIMD16<Float> {
            var glints = SIMD16<Float>.zero
            for _ in 0..<Int(seconds / dt) {
                glints = keys.step(Self.heard(piano: piano), dt: dt, amount: amount)
            }
            return glints
        }
        #expect(run(PianoKeys.enterSeconds * 0.9, piano: 0.9)[2] == 0, "in before it held")
        let glints = run(PianoKeys.enterSeconds + 4 * PianoKeys.fadeSeconds, piano: 0.9)
        #expect(glints[2] > 0.9, "the hard note's light \(glints[2])")
        // Struck at 0.5 against 1: 0.85 of the hard note's size.
        #expect(
            abs(glints[6] / glints[2] - 0.85) < 1e-3, "the soft note's light \(glints[6])")
        #expect(glints[4] < 0 && glints[0] > 0, "low at \(glints[4]), high at \(glints[0])")
        #expect(run(PianoKeys.leaveSeconds + 6 * PianoKeys.fadeSeconds, piano: 0.1)[2] < 0.01)
        var off = PianoKeys()
        for _ in 0..<600 {
            #expect(off.step(Self.heard(piano: 0.9), dt: dt, amount: 0) == .zero)
        }
    }

    /// A piece of struck notes, seven a second, each `(seconds, key, strength)`, its strength
    /// drawn from 0.15 to 1 and its key over three octaves: a sonata's quick movement as the
    /// analysis reports it.
    static func notes(seconds: Double) -> [(Double, Float, Float)] {
        var random = SeededRandom(seed: 0x0432)
        var played: [(Double, Float, Float)] = []
        var at = 0.0
        while at < seconds {
            played.append((at, Float(48 + Int(random.next() * 36)), 0.15 + 0.85 * random.next()))
            at += 1.0 / 7
        }
        return played
    }

    /// The features `seconds` into `played`: the newest note in the first lane and the three
    /// before it after, each fading as the analysis's does, the piano's own confidence 0 (a
    /// fast run drops it), quiet, with no drums.
    static func features(_ seconds: Double, _ played: [(Double, Float, Float)]) -> LiveFeatures {
        var made = LiveFeatures(
            bands: SIMD16(repeating: 0.3), level: 0.4, onsets: .zero, isTapped: true,
            notes: .zero, piano: 0)
        let sounding = played.filter { $0.0 <= seconds }.suffix(4).reversed()
        for (lane, note) in sounding.enumerated() {
            made.notes[2 * lane] = note.1
            made.notes[2 * lane + 1] = note.2 * Float(exp(-(seconds - note.0) / 0.6))
        }
        return made
    }

    /// Over 60 s of notes seven a second on a track its lead carries, with the piano's own
    /// confidence at 0: from 5 s, every note glints the frame it is struck, and notes struck at
    /// 0.5 to 0.7 glint within 0.1 of each other (ADR 0432). Mutations: the glints on only
    /// while the piano holds (none glints); sizes by strength squared (0.25 to 0.49);
    /// `faintest` at 0.3 (the notes under it go dark).
    @Test func everyNoteGlintsWhileOneVoiceCarriesTheTrack() {
        let started = Date()
        let dt: Float = 1.0 / 60
        let played = Self.notes(seconds: 60)
        var keys = PianoKeys()
        var (struck, lit) = (0, 0)
        var sizes: [Float] = []
        var next = 0
        for frame in 0..<(60 * 60) {
            let seconds = Double(frame) / 60
            keys.hear(lead: 0.6, drums: false)
            let glints = keys.step(Self.features(seconds, played), dt: dt, amount: 1)
            guard next < played.count, played[next].0 <= seconds else { continue }
            let note = played[next]
            next += 1
            guard seconds >= 5 else { continue }
            struck += 1
            if glints[2] > 0.5 { lit += 1 }
            if (0.5...0.7).contains(note.2) { sizes.append(glints[2]) }
        }
        #expect(lit == struck, "\(lit) of \(struck) notes glinted")
        let spread = (sizes.max() ?? 0) - (sizes.min() ?? 1)
        #expect(sizes.count > 50 && spread < 0.1, "\(sizes.count) sizes spread over \(spread)")
        #expect(Date().timeIntervalSince(started) < 10)
    }

    /// The carried track's glints stay off while a kick is heard or the lead is unsure, with
    /// the piano's own confidence at 0. Mutation: the kick's line left out of `hear` (they
    /// glint over the kick).
    @Test func onlyACarriedTrackKeepsItsGlints() {
        let dt: Float = 1.0 / 60
        let played = Self.notes(seconds: 10)
        func light(lead: Float, drums: Bool) -> Float {
            var keys = PianoKeys()
            var most: Float = 0
            for frame in 0..<(10 * 60) {
                keys.hear(lead: lead, drums: drums)
                let glints = keys.step(
                    Self.features(Double(frame) / 60, played), dt: dt, amount: 1)
                most = max(most, glints[2])
            }
            return most
        }
        #expect(light(lead: 0.6, drums: false) > 0.9)
        #expect(light(lead: 0.6, drums: true) == 0)
        #expect(light(lead: 0.2, drums: false) == 0)
    }

    /// A note keeps the size it was struck with as it decays and as newer notes push it down
    /// the lanes: its light falls as the square of its share of that strength. Mutation:
    /// the struck strength not kept (a fading note glints whole at its faded strength's size).
    @Test func aNoteKeepsItsStruckSizeAsItFades() {
        let dt: Float = 1.0 / 60
        var keys = PianoKeys()
        func heard(_ notes: SIMD8<Float>) -> LiveFeatures {
            LiveFeatures(
                bands: .zero, level: 0.4, onsets: .zero, isTapped: true, notes: notes, piano: 0)
        }
        for _ in 0..<(5 * 60) {
            keys.hear(lead: 0.6, drums: false)
            _ = keys.step(heard(SIMD8(60, 0.6, 0, 0, 0, 0, 0, 0)), dt: dt, amount: 1)
        }
        let whole = keys.step(heard(SIMD8(60, 0.6, 0, 0, 0, 0, 0, 0)), dt: dt, amount: 1)[2]
        let faded = keys.step(heard(SIMD8(60, 0.3, 0, 0, 0, 0, 0, 0)), dt: dt, amount: 1)[2]
        #expect(abs(faded / whole - 0.25) < 0.01, "faded to \(faded / whole)")
        // A new note comes in above it: the old one, now in the second lane, keeps its fade.
        let pushed = keys.step(heard(SIMD8(64, 0.8, 60, 0.3, 0, 0, 0, 0)), dt: dt, amount: 1)
        #expect(abs(pushed[6] / whole - 0.25) < 0.01, "moved down at \(pushed[6] / whole)")
    }

    /// The newest note's light after 20 s of `played` on a track its lead carries, the piano's
    /// own confidence at `piano`, the passage's level at `level` throughout.
    static func light(
        level: Float, piano: Float = 0, strength: Float = 0.6, seconds: Float = 20
    ) -> Float {
        let dt: Float = 1.0 / 60
        var keys = PianoKeys()
        var glints = SIMD16<Float>.zero
        for _ in 0..<Int(seconds / dt) {
            keys.hear(lead: 0.6, drums: false)
            glints = keys.step(
                LiveFeatures(
                    bands: .zero, level: 0.4, onsets: .zero, isTapped: true,
                    notes: SIMD8(60, strength, 0, 0, 0, 0, 0, 0), piano: piano),
                dt: dt, amount: 1, level: level)
        }
        return glints[2]
    }

    /// A soft passage glints smaller than a loud one at the same struck strength, `passageFloor`
    /// of its size, and a passage between them between; notes of like strength in one passage
    /// glint alike, whatever the passage: a note at 0.7 is 0.91 of a full one's, at 0.5 0.85.
    /// Mutations: the level not read (the sizes are equal); `passageFloor` at 1 (equal); the
    /// light by the strength squared (the ratio at 0.7 over 0.5 is 1.96).
    @Test func aSoftPassageGlintsSmallerThanALoudOne() {
        let (soft, middle, loud) = (
            Self.light(level: 0), Self.light(level: 0.28), Self.light(level: 1)
        )
        #expect(loud > 0.5, "\(loud)")
        #expect(abs(soft / loud - PianoKeys.passageFloor) < 0.01, "\(soft) of \(loud)")
        #expect(middle > soft * 1.2 && middle < loud * 0.9, "\(soft), \(middle), \(loud)")
        for level: Float in [0, 1] {
            let (low, high) = (
                Self.light(level: level, strength: 0.5), Self.light(level: level, strength: 0.7)
            )
            #expect(abs(high / low - 0.91 / 0.85) < 0.01, "level \(level): \(low), \(high)")
        }
    }

    /// The size follows the passage over seconds, not note by note: a level that drops from
    /// loud to soft moves the glint a little in the next quarter second and all the way within
    /// ten seconds. Mutation: no easing (`passage = passageAim`), which moves it at once.
    @Test func theSizeFollowsThePassageOverSeconds() {
        let dt: Float = 1.0 / 60
        var keys = PianoKeys()
        let note = LiveFeatures(
            bands: .zero, level: 0.4, onsets: .zero, isTapped: true,
            notes: SIMD8(60, 0.6, 0, 0, 0, 0, 0, 0), piano: 0)
        func run(_ seconds: Float, level: Float) -> Float {
            var glints = SIMD16<Float>.zero
            for _ in 0..<Int(seconds / dt) {
                keys.hear(lead: 0.6, drums: false)
                glints = keys.step(note, dt: dt, amount: 1, level: level)
            }
            return glints[2]
        }
        let loud = run(20, level: 1)
        let soon = run(0.25, level: 0)
        let late = run(10, level: 0)
        #expect(soon > loud * 0.9, "\(soon) a quarter second after \(loud)")
        #expect(abs(late / loud - PianoKeys.passageFloor) < 0.01, "\(late) of \(loud)")
    }

    /// Where the piano's own confidence holds, the notes' strengths carry the dynamics and the
    /// glints keep their size in a soft passage. Mutation: the confidence left out of the
    /// share (a held piano's glints shrink too).
    @Test func aHeldPianoKeepsItsGlintsInASoftPassage() {
        let loud = Self.light(level: 1, piano: 0.9)
        let soft = Self.light(level: 0, piano: 0.9)
        #expect(soft / loud > 0.97, "\(soft) of \(loud)")
    }
}
