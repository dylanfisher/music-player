import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// Toms and claps (ADR 0475), on generated drums.
@Suite struct TomClapTrackerTests {
    /// The readings of `audio` that hold a hit `hit` gives, with the seconds of each hop's end.
    static func heard(_ audio: SongAudio, _ hit: (DrumReading) -> Float) -> [(
        seconds: Double, DrumReading
    )] {
        DrumTrackerTests.readings(audio.samples).filter { hit($0.1) > 0 }
    }

    /// A fill of three toms stepping down, 200, 150 and 110 Hz, 0.15 s apart: three toms, each
    /// lower than the last, each a step down from it.
    @Test func threeDescendingTomsAreThreeFallingToms() {
        var audio = SongAudio(seconds: 2.5)
        let times = [1.0, 1.15, 1.3]
        for (at, hz) in zip(times, [200.0, 150, 110]) { audio.tom(at: at, hz: hz, gain: 0.5) }
        let toms = Self.heard(audio) { $0.tom }
        #expect(toms.count == 3, "\(toms.map { ($0.seconds, $0.1.tomPitchHz) })")
        guard toms.count == 3 else { return }
        for (tom, at) in zip(toms, times) { #expect((0...0.3).contains(tom.seconds - at)) }
        let pitches = toms.map(\.1.tomPitchHz)
        #expect(pitches[0] > pitches[1] && pitches[1] > pitches[2], "\(pitches)")
        #expect(abs(pitches[0] - 200) < 25 && abs(pitches[2] - 110) < 25, "\(pitches)")
        #expect(toms[0].1.tomStep == 0 && toms[1].1.tomStep < -2 && toms[2].1.tomStep < -2)
    }

    /// The groove's kicks, snares and hats over a held bass are no toms and no claps.
    @Test func aKickAndASnareAreNoTomsNorClaps() {
        let readings = DrumTrackerTests.grooveReadings
        let toms = readings.filter { $0.1.tom > 0 }.count
        let claps = readings.filter { $0.1.clap > 0 }.count
        #expect(toms == 0 && claps == 0, "\(toms) toms and \(claps) claps in 32 s")
    }

    /// Two claps, three flams of noise 10 ms apart, and two snares: each clap is heard as one
    /// within 40 ms, and neither snare is.
    @Test func aClapIsAClapAndASnareIsNot() {
        var audio = SongAudio(seconds: 5)
        let claps = [1.0, 2.0]
        let snares = [3.0, 4.0]
        for at in claps { audio.clap(at: at, gain: 0.6) }
        for at in snares { audio.snare(at: at, gain: 0.4) }
        let heard = Self.heard(audio) { $0.clap }.map(\.seconds)
        #expect(heard.count == 2, "\(heard)")
        for at in claps { #expect(heard.contains { (0...0.04).contains($0 - at) }, "\(heard)") }
        #expect(heard.allSatisfy { $0 < 2.5 }, "\(heard)")
    }
}
