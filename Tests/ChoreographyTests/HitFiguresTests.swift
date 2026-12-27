import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// What the map's hits say of one another (ADR 0637), on made-up bars of 2 s whose hits are known.
@Suite(.largeStack) struct HitFiguresTests {
    typealias Drum = DeepMap.Hits.Drum
    typealias Hit = DeepMap.Hits.Hit
    static let bar = 2.0

    static func hit(_ bar: Int, _ place: Double, _ drum: Drum, _ strength: Float = 0.8) -> Hit {
        Hit(
            seconds: (Double(bar) + place / 16) * Self.bar, drum: drum, strength: strength,
            confidence: 0.4)
    }

    /// A kick on every beat, a snare on two of them and a hat between, over `bars`.
    static func beat(_ bars: Range<Int>) -> [Hit] {
        bars.flatMap { bar in
            [0, 4, 8, 12].map { hit(bar, $0, .kick) } + [4, 12].map { hit(bar, $0 + 0.5, .snare) }
                + [2, 6, 10, 14].map { hit(bar, $0, .hat) }
        }
    }

    static func loops(_ strength: Double, bars: Int) -> DeepMap.Loops {
        DeepMap.Loops(
            starts: (0..<bars).map { Double($0) * bar }, endSeconds: Double(bars) * bar,
            alike: Data(repeating: UInt8(255 * strength), count: 4 * bars))
    }

    /// The surprise of each of `struck` among `rest`, in a loop of `strength`.
    static func surprises(
        _ struck: [Hit], among rest: [Hit], strength: Double = 0.95, bars: Int = 40
    ) throws -> [Float] {
        let hits = DeepMap.Hits(rest + struck)
        let figures = try #require(HitFigures(hits, loops: loops(strength, bars: bars)))
        return struck.map { hit in
            let near = hits.from(hit.seconds - 0.002, to: hit.seconds + 0.002)
            return figures.surprises[near.firstIndex { $0.drum == hit.drum }!]
        }
    }

    @Test func whatEveryBarHasStandsOutNowhereAndWhatIsNewTheMoreTheLongerTheLoop() throws {
        let beat = Self.beat(0..<40)
        let steady = try #require(
            HitFigures(DeepMap.Hits(beat), loops: Self.loops(0.95, bars: 40)))
        #expect(steady.surprises.count == beat.count)
        #expect(steady.surprises.allSatisfy { $0 == 0 })

        // A tom where nothing is struck, after 4 bars and after 16; and each round it comes back.
        let new = try [4, 16].map { try Self.surprises([Self.hit($0, 7, .tom)], among: beat)[0] }
        #expect(new[0] > 0.2 && new[1] > 2 * new[0] && new[1] < 1, "\(new)")
        let kept = try Self.surprises((16..<20).map { Self.hit($0, 7, .tom) }, among: beat)
        #expect(kept[0] == new[1] && kept[3] < 0.05, "\(kept)")
        // One of every fourth bar belongs, but for its first.
        let fourth = try Self.surprises(
            stride(from: 3, to: 40, by: 4).map { Self.hit($0, 15, .tom) }, among: beat)
        #expect(fourth.dropFirst().allSatisfy { $0 == 0 }, "\(fourth)")
        // With no loop nothing is out of a figure.
        #expect(try Self.surprises([Self.hit(16, 7, .tom)], among: beat, strength: 0.5) == [0])
        #expect(HitFigures(DeepMap.Hits(beat), loops: nil) == nil)
        #expect(HitFigures(nil, loops: Self.loops(0.95, bars: 40)) == nil)
    }

    /// The director over `struck` told live, with the map's `hits`, under `change`.
    static func direct(
        _ struck: [Hit], hits: DeepMap.Hits?, seconds: Double = 48, from start: Double = 0,
        change: (inout TuningValues) -> Void = { _ in }
    ) -> [DirectorTests.Frame] {
        var base = TuningValues()
        change(&base)
        var map = DirectorPhraseTests.map(duration: 80) {
            DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: $0.sections)
        }
        map.deep?.hits = hits
        map.deep?.loops = loops(0.95, bars: 40)
        return DirectorTests.run(
            seconds: seconds, base: base, director: Director(seed: 5), map: map
        ) { time in
            var features = DirectorTests.hard(time)
            features.bands[15] = Float(0.5 + 0.1 * sin(97 * time))
            features.drums = HitsOnTimeTests.tellings(struck, at: time)
            return features
        }
    }

    /// The largest throw of a drum from `seconds` to a fifth of a second on.
    static func thrown(_ frames: [DirectorTests.Frame], at seconds: Double) -> Float {
        frames.filter { $0.time >= seconds && $0.time < seconds + 0.2 }
            .map { abs($0.direction.snareTwist) }.max() ?? 0
    }

    @Test func aHitOutOfItsFigureIsAnsweredLargerAndTheOthersAsBefore() {
        let odd = Self.hit(18, 7, .snare)
        let struck = Self.beat(0..<24) + [odd]
        let map = DeepMap.Hits(struck)
        let off = Self.direct(struck, hits: map) { $0[.hitFigures] = 0 }
        let on = Self.direct(struck, hits: map)
        let (before, now) = (Self.thrown(off, at: odd.seconds), Self.thrown(on, at: odd.seconds))
        #expect(before > 0 && now > 1.15 * before && now <= 1, "\(before) \(now)")
        // Every frame up to it is the old one to the bit.
        let same = off.prefix { $0.time < odd.seconds }.map(\.direction)
        #expect(same == on.prefix(same.count).map(\.direction))
    }

    @Test func withNoHitsInTheMapTheDirectorIsAsBefore() {
        let struck = Self.beat(0..<12) + [Self.hit(10, 7, .snare)]
        let off = Self.direct(struck, hits: nil, seconds: 24) { $0[.hitFigures] = 0 }
        let on = Self.direct(struck, hits: nil, seconds: 24)
        #expect(off.map(\.direction) == on.map(\.direction))
    }
}
