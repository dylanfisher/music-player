import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// Loud parts whose intensity reads quiet (ADR 0555), on hand-built maps with the numbers of the
/// tracks they were noted on.
@Suite(.largeStack) struct FiercePartsTests {
    /// Two minutes of full music with, from 60 to 70 s, `part`.
    static func map(calm: Float, part: SongMap.Frame, whole: SongMap.Frame) -> SongMap {
        let count = SongMap.frameCount(durationSeconds: 120)
        return SongMap(
            durationSeconds: 120,
            frames: (0..<count).map {
                (60..<70).contains(Double($0) / SongMap.framesPerSecond) ? part : whole
            },
            beats: BeatGrid(firstSeconds: 0, beatSeconds: 0.5, count: 240, confidence: 0.8),
            sections: [
                SongSection(
                    startSeconds: 0, endSeconds: 120, kind: .main, intensity: 0.9, rise: 0,
                    dropRank: nil, arrivalRank: nil)
            ],
            character: SongCharacter(calm: calm, hardness: 0.6, drops: 0, pace: 0.7))
    }

    static let whole = SongMap.Frame(intensity: 0.95, level: 0.95, low: 0.88, onsetRate: 6)
    /// "Tension"'s drum solo, "Can't Buy Love"'s guitar, and music that really is quiet.
    static let solo = SongMap.Frame(intensity: 0.28, level: 0.84, low: 0.36, onsetRate: 5.6)
    static let guitar = SongMap.Frame(intensity: 0.2, level: 0.91, low: 0.75, onsetRate: 2)
    static let rest = SongMap.Frame(intensity: 0.2, level: 0.7, low: 0.4, onsetRate: 2)

    @Test func onlyWhatIsLoudIsFierce() {
        func lift(_ part: SongMap.Frame, calm: Float = 0.02) -> Float {
            FierceParts(map: Self.map(calm: calm, part: part, whole: Self.whole))
                .lift(at: 65, lever: 1)
        }
        #expect(lift(Self.solo) > 0.4, "\(lift(Self.solo))")
        #expect(lift(Self.guitar) > 0.5, "\(lift(Self.guitar))")
        #expect(lift(Self.rest) < 0.05)
        #expect(lift(Self.guitar, calm: 0.58) == 0)
    }

    /// The director is as intense in the solo as its loudness says, and at 0 as it was.
    @Test func theDirectorPlaysASoloAsIntense() {
        func seen(_ lever: Double) -> Float {
            let map = Self.map(calm: 0.02, part: Self.solo, whole: Self.whole)
            var base = TuningValues()
            base[.fierceParts] = lever
            var director = Director()
            director.startTrack(nil, seed: 3)
            director.useMap(map)
            for index in 50 * 60..<67 * 60 {
                let seconds = Double(index) / 60
                let frame = map.frame(at: seconds)
                let hits = index % (frame.low < 0.5 ? 11 : 10) == 0
                _ = director.step(
                    features: LiveFeatures(
                        bands: SIMD16(repeating: frame.low), level: frame.level,
                        onsets: hits ? SIMD3(0, 1, 0) : .zero, isTapped: true),
                    occupancy: nil, dt: 1 / 60, base: base, position: seconds)
            }
            return director.intensity.value
        }
        let (off, on) = (seen(0), seen(1))
        #expect(on >= 0.5 && on > off + 0.15, "\(off) to \(on)")
    }
}
