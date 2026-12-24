import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The drops found in the map's intensity where its sections name none (ADR 0541), on hand-built
/// maps: a short stop with a full return, and a track made of swells.
@Suite(.largeStack) struct FoundDropsTests {
    /// A map of `duration` seconds at the intensity and strength `curve` gives, in one main part.
    static func map(duration: Double, calm: Float = 0.1, _ curve: (Double) -> Float) -> SongMap {
        let frames = (0..<SongMap.frameCount(durationSeconds: duration)).map { index in
            let x = curve(Double(index) / SongMap.framesPerSecond)
            return SongMap.Frame(intensity: x, level: 0.3 + 0.6 * x, low: 0.8 * x, onsetRate: 8 * x)
        }
        return SongMap(
            durationSeconds: duration, frames: frames,
            beats: BeatGrid(
                firstSeconds: 0, beatSeconds: 0.5, count: Int(duration * 2), confidence: 0.8),
            sections: [
                SongSection(
                    startSeconds: 0, endSeconds: duration, kind: .main, intensity: 0.8, rise: 0,
                    dropRank: nil, arrivalRank: nil)
            ],
            character: SongCharacter(calm: calm, hardness: 0.6, drops: 0, pace: 0.7))
    }

    /// Full music that stops for 2.5 s at 60 s.
    static func stopping(calm: Float = 0.1) -> SongMap {
        map(duration: 120, calm: calm) { (60..<62.5).contains($0) ? 0.1 : 0.95 }
    }

    /// Ten swells, each from nothing to a height at 10 s of every 12.
    static let swelling = map(duration: 120) { seconds in
        let at = seconds.truncatingRemainder(dividingBy: 12)
        return at < 7 ? 0.02 : at < 10 ? Float(at - 7) / 3 : at < 11 ? 0.7 : 0.1
    }

    static func plan(_ map: SongMap, finds: Bool = true) -> SongPlan {
        SongPlan(map: map, families: [], phraseBeats: 16, findsDrops: finds)
    }

    @Test func aStopWithAFullReturnIsADrop() throws {
        let events = Self.plan(Self.stopping()).events
        #expect(events.count == 1)
        let drop = try #require(events.first)
        #expect(drop.isDrop && drop.found == .stop)
        #expect(abs(drop.seconds - 62.5) <= 0.5)
        #expect(Self.plan(Self.stopping(), finds: false).events.isEmpty)
        // Music that never stops has none, and calm music a swell with no burst (rule 6).
        #expect(Self.plan(Self.map(duration: 120) { _ in 0.9 }).events.isEmpty)
        #expect(Self.plan(Self.stopping(calm: 0.8)).events.allSatisfy { !$0.isDrop })
    }

    /// Two bars of thinner drums fall as far in the intensity as a stop does, but not in the level
    /// or the low bands, as on Roswell Return's C0001: no drop.
    @Test func thinnerDrumsAreNoStop() {
        let full = Self.stopping()
        let frames = (0..<full.frameCount).map { index in
            let seconds = Double(index) / SongMap.framesPerSecond
            let isThin = (60..<62.5).contains(seconds)
            return SongMap.Frame(
                intensity: isThin ? 0.1 : 0.95, level: isThin ? 0.76 : 0.82,
                low: isThin ? 0.53 : 0.66, onsetRate: isThin ? 1 : 7)
        }
        let thin = SongMap(
            durationSeconds: 120, frames: frames, beats: full.beats, sections: full.sections,
            character: full.character)
        #expect(Self.plan(thin).events.isEmpty)
    }

    @Test func eachSwellIsADropAtItsHeight() {
        let events = Self.plan(Self.swelling).events
        #expect(events.count == 10)
        for (index, event) in events.enumerated() {
            #expect(event.found == .swell)
            #expect(abs(event.seconds - Double(index * 12 + 10)) <= 1.5)
            #expect(event.from.map { $0 < event.seconds - 1 } == true)
        }
        #expect(events.filter { $0.size == 1 }.count == 1)
    }

    /// One shape lives through several swells: the look changes on few of them, and never
    /// between.
    @Test func aLookLivesThroughSwells() {
        let long = Self.map(duration: 360) { seconds in
            let at = seconds.truncatingRemainder(dividingBy: 12)
            return at < 7 ? 0.02 : at < 10 ? Float(at - 7) / 3 : at < 11 ? 0.7 : 0.1
        }
        let swells = Self.plan(long).events.map(\.seconds)
        for seed in UInt32(1)...3 {
            var director = Director()
            director.startTrack(nil, seed: seed)
            director.useMap(long)
            var changes: [Double] = []
            for index in 0..<360 * 60 {
                let seconds = Double(index) / 60
                let frame = long.frame(at: seconds)
                let before = director.looks.look.formation
                _ = director.step(
                    features: LiveFeatures(
                        bands: SIMD16(repeating: 0.7 * frame.level), level: frame.level,
                        onsets: .zero, isTapped: true), occupancy: nil, dt: 1 / 60,
                    base: TuningValues(), position: seconds)
                if director.looks.look.formation != before { changes.append(seconds) }
            }
            let after = changes.filter { $0 > swells[0] }
            #expect((2...8).contains(after.count), "\(after)")
            #expect(after.allSatisfy { at in swells.contains { at >= $0 - 0.1 && at < $0 + 6 } })
        }
    }

    @Test func theDirectorBurstsOnEachUnlessSwitchedOff() {
        func bursts(_ map: SongMap, _ isOn: Bool, _ span: Range<Int>) -> [Double] {
            var base = TuningValues()
            base[.missedDrops] = isOn ? 1 : 0
            var director = Director()
            director.startTrack(nil, seed: 5)
            director.useMap(map)
            return (span.lowerBound * 60..<span.upperBound * 60).compactMap { index in
                let seconds = Double(index) / 60
                let frame = map.frame(at: seconds)
                let features = LiveFeatures(
                    bands: SIMD16(repeating: 0.7 * frame.level), level: frame.level,
                    onsets: .zero, isTapped: true)
                let step = director.step(
                    features: features, occupancy: nil, dt: 1 / 60, base: base, position: seconds)
                return step.burst > 0.5 ? seconds : nil
            }
        }
        #expect(bursts(Self.stopping(), true, 55..<65).contains { abs($0 - 62.5) < 0.6 })
        #expect(!bursts(Self.stopping(), false, 55..<65).contains { abs($0 - 62.5) < 0.6 })
        #expect(bursts(Self.swelling, true, 0..<37).count == 3)
    }
}
