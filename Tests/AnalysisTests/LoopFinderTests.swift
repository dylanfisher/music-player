import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// How strongly each bar repeats the ones before it and the loop's length (`LoopFinder`, ADR
/// 0627), on generated loops whose answers are known.
struct LoopFinderTests {
    static let bpm = 125.0
    static let bar = 4 * 60 / bpm

    /// A bar's figure in 16ths over a kick on every beat: its snares, its hats, and the notes it
    /// plays, each at a pitch.
    struct Figure {
        var snare: [Int]
        var hat: [Int]
        var notes: [(step: Int, hz: Double)]
    }

    static let offbeats = Figure(
        snare: [4, 12], hat: [2, 6, 10, 14], notes: [(0, 220), (3, 330), (6, 220), (11, 277.2)])
    static let others = [
        offbeats,
        Figure(snare: [3, 9], hat: [0, 1, 5, 13], notes: [(2, 392), (5, 392), (9, 294)]),
        Figure(snare: [7, 14, 15], hat: [4, 8, 9], notes: [(1, 246.9), (7, 370), (13, 493.9)]),
        Figure(
            snare: [1, 6, 10], hat: [3, 7, 11, 15], notes: [(4, 261.6), (8, 349.2), (12, 440)]),
    ]

    /// Audio of a figure a bar.
    static func audio(_ figures: [Figure]) -> SongAudio {
        var audio = SongAudio(seconds: Double(figures.count) * bar)
        for (index, figure) in figures.enumerated() {
            audio.drums(
                bars: index..<index + 1, bpm: bpm, kick: [0, 4, 8, 12], snare: figure.snare,
                hat: figure.hat)
            for note in figure.notes {
                let start = (Double(index) + Double(note.step) / 16) * bar
                audio.tone(note.hz, from: start, to: start + bar / 10, gain: 0.25)
            }
        }
        return audio
    }

    static func loops(_ figures: [Figure]) throws -> DeepMap.Loops {
        try #require(audio(figures).map.deep?.loops)
    }

    /// The strength and the length in the bar of the reading the middle of bar `index` falls in.
    static func reading(_ loops: DeepMap.Loops, bar index: Int) throws -> (Float, Int) {
        let bar = try #require(loops.bar(at: (Double(index) + 0.5) * bar))
        return (loops.strengths[bar], loops.lengths[bar])
    }

    @Test func aOneBarLoopRepeatsEachBar() throws {
        let loops = try Self.loops(Array(repeating: Self.offbeats, count: 24))
        for bar in 4..<20 {
            let (strength, length) = try Self.reading(loops, bar: bar)
            #expect(strength > 0.9 && length == 1, "bar \(bar): \(strength), \(length)")
        }
    }

    /// Four figures in turn repeat after four bars and not after one or two.
    @Test func aFourBarLoopIsFourBarsLong() throws {
        let loops = try Self.loops((0..<32).map { Self.others[$0 % 4] })
        for bar in 8..<28 {
            let (strength, length) = try Self.reading(loops, bar: bar)
            #expect(strength > 0.9 && length == 4, "bar \(bar): \(strength), \(length)")
        }
    }

    /// A one-bar loop that gives way to a two-bar one halfway reads as each on its own side, and
    /// the likeness falls where it changes.
    @Test func aLoopThatChangesHalfwayReadsAsEach() throws {
        let loops = try Self.loops(
            (0..<32).map { $0 < 16 ? Self.offbeats : Self.others[1 + $0 % 2] })
        for bar in 4..<15 {
            let (strength, length) = try Self.reading(loops, bar: bar)
            #expect(strength > 0.9 && length == 1, "bar \(bar): \(strength), \(length)")
        }
        for bar in 21..<29 {
            let (strength, length) = try Self.reading(loops, bar: bar)
            #expect(strength > 0.9 && length == 2, "bar \(bar): \(strength), \(length)")
        }
        #expect(try Self.reading(loops, bar: 17).0 < 0.8)
    }

    /// Bars of their own over the same kick are never a loop.
    @Test func barsThatNeverRepeatAreNoLoop() throws {
        var random = SplitMix64(seed: 0x10_0B)
        func steps(_ count: Int) -> [Int] {
            (0..<count).map { _ in Int.random(in: 0..<16, using: &random) }
        }
        let figures = (0..<32).map { _ in
            Figure(
                snare: steps(4), hat: steps(5),
                notes: steps(5).map {
                    ($0, 200 * pow(2, Double.random(in: 0...1.5, using: &random)))
                })
        }
        let loops = try Self.loops(figures)
        for bar in 4..<28 {
            let (strength, _) = try Self.reading(loops, bar: bar)
            #expect(strength < 0.6, "bar \(bar): \(strength)")
        }
    }

    /// The same loop reads the same alone and in a track that goes on to something else, so two
    /// tracks compare. Fails if the reading is centered on or scaled by the track's own mean.
    @Test func aLoopReadsTheSameInAnyTrack() throws {
        let alone = try Self.loops(Array(repeating: Self.offbeats, count: 32))
        let among = try Self.loops(
            (0..<32).map { $0 < 16 ? Self.offbeats : Self.others[1 + $0 % 3] })
        for bar in 4..<14 {
            let (a, b) = (try Self.reading(alone, bar: bar).0, try Self.reading(among, bar: bar).0)
            #expect(abs(a - b) < 0.02, "bar \(bar): \(a) alone, \(b) among others")
        }
    }

    /// Music with no bars has no reading, not a made-up one; and one comes back from the store's
    /// coding with its strengths found again.
    @Test func withoutBarsThereIsNoReading() throws {
        var pad = SongAudio(seconds: 30)
        pad.pad(from: 0, to: 30, gain: 0.3)
        let still = try #require(pad.map.deep)
        #expect(still.bars == nil && still.loops == nil)
        let deep = try #require(Self.audio(Array(repeating: Self.offbeats, count: 16)).map.deep)
        let coded = try PropertyListDecoder().decode(
            DeepMap.self, from: PropertyListEncoder().encode(deep))
        #expect(coded.loops != nil && coded == deep)
    }
}
