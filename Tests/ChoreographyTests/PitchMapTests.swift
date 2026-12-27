import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// One meaning for pitch (99u2): `PitchMap` places a key and colors a pitch class, and every
/// reader of pitch agrees with it.
@Suite(.largeStack) struct PitchMapTests {
    /// A higher key sits right of and above a lower one, everywhere on the keyboard, with
    /// the ends at the frame's reach and keys past them held there.
    @Test func thePlaceRisesWithTheKey() {
        let range = LiveFeatures.noteKeys
        var last = PitchMap.place(of: Float(range.lowerBound))
        #expect(last == SIMD2(-PitchMap.across, -PitchMap.height))
        for step in 1...(4 * (range.upperBound - range.lowerBound)) {
            let place = PitchMap.place(of: Float(range.lowerBound) + Float(step) / 4)
            #expect(place.x > last.x && place.y > last.y, "\(place) after \(last)")
            last = place
        }
        #expect(last == SIMD2(PitchMap.across, PitchMap.height))
        #expect(PitchMap.place(of: 10) == PitchMap.place(of: Float(range.lowerBound)))
        #expect(PitchMap.place(of: 120) == last)
    }

    /// A pitch class has one hue wherever it is asked: as a melody's note (in
    /// `CutsAndMelodyTests`), as a major key's tonic and as a minor key's relative major, and
    /// each class its own, a fifth a twelfth of the wheel on.
    @Test func aPitchClassHasOneHue() {
        var hues = Set<Float>()
        for pitchClass in 0..<12 {
            let hue = PitchMap.hue(ofClass: pitchClass)
            #expect(KeyHue.hue(tonic: pitchClass, isMinor: false) == hue)
            #expect(KeyHue.hue(tonic: (pitchClass + 9) % 12, isMinor: true) == hue)
            let fifth = PitchMap.hue(ofClass: (pitchClass + 7) % 12)
            #expect(abs(KeyHue.wrapped(fifth - hue) - 1.0 / 12) < 1e-6)
            hues.insert(hue)
        }
        #expect(hues.count == 12)
    }

    /// The piano's glints sit where `PitchMap` places their keys.
    @Test func thePianosGlintsSitAtTheirKeysPlaces() {
        var keys = PianoKeys()
        var glints = SIMD16<Float>.zero
        for _ in 0..<240 {
            glints = keys.step(PianoKeysTests.heard(piano: 0.9), dt: 1.0 / 60, amount: 1)
        }
        let notes = PianoKeysTests.heard(piano: 0.9).notes
        for lane in 0..<2 {
            #expect(glints[4 * lane + 2] > 0)
            let place = PitchMap.place(of: notes[2 * lane])
            #expect(SIMD2(glints[4 * lane], glints[4 * lane + 1]) == place, "lane \(lane)")
        }
    }

    /// With no piano, the director gives the frames it gave before `PitchMap`: over ambient
    /// music in A minor, then E minor, with a melody running, the base hue, the key's hue and
    /// the chord's bend match values recorded before the change, and no glint lights. The
    /// melody's hue is left out: it moved from the chromatic order to fifths, and only the
    /// melody palette, which never enters at the default Melody Color, shows it. At a Lead
    /// voice of 0, the hue as it was before the lead voice.
    @Test func aFrameWithNoPianoIsUnchanged() {
        let notes: [Float] = [69, 71, 72, 76, 74]
        var base = TuningValues.trackOnly
        base[.leadVoice] = 0
        // Recorded before Answer Budget slowed the hue in quiet music (`QuietBuild`).
        base[.answerBudget] = 0
        // Nor sections that move the hue, the order and the spread (ADR 0645).
        base[.scenePressures] = 0
        let frames = DirectorTests.run(seconds: 24, base: base, director: Director(seed: 7)) {
            seconds in
            var features = DirectorTests.ambient(seconds)
            features.pitchClasses = ColorExpansionTests.classes(
                tonic: seconds < 10 ? 9 : 4, minor: true)
            return features.with(
                melody: MelodyReading(
                    key: notes[Int(seconds * 2) % notes.count], confidence: 0.8))
        }
        func near(_ value: Float, _ recorded: Float) -> Bool { abs(value - recorded) < 1e-5 }
        let hues = stride(from: 360, to: frames.count, by: 360).map {
            frames[$0].direction.baseHue
        }
        for (hue, recorded) in zip(hues, [0.68273103, 0.6776252, 0.64055014] as [Float]) {
            #expect(near(hue, recorded), "base hue \(hue), recorded \(recorded)")
        }
        let total = frames.reduce(Float(0)) { $0 + $1.direction.baseHue }
        #expect(abs(total - 949.25214) < 1e-2, "the base hues sum to \(total)")
        let last = frames.last!.direction
        #expect(near(last.color.keyHue, 0.07370701), "key hue \(last.color.keyHue)")
        #expect(near(last.color.chordBend, 0.00017231955), "chord bend \(last.color.chordBend)")
        #expect(frames.allSatisfy { $0.direction.glints == .zero })
    }
}
