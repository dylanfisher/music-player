import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// A piano alone (ADR 0593): its notes lead, its hammers aren't drums, and a rise of it is no
/// hard track's drop.
@Suite struct SoloPianoTests {
    /// The lead grows as the piano is all there is, the drums heard in it go with it, and hard
    /// music or a drums layer takes it away. No chain of detonations starts on it, however thick
    /// the hits the tracker reads.
    @Test func aPianoAloneLeadsAndHasNoDrums() {
        #expect(NoteLead.alone(piano: 0.9, beside: 0, hardness: 0.02) == 1)
        #expect(NoteLead.alone(piano: 0.9, beside: 0.6, hardness: 0.02) == 0)
        #expect(NoteLead.alone(piano: 0.9, beside: 0, hardness: 0.6) == 0)
        #expect((0.1...0.9).contains(NoteLead.alone(piano: 0.9, beside: 0.2, hardness: 0.02)))
        var tom = DrumReading.none
        (tom.tom, tom.snare, tom.snareConfidence) = (0.8, 0.8, 0.5)
        var lead = NoteLead()
        #expect(lead.heard(tom) == tom)
        for _ in 0..<600 { lead.step(toward: 1, dt: 1 / 60) }
        #expect(lead.heard(tom) == .none)
        #expect(DetonationCue.fits(.main, hardness: 0.02, drums: 0) == 0)
        #expect(DetonationCue.fits(.main, hardness: 0.88, drums: 0.05) == 0)
        #expect(DetonationCue.fits(.main, hardness: 0.88, drums: 0.73) == 1)
        var cue = DetonationCue()
        #expect(
            !(0..<1200).contains { frame in
                cue.step(
                    DetonationCue.Moment(
                        drums: frame % 6 == 0 ? tom : .none, fits: 0, free: true, beat: 0.5,
                        seed: 3, lever: 1), isRunning: false, dt: 1 / 60
                ).starts
            })
    }

    /// While a piano leads, a loud note on its own keeps its push at its own place, not a rift's,
    /// and a phrase coming back lands where it did.
    @Test func aPhraseComingBackLandsAtTheSamePlaces() {
        var form = PianoForm()
        form.follow(seed: 5, changes: 1, formation: .cymatics)
        let phrase: [Float] = [60, 67, 72, 55, 76]
        var landed: [Float: Set<SIMD2<Float>>] = [:]
        var kinds: Set<Float> = []
        var keys = SIMD4<Float>.zero
        for note in 0..<15 {
            let key = phrase[note % phrase.count]
            keys = SIMD4(key, keys.x, keys.y, keys.z)
            let struck = SIMD4<Float>(0.9, note > 0 ? 0.9 : 0, 0, 0)
            for _ in 0..<30 {
                form.answer(
                    keys: keys, struck: struck, strikes: note + 1, dt: 1 / 60, lever: 1, lead: 1)
            }
            landed[key, default: []].insert(form.places[Int(key)]!)
            kinds.insert(form.lanes.kinds.x)
        }
        #expect(landed.values.allSatisfy { $0.count == 1 }, "\(landed)")
        #expect(Set(landed.values.flatMap { $0 }).count == phrase.count)
        #expect(
            kinds.isSubset(
                of: [Float(PianoForm.Kind.swell.rawValue), Float(PianoForm.Kind.press.rawValue)]))
    }

    /// A chord is answered at least as large as its loudest note alone, whichever lane that is in
    /// and whether its notes come together or a frame apart, at the place of its own first note.
    @Test func aChordIsAnsweredAsLargeAsItsLoudestNote() {
        let keys = SIMD4<Float>(60, 64, 67, 72)
        let strengths = SIMD4<Float>(0.3, 0.55, 0.35, 0.3)
        func sizes(_ heard: [(keys: SIMD4<Float>, struck: SIMD4<Float>)]) -> [Float] {
            var form = PianoForm()
            form.follow(seed: 5, changes: 1, formation: .cymatics)
            for _ in 0..<60 {
                form.answer(keys: .zero, struck: .zero, strikes: 0, dt: 1 / 60, lever: 1, lead: 1)
            }
            for (index, note) in heard.enumerated() {
                form.answer(
                    keys: note.keys, struck: note.struck, strikes: index + 1, dt: 1 / 60, lever: 1,
                    lead: 1)
            }
            // The light of a lane is its glint's times its scale.
            return (0..<4).filter { heard.last!.struck[$0] > 0 }.map {
                (0.7 + 0.3 * heard.last!.struck[$0]) * form.scales[$0]
            }
        }
        let alone = sizes([(SIMD4(64, 0, 0, 0), SIMD4(0.55, 0, 0, 0))])[0]
        let together = sizes([(keys, strengths)])
        let apart = sizes([
            (SIMD4(60, 0, 0, 0), SIMD4(0.3, 0, 0, 0)),
            (SIMD4(64, 60, 0, 0), SIMD4(0.55, 0.3, 0, 0)),
        ])
        #expect(together[0] > 1.1 * alone, "\(together) against \(alone)")
        #expect(apart[0] > 1.1 * alone, "\(apart) against \(alone)")
    }

    /// A drop is sized by its own intensity: whole on hard, driven or loud music, small on a piano
    /// alone, and between them by degree.
    @Test func aDropIsAsLargeAsItIsIntense() {
        func size(mix: Float, hardness: Float, drums: Float) -> Float {
            DropStature.sized(
                SongPlan.Event(kind: .drop(rank: 1), seconds: 60, section: 2, size: 1),
                by: DropStature.of(mix: mix, hardness: hardness, drums: drums), seed: 1
            ).size
        }
        #expect(size(mix: 0.67, hardness: 0.88, drums: 0.73) == 1)
        #expect(size(mix: 0.55, hardness: 0.6, drums: 0.01) == 1)
        #expect(size(mix: 0.52, hardness: 0.36, drums: 0.57) == 1)
        let piano = size(mix: 0.42, hardness: 0.02, drums: 0)
        let louder = size(mix: 0.62, hardness: 0.02, drums: 0)
        #expect(piano < 0.35)
        #expect(louder > piano && louder < 0.8)
    }
}
