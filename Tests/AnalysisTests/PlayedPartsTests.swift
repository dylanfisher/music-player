import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// The drum hits and the bars' figures the map keeps (`DeepMap.Hits`, `DeepMap.Figures`, ADR 0632),
/// on made audio whose answers are known.
struct PlayedPartsTests {
    static let bpm = 120.0
    static let bar = 4 * 60 / bpm
    static let bars = 16
    /// The bass's and the melody's figures: the steps each note starts and ends at, and its key.
    static let bassNotes: [(steps: Range<Int>, key: Float)] = [
        (0..<4, 38), (4..<8, 45), (12..<16, 41),
    ]
    static let melodyNotes: [(steps: Range<Int>, key: Float)] = [(0..<6, 69), (8..<12, 76)]

    static func seconds(_ bar: Int, _ step: Double) -> Double {
        (Double(bar) + step / 16) * Self.bar
    }

    /// The map of one drum struck at `steps` of every bar.
    static func struck(_ drum: DeepMap.Hits.Drum, _ steps: [Int]) -> SongMap {
        var audio = SongAudio(seconds: Double(bars) * bar)
        for at in (0..<bars).flatMap({ bar in steps.map { seconds(bar, Double($0)) } }) {
            switch drum {
            case .kick: audio.kick(at: at, gain: 0.6)
            case .snare: audio.snare(at: at, gain: 0.5)
            case .tom: audio.tom(at: at, hz: 150, gain: 0.5)
            case .clap: audio.clap(at: at, gain: 0.5)
            case .hat: audio.hat(at: at, gain: 0.3)
            }
        }
        return audio.map
    }

    /// A note of `key` as a sawtooth's first `harmonics`, so it has a pitch to find.
    static func note(
        _ key: Float, harmonics: Int, from start: Double, to end: Double, gain: Double,
        in audio: inout SongAudio
    ) {
        let hz = 440 * pow(2, (Double(key) - 69) / 12)
        for harmonic in 1...harmonics {
            audio.tone(
                hz * Double(harmonic), from: start, to: end, gain: gain / Double(harmonic))
        }
    }

    static let figures: SongMap = {
        var audio = SongAudio(seconds: Double(bars) * bar)
        for index in 0..<bars {
            for step in [0, 4, 8, 12] { audio.kick(at: seconds(index, Double(step)), gain: 0.2) }
            for (steps, key) in bassNotes {
                note(
                    key, harmonics: 12, from: seconds(index, Double(steps.lowerBound)),
                    to: seconds(index, Double(steps.upperBound)), gain: 0.25, in: &audio)
            }
            for (steps, key) in melodyNotes {
                note(
                    key, harmonics: 5, from: seconds(index, Double(steps.lowerBound)),
                    to: seconds(index, Double(steps.upperBound)), gain: 0.2, in: &audio)
            }
        }
        return audio.map
    }()

    /// Every made hit comes back as the drum it is, once, within 8 ms of when it was struck. Fails
    /// if a hit is kept at the hop that told it: a tom's is 100 ms late.
    @Test(arguments: [
        (DeepMap.Hits.Drum.kick, [0, 4, 8, 12]), (.snare, [4, 12]), (.tom, [2, 10]),
        (.clap, [4, 12]), (.hat, [2, 6, 10, 14]),
    ])
    func madeHitsComeBack(drum: DeepMap.Hits.Drum, steps: [Int]) throws {
        let hits = try #require(Self.struck(drum, steps).deep?.hits)
        let made = (1..<Self.bars).flatMap { bar in steps.map { Self.seconds(bar, Double($0)) } }
        let kept = hits.from(Self.bar - 0.05, to: .infinity).filter { $0.drum == drum }
        #expect(kept.count == made.count, "\(drum): \(kept.count) of \(made.count)")
        let away = zip(kept, made).map { Int((($0.seconds - $1) * 1000).rounded()) }
        #expect(away.allSatisfy { abs($0) <= 8 }, "\(drum): \(away) ms")
        #expect(kept.allSatisfy { $0.strength > 0 && (0...1).contains($0.confidence) })
    }

