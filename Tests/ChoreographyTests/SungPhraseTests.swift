import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A voice's lines (`SungPhrase`, ADR 0599), through the director, on a
/// map whose voice layer has two lines a second apart.
@Suite(.largeStack) struct SungPhraseTests {
    static let fps = 30.0

    static func direct(sung: Bool, figure: Double) -> [Direction] {
        let lines = DirectorLayerTests.layer([(10, 24), (25, 40)])
        let voice = SoundLayers.Layer(
            reader: lines.reader, strength: Data(repeating: 170, count: lines.strength.count),
            present: lines.present)
        var director = Director()
        director.startTrack(nil, seed: 3)
        director.useMap(DirectorLayerTests.map(sung ? SoundLayers(voice: voice) : nil))
        var base = TuningValues()
        base[.voiceFigure] = figure
        return (0..<Int(42 * fps)).map { frame in
            let seconds = Double(frame) / fps
            var features = LiveFeatures(
                bands: SIMD16(repeating: 0.4), level: 0.5, onsets: .zero, isTapped: true)
            // The detector doubts it, and the band under the voice goes on in the gap.
            features.vocal.open.band = 0.1
            features.vocal.open.pitchHz = seconds.truncatingRemainder(dividingBy: 4) < 2 ? 220 : 330
            return director.step(
                features: features, occupancy: nil, dt: Float(1 / fps), base: base,
                position: seconds)
        }
    }

    /// In a line the voice has the part that reaches out, higher on the higher note; before the next
    /// the part has let go.
    @Test func aVoiceReachesOutAndComesHomeBetweenItsLines() {
        let run = Self.direct(sung: true, figure: 1)
        func at(_ seconds: Double) -> Direction { run[Int(seconds * Self.fps)] }
        #expect(at(9).leadPart.hold == 0 && at(9).voiceLead == 0)
        #expect(at(18).leadPart.hold > 0.2 && at(18).voiceLead > 0.1, "\(at(18).leadPart)")
        #expect(at(19).leadPart.lifts[0] > at(17.9).leadPart.lifts[0] + 0.2)
        #expect(at(24.9).leadPart.hold < 0.2 * at(23.5).leadPart.hold, "\(at(24.9).leadPart)")
    }

    /// With no voice in the map, and at Voice figure 0, there is no such part or dimming.
    @Test func anInstrumentalStretchHasNone() {
        for run in [Self.direct(sung: false, figure: 1), Self.direct(sung: true, figure: 0)] {
            #expect(run.allSatisfy { $0.leadPart.hold == 0 && $0.voiceLead == 0 })
        }
    }
}
