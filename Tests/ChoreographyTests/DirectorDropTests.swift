import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// When a planned drop fires and which drops take the picture over (99v-a), on the hand-built
/// maps of `DirectorPhraseTests`.
@Suite struct DirectorDropTests {
    static let beat = SongPlanTests.beat

    /// A map of 20 s whose largest drop starts at 10 s after a part of `before`, with sure
    /// bars, a deep map with `moments`, or with no bars when `bars` is false.
    static func map(
        before: SongSection.Kind, moments: [DeepMap.Moment] = [], bars: Bool = true
    ) -> SongMap {
        DirectorPhraseTests.map(
            duration: 20,
            [
                SongPlanTests.Part(start: 0, kind: before, intensity: 0.4),
                SongPlanTests.Part(start: 10, kind: .drop, intensity: 0.95, dropRank: 1),
            ]
        ) {
            var deep = DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 0, downbeat: 0.9, moments: moments,
                sections: $0.sections)
            if !bars { deep.bars = nil }
            return deep
        }
    }

    /// The seconds of the first burst and the formation a beat after it, playing `map` from
    /// 8 s to 16 s.
    static func drop(_ map: SongMap) throws -> (seconds: Double, formation: Formation) {
        let fps = 20.0
        var director = DirectorPhraseTests.director(map, at: 8)
        var burst: Double?
        for index in 1...Int(8 * fps) {
            let time = 8 + Double(index) / fps
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                base: TuningValues(), position: time)
            if burst == nil, direction.burst > 0 { burst = time }
            if let burst, time >= burst + beat { break }
        }
        return (try #require(burst), director.looks.look.formation)
    }

    /// A drop whose boundary falls 1.7 s before a sure 2.5 s rest, as Chubrub's does, fires
    /// on the beat where the music comes back, not at the boundary; an unsure rest moves
    /// nothing.
    @Test func aDropFiresWhereTheMusicComesBackAfterItsRest() throws {
        let back = 33 * Self.beat
        func stop(_ confidence: Float) -> DeepMap.Moment {
            DeepMap.Moment(
                kind: .stop, seconds: back - 2.5, endSeconds: back + 0.05, confidence: confidence)
        }
        let sure = try Self.drop(Self.map(before: .main, moments: [stop(0.81)]))
        #expect(abs(sure.seconds - back) <= 2 / 20, "\(sure)")
        let unsure = try Self.drop(Self.map(before: .main, moments: [stop(0.3)]))
        #expect(abs(unsure.seconds - 10) <= 2 / 20, "\(unsure)")
    }

    /// The largest drop takes over after a breakdown on sure bars; after an intro, or with no
    /// bars, it bursts into another look that isn't a takeover.
    @Test func onlyADropSomethingBuiltUpToTakesOver() throws {
        #expect(try Self.drop(Self.map(before: .breakdown)).formation == .takeover)
        for map in [Self.map(before: .intro), Self.map(before: .breakdown, bars: false)] {
            let drop = try Self.drop(map)
            #expect(abs(drop.seconds - 10) <= 2 / 20, "\(drop)")
            #expect(drop.formation != .takeover, "\(drop)")
        }
    }
}