    /// The hits of a span are those struck in it, from its start and up to its end.
    @Test func theHitsOfASpanAreThoseInIt() {
        let hits = DeepMap.Hits(
            [1.5, 0.5, 1, 90, 2].map {
                DeepMap.Hits.Hit(seconds: $0, drum: .snare, strength: 1, confidence: 0.5)
            })
        #expect(hits.from(1, to: 2).map(\.seconds) == [1, 1.5])
        #expect(hits.from(3, to: 1).isEmpty && hits.from(100, to: 200).isEmpty)
        #expect(hits.all.map(\.seconds) == [0.5, 1, 1.5, 2, 90])
    }

    /// The made bass and melody come back in the steps they were played in, to half a semitone,
    /// and the bass's rest is empty. Fails if the pitches are read a step off.
    @Test func aBarsFigureComesBackInItsSteps() throws {
        let deep = try #require(Self.figures.deep)
        let starts = try #require(deep.loops?.starts)
        for (bar, start) in starts.enumerated().dropFirst(3).dropLast(2) {
            let figure = try #require(deep.figure(at: start + 0.01))
            #expect(figure.bass.count == 16 && figure.melody.count == 16)
            for step in 0..<16 {
                // The step of the made bar, whichever beat the bars were found to start on.
                let made = Int((start / Self.bar * 16).rounded()) + step
                // A note's first and last steps hold some of what is beside it.
                func inside(_ notes: [(steps: Range<Int>, key: Float)]) -> Float? {
                    notes.first {
                        $0.steps.dropFirst().dropLast().contains(made % 16)
                    }?.key
                }
                if let key = inside(Self.bassNotes) {
                    let read = figure.bass[step]
                    #expect(read.map { abs($0 - key) <= 0.5 } == true, "bar \(bar): \(figure.bass)")
                }
                if let key = inside(Self.melodyNotes) {
                    let read = figure.melody[step]
                    #expect(
                        read.map { abs($0 - key) <= 0.5 } == true, "bar \(bar): \(figure.melody)")
                }
                if (9...10).contains(made % 16) {
                    #expect(figure.bass[step] == nil, "bar \(bar): \(figure.bass)")
                }
            }
        }
        #expect(deep.figure(at: 1000) == nil)
    }

    /// A step has a pitch where most of its readings are sure and agree, and else none.
    @Test func anUnsureStepIsEmpty() {
        let nan = Float.nan
        #expect(FigureFinder.pitch([40, 40.2, nan, 40.1]) == 40.1)
        #expect(FigureFinder.pitch([40, nan, nan, nan]) == nil)
        #expect(FigureFinder.pitch([40, 47, 52, 59]) == nil)
        #expect(FigureFinder.pitch([]) == nil)
    }

    /// The hits and figures come back from the store's coding, and a map made before they were
    /// kept decodes as one with none. Fails if either key is required.
    @Test func theyComeBackAndAnOlderMapHasNone() throws {
        let kicks = Self.struck(.kick, [0, 4, 8, 12])
        for map in [kicks, Self.figures] {
            let deep = try #require(map.deep)
            let data = try PropertyListEncoder().encode(deep)
            let coded = try PropertyListDecoder().decode(DeepMap.self, from: data)
            #expect(coded == deep && coded.hits != nil && coded.figures != nil)
            var shape =
                try PropertyListSerialization.propertyList(from: data, format: nil)
                as! [String: Any]
            shape["hits"] = nil
            shape["figures"] = nil
            let older = try PropertyListDecoder().decode(
                DeepMap.self,
                from: PropertyListSerialization.data(
                    fromPropertyList: shape, format: .binary, options: 0))
            #expect(older.hits == nil && older.figures == nil && older.figure(at: 4) == nil)
            #expect(older.loops == deep.loops && older.kick == deep.kick)
        }
    }
}
