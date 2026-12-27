import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// How a voice sings shapes its part, and its rests make room (`VoiceManner`, ADR 0660).
@Suite(.largeStack) struct VoiceMannerTests {
    static let fps = 30.0

    /// The director over two lines with three seconds between, in a map that names a voice or none,
    /// all of it sung one way.
    static func direct(sung: Bool = true, open: Float, noise: Float, lever: Double = 1)
        -> [Direction]
    {
        let lines = DirectorLayerTests.layer([(10, 24), (27, 40)])
        let voice = SoundLayers.Layer(
            reader: lines.reader, strength: Data(repeating: 170, count: lines.strength.count),
            present: lines.present)
        var director = Director()
        director.startTrack(nil, seed: 3)
        director.useMap(DirectorLayerTests.map(sung ? SoundLayers(voice: voice) : nil))
        var base = TuningValues()
        base[.sungShape] = lever
        return (0..<Int(32 * fps)).map { frame in
            let seconds = Double(frame) / fps
            var features = LiveFeatures(
                bands: SIMD16(repeating: 0.4), level: 0.5, onsets: .zero, isTapped: true)
            features.vocal.open.band = 0.1
            features.vocal.open.pitchHz = 220
            (features.vocal.open.openness, features.vocal.open.noise) = (open, noise)
            return director.step(
                features: features, occupancy: nil, dt: Float(1 / fps), base: base,
                position: seconds)
        }
    }

    @Test func anOpenVoiceAndANoisyOneDifferAndARestMakesRoom() {
        let open = Self.direct(open: 1, noise: 0)
        let noisy = Self.direct(open: 0, noise: 1)
        func at(_ run: [Direction], _ seconds: Double) -> VoiceManner.Frame {
            run[Int(seconds * Self.fps)].voiceManner
        }
        #expect(at(open, 9).isNone && at(noisy, 9).isNone)
        #expect(at(open, 20).smooth.min() > 0.5 && at(open, 20).noisy == .zero)
        #expect(at(noisy, 13).noisy.min() > 0.2 && at(noisy, 13).smooth.max() < 0.01)
        // The strands of an open note reach further than a noisy one's.
        #expect(open[600].leadPart.length > 1.1 * noisy[600].leadPart.length)
        // No room while it sings, more the longer it rests, and gone again in the next line.
        #expect(at(open, 23).room == 0)
        #expect(at(open, 24.5).room > 0.05 && at(open, 26.8).room > 2 * at(open, 24.5).room)
        #expect(at(open, 31).room < 0.05)
    }

    /// Fails if another instrument in the voice's band does any of it, or the lever at 0 leaves any.
    @Test func musicWithNoVoiceAndTheLeverAtZeroGiveNothing() {
        for run in [
            Self.direct(sung: false, open: 1, noise: 0.5),
            Self.direct(open: 1, noise: 0.5, lever: 0),
        ] {
            #expect(run.allSatisfy { $0.voiceManner.isNone && $0.tempers.gift?.isSung != true })
        }
    }

    /// What was sung goes to the flock as a temper, tight for an open voice and loose for a noisy one.
    @Test func whatWasSungIsCarriedOff() {
        func given(_ open: Float, _ noise: Float) -> [Tempers.Gift] {
            var manner = VoiceManner()
            return (0..<Int(30 * Self.fps)).compactMap { _ in
                manner.step(
                    VoiceManner.Moment(
                        voice: 1, isSinging: true, openness: open, noise: noise, seed: 5),
                    lever: 1, dt: Float(1 / Self.fps))
            }
        }
        let (open, noisy) = (given(1, 0), given(0, 1))
        #expect(open.count > 5 && open.allSatisfy { $0.temper.x > 0.6 && $0.isSung })
        #expect(noisy.count > 2 && noisy.allSatisfy { $0.temper.x < -0.6 })
        #expect(given(0, 0).isEmpty)
    }
}
