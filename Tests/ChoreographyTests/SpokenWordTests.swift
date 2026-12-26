import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// Spoken word (`SpokenWord`, ADR 0598), on a map with a drop and written labels.
@Suite(.largeStack) struct SpokenWordTests {
    static let fps = 30.0

    /// Words for 3 s of every 4, then a pause.
    static func said(_ seconds: Double) -> Bool { seconds.truncatingRemainder(dividingBy: 4) < 3 }

    static func direct(_ heard: [String: Double], lever: Double) throws -> (
        frames: [Direction], log: [String]
    ) {
        var director = Director()
        director.startTrack(nil, seed: 3)
        director.useMap(try TrackReadingTests.named(TrackReadingTests.plain, heard))
        var base = TuningValues()
        base[.spokenWord] = lever
        let frames = (0..<Int(90 * fps)).map { frame in
            let seconds = Double(frame) / fps
            let level: Float = said(seconds) ? 0.7 : 0.1
            return director.step(
                features: LiveFeatures(
                    bands: SIMD16(repeating: level), level: level, onsets: .zero, isTapped: true),
                occupancy: nil, dt: Float(1 / fps), base: base, position: seconds)
        }
        return (frames, director.log.lines)
    }

    /// The words after a talk's pauses are no surges, and it has one body, larger in a phrase than in
    /// the pause after it. At Spoken Word 0 each is a surge, and there is no such body.
    @Test func aTalkIsOneBodyWithNoDrop() throws {
        let heard = ["speech": 0.85, "music": 0.1]
        let talk = try Self.direct(heard, lever: 1)
        #expect(talk.frames.allSatisfy { $0.burst == 0 && $0.comet == 0 })
        func surges(_ run: (frames: [Direction], log: [String])) -> Int {
            run.log.count { $0.contains("contrast surge") }
        }
        #expect(surges(talk) == 0)
        func body(_ seconds: Double) -> SpokenWord.Frame {
            talk.frames[Int(seconds * Self.fps)].spoken
        }
        #expect(body(42.8).amount > 0.95)
        #expect(body(42.8).height > 1.15 * body(43.9).height, "\(body(42.8)) \(body(43.9))")
        #expect(body(42.8).stir > 3 * body(43.9).stir)
        let music = try Self.direct(heard, lever: 0)
        #expect(surges(music) > 5, "\(surges(music))")
        #expect(music.frames.allSatisfy { $0.spoken == SpokenWord.Frame() })
    }

    /// Singing over music is no talk: every value is as at Spoken Word 0. A talk over music is in
    /// between.
    @Test func musicIsLeftAlone() throws {
        let sung = ["speech": 0.4, "singing": 0.7, "music": 0.8]
        #expect(try Self.direct(sung, lever: 1).frames == Self.direct(sung, lever: 0).frames)
        let over = try TrackReadingTests.named(
            TrackReadingTests.plain, ["speech": 0.85, "music": 0.9])
        #expect(SpokenWord.course(of: over).allSatisfy { (0.2...0.7).contains($0) })
    }
}
