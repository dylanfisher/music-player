import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The hue turning with the chords the map holds (`MapChords`, ADR 0641), on hard music at 138 BPM
/// in C whose chord goes from C to F and back every four bars.
@Suite(.largeStack) struct MapChordsTests {
    static let chordSeconds = 16 * SongPlanTests.beat
    static let seconds = 40.0

    /// The pitch classes of the chord at `seconds`: 9 in 12 its triad's, the rest the key's.
    static func classes(_ seconds: Double) -> SIMD16<Float> {
        let root = Int(seconds / chordSeconds) % 2 == 0 ? 0 : 5
        var classes = ColorExpansionTests.classes(tonic: 0, minor: false) / 4
        for note in [0, 4, 7] { classes[(root + note) % 12] += 0.25 }
        return classes / classes.sum()
    }

    /// The frames at Chords Ahead `lever`, with a map as sure of its chords as `confidence` says,
    /// nil for one that holds none.
    static func frames(confidence: Float?, lever: Double = 1) -> [DirectorTests.Frame] {
        var base = TuningValues()
        base[.chordsAhead] = lever
        let map = DirectorPhraseTests.map(duration: seconds + 10) { map in
            let grid = map.beats!
            var deep = DirectorPhraseTests.deep(
                grid: grid, phraseFirstBar: 0, downbeat: 0.9, sections: map.sections)
            guard let confidence else { return deep }
            deep.chordConfidence = confidence
            deep.chroma = Data(
                (0..<grid.count).flatMap { beat -> [UInt8] in
                    let classes = classes(grid.seconds(ofBeat: beat) + 0.01)
                    return (0..<12).map { UInt8(255 * classes[$0] / classes.max()) }
                })
            return deep
        }
        return DirectorTests.run(
            seconds: seconds, base: base, director: Director(seed: 3), map: map
        ) { seconds in
            var features = DirectorTests.hard(seconds)
            features.pitchClasses = classes(seconds)
            return features
        }
    }

    /// The seconds the chord's bend takes after each change past the first 20 s, once the key is
    /// sure, to go half of its way, and the most it moves in a frame, in turns.
    static func turns(_ frames: [DirectorTests.Frame]) -> (halfway: [Double], step: Float) {
        let bends = frames.map(\.direction.color.chordBend)
        var halfway: [Double] = []
        for change in 1..<Int(seconds / chordSeconds) {
            let at = Double(change) * chordSeconds
            guard at > 20, at + chordSeconds < seconds,
                let first = frames.firstIndex(where: { $0.time >= at })
            else { continue }
            let end = first + Int(0.8 * chordSeconds * DirectorTests.fps)
            let middle = (bends[first] + bends[end]) / 2
            let isUp = bends[end] > bends[first]
            let reached = (first..<end).first { (bends[$0] > middle) == isUp } ?? end
            halfway.append(frames[reached].time - at)
        }
        return (halfway, zip(bends, bends.dropFirst()).map { abs($1 - $0) }.max()!)
    }

    @Test func aSureMapTurnsTheHueAsTheChordSoundsAndEasesIt() {
        let (sure, live) = (
            Self.turns(Self.frames(confidence: 1)), Self.turns(Self.frames(confidence: nil))
        )
        #expect(sure.halfway.count > 1 && sure.halfway.allSatisfy { 0...0.4 ~= $0 }, "\(sure)")
        #expect(live.halfway.allSatisfy { $0 > 0.6 }, "\(live)")
        #expect(sure.step < 0.01, "\(sure)")
    }

    @Test func atZeroOrFromAnUnsureMapTheLiveEarHasTheHue() {
        let live = Self.frames(confidence: nil).map(\.direction)
        #expect(Self.frames(confidence: 1, lever: 0).map(\.direction) == live)
        #expect(Self.frames(confidence: 0.1).map(\.direction) == live)
    }
}
