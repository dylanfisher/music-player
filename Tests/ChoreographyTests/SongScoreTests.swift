import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The score (99v0e, ADR 0312): each section's look from its own stream, on hand-built maps.
@Suite(.largeStack) struct SongScoreTests {
    typealias Part = SongPlanTests.Part
    static let fps = SongPlanTests.fps

    /// Twenty seconds of hard music in three sections, with no drop.
    static let sections = SongPlanTests.map(
        duration: 20,
        [
            Part(start: 0, kind: .main, intensity: 0.8),
            Part(start: 6, kind: .main, intensity: 0.6),
            Part(start: 12, kind: .main, intensity: 0.9),
        ])

    /// The director `seed` names, on `map` from the start, stepped over the hard source up to
    /// (not including) `seconds`.
    static func played(_ map: SongMap, seed: UInt32, to seconds: Double) -> Director {
        var director = Director()
        director.startTrack(nil, seed: seed)
        director.useMap(map)
        for index in 0..<Int(seconds * fps) { step(&director, at: Double(index) / fps) }
        return director
    }

    static func step(_ director: inout Director, at time: Double) {
        _ = director.step(
            features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
            base: TuningValues(), position: time)
    }

    /// A section's look comes from its own stream: two directors alike but for the draws
    /// they have made before the section at 6 s change to the same look there, on each of
    /// three seeds. Fails if `changeSectionLook` draws from the director's stream (`stream:`
    /// left out of its `changeLook`).
    @Test func aSectionsLookIsDrawnFromItsOwnStream() {
        for seed in 1...3 as ClosedRange<UInt32> {
            var played = Self.played(Self.sections, seed: seed, to: 5.9)
            let changes = played.looks.changes
            var drawn = played
            drawn.random = SeededRandom(seed: seed &+ 1000)
            var frame = Int(5.9 * Self.fps)
            while played.looks.changes == changes, frame < Int(6.5 * Self.fps) {
                Self.step(&played, at: Double(frame) / Self.fps)
                Self.step(&drawn, at: Double(frame) / Self.fps)
                frame += 1
            }
            #expect(played.looks.changes == changes + 1, "seed \(seed): a section look")
            #expect(played.looks.look == drawn.looks.look, "seed \(seed)")
            #expect(
                played.log.lines.last { $0.contains("look: ") }?.contains("section") == true,
                "\(played.log.lines.suffix(6))")
        }
    }
}
