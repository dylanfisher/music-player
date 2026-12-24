import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The cycle of a track with no beat, and how answers lean toward its turn (ADR 0545), on
/// hand-built maps.
@Suite(.largeStack) struct SongCycleTests {
    static let bar = 3.4

    /// Swells at `tops`, each rising over 2.5 s to a step and gone 2 s on, with no beat.
    static func map(duration: Double, tops: [Double]) -> SongMap {
        let frames = (0..<SongMap.frameCount(durationSeconds: duration)).map { index in
            let seconds = Double(index) / SongMap.framesPerSecond
            let x: Float =
                tops.map { top in
                    seconds >= top && seconds < top + 2
                        ? 0.95 : seconds > top - 2.5 && seconds < top ? 0.15 : 0.02
                }.max() ?? 0.02
            return SongMap.Frame(intensity: x, level: 0.2 + 0.7 * x, low: 0.8 * x, onsetRate: 4 * x)
        }
        return SongMap(
            durationSeconds: duration, frames: frames, beats: nil,
            sections: [
                SongSection(
                    startSeconds: 0, endSeconds: duration, kind: .main, intensity: 0.5, rise: 0,
                    dropRank: nil, arrivalRank: nil)
            ],
            character: SongCharacter(calm: 0.1, hardness: 0.6, drops: 0, pace: 0.6))
    }

    /// Forty cycles whose bar drifts a little: a swell on most turns, and now and then one two
    /// bars after, or none.
    static let turns = (1...40).map { Double($0) * 4 * bar + 0.6 * sin(Double($0) / 9) }
    static let repeating = map(
        duration: 41 * 4 * bar,
        tops: turns.enumerated().flatMap { index, at -> [Double] in
            index % 7 == 3 ? [] : index % 3 == 1 ? [at, at + 2 * bar] : [at]
        })

    @Test func aSteadyFigureIsFoundWithItsTurn() throws {
        let cycle = try #require(SongCycle.find(in: Self.repeating))
        #expect(abs(cycle.barSeconds - Self.bar) < 0.03)
        #expect(cycle.sure > 0.8)
        #expect(cycle.stretch.upperBound - cycle.stretch.lowerBound > 400)
        for at in Self.turns where cycle.stretch.contains(at) {
            #expect(try #require(cycle.place(at: at)).isTurn, "\(at)")
        }
    }

    @Test func swellsAtNoSteadyTimesHaveNone() {
        for seed in UInt32(1)...6 {
            var random = SeededRandom(seed: seed)
            var tops: [Double] = [10]
            while tops.last! < 520 { tops.append(tops.last! + 5 + Double(random.next()) * 14) }
            #expect(SongCycle.find(in: Self.map(duration: 540, tops: tops)) == nil, "\(seed)")
        }
        // A track with a beat keeps its own phrases.
        #expect(FoundDropsTests.plan(FoundDropsTests.swelling).cycle == nil)
    }

    /// The mean burst on a turn's swells and on the others', and how many turns of none began.
    static func bursts(_ lever: Double, seed: UInt32) -> (on: Float, off: Float, waited: Float) {
        var base = TuningValues()
        base[.turnHold] = lever
        var director = Director()
        director.startTrack(nil, seed: seed)
        let map = repeating
        director.useMap(map)
        let cycle = SongCycle.find(in: map)!
        var (on, off, waited): ([Float], [Float], Float) = ([], [], 0)
        for index in 0..<Int(map.durationSeconds * 30) {
            let seconds = Double(index) / 30
            let frame = map.frame(at: seconds)
            let step = director.step(
                features: LiveFeatures(
                    bands: SIMD16(repeating: 0.7 * frame.level), level: frame.level,
                    onsets: .zero, isTapped: true), occupancy: nil, dt: 1 / 30, base: base,
                position: seconds)
            waited = max(waited, step.turnWait)
            guard step.burst > 0, let place = cycle.place(at: seconds) else { continue }
            if place.isTurn { on.append(step.burst) } else { off.append(step.burst) }
        }
        func mean(_ sizes: [Float]) -> Float { sizes.reduce(0, +) / Float(max(sizes.count, 1)) }
        return (mean(on), mean(off), waited)
    }

    @Test func bigAnswersLeanTowardTheTurn() {
        let without = Self.bursts(0, seed: 3)
        let with = Self.bursts(1, seed: 3)
        print("turn hold: off \(without), on \(with)")
        #expect(with.off < 0.85 * without.off)
        #expect(with.on > without.on)
        // A lean and no ban: some off the turn still answer.
        #expect(with.off > 0.4 * without.off)
        #expect(with.waited > 0.2)
        #expect(without.waited == 0)
    }
}
