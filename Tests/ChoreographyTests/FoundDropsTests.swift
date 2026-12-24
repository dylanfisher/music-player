import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The drops found in the map's intensity where its sections name none (ADR 0541), on hand-built
/// maps: a short stop with a full return, and a track made of swells.
@Suite(.largeStack) struct FoundDropsTests {
    /// A map of `duration` seconds at the intensity and strength `curve` gives, in one main part.
    static func map(
        duration: Double, calm: Float = 0.1, pace: Float = 0.7, _ curve: (Double) -> Float
    ) -> SongMap {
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
            character: SongCharacter(calm: calm, hardness: 0.6, drops: 0, pace: pace))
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

    /// Ordinary music with three swells far apart, each built up to over 8 s and held 6.
    static let withLoneSwells = map(duration: 420) { seconds in
        for top in loneTops where (top - 8..<top + 6).contains(seconds) {
            return 0.45 + 0.55 * Float(min((seconds - top + 8) / 8, 1))
        }
        return 0.45
    }
    static let loneTops = [100.0, 220, 340]

    static func plan(_ map: SongMap, finds: Bool = true, seed: UInt32 = 1) -> SongPlan {
        SongPlan(map: map, families: [], phraseBeats: 16, seed: seed, findsDrops: finds)
    }

    /// A few big swells in ordinary music act by chance, at their height, smaller than a drop and
    /// taking nothing over; and one so near the map's own drop doesn't.
    @Test func aLoneSwellMayAct() {
        let plans = (UInt32(1)...24).map { Self.plan(Self.withLoneSwells, seed: $0).events }
        let all = plans.flatMap { $0 }
        #expect((24..<72).contains(all.count), "\(all.count)")
        for event in all {
            #expect(event.found == .swell && event.isDrop && event.swelling < 0.3)
            #expect(event.size < 0.75 && !event.takesOver)
            #expect(Self.loneTops.contains { abs($0 - event.seconds) <= 2 })
        }
        let found = FoundDrops(map: Self.withLoneSwells)
        let beside = found.swells(found.rises(), beside: [102])
        #expect(beside.allSatisfy { $0.likely == 0 || $0.seconds > 110 })
        #expect(beside.contains { $0.likely > 0 })
        let every = FoundDrops(map: Self.swelling)
        let rest = every.swells(every.rises(), beside: [34])
        #expect(rest.count == 9 && rest.allSatisfy { abs($0.seconds - 34) > 4 })
    }

    /// Onsets that come and go at one level, as on spectrums, are no swells, and a track that rises
    /// all the time makes less of each.
    @Test func whatRisesAllTheTimeCountsForLess() {
        func rising(every period: Double) -> SongMap {
            Self.map(duration: 420) { seconds in
                let at = seconds.truncatingRemainder(dividingBy: period)
                return at < period - 14 ? 0.45 : 0.45 + 0.55 * Float(min((at - period + 14) / 8, 1))
            }
        }
        func likely(_ map: SongMap) -> Float {
            let found = FoundDrops(map: map)
            return found.swells(found.rises(), beside: []).map(\.likely).max() ?? 0
        }
        #expect(likely(rising(every: 140)) > 2 * likely(rising(every: 24)))
        let busy = rising(every: 24)
        let level = SongMap(
            durationSeconds: 420,
            frames: (0..<busy.frameCount).map {
                var frame = busy.frame($0)
                (frame.level, frame.low) = (0.9, 0.8)
                return frame
            }, beats: busy.beats, sections: busy.sections, character: busy.character)
        #expect(likely(level) == 0)
    }

    /// The less the music round them swells, the fewer swells a look lives through, and the sooner
    /// it is free after one.
    @Test func aLookLivesLongerWhereTheMusicSwells() {
        func lives(_ swelling: Float) -> (swells: Int, beats: Int) {
            var (acts, random) = (DropActs(), SeededRandom(seed: 3))
            _ = acts.keepsThroughSwell(at: 0, swelling: swelling, random: &random)
            let beats = (0..<200).first { !acts.staysThroughSwells(at: $0) }!
            var swells = 1
            while acts.keepsThroughSwell(at: 0, swelling: swelling, random: &random) { swells += 1 }
            return (swells, beats)
        }
        let (all, some, none) = (lives(1), lives(0.5), lives(0))
        #expect(all.swells > some.swells && some.swells > none.swells && none.swells >= 1)
        #expect(all.beats == 96 && some.beats < all.beats && none.beats < some.beats)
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

    /// On a gentle track made of swells every one is still answered, but a few alone burst, well
    /// apart; on a driving one with the same swells, each does.
    @Test func aGentleTracksSwellsSeldomBurst() {
        func events(calm: Float, pace: Float, seed: UInt32) -> [SongPlan.Event] {
            Self.plan(
                Self.map(duration: 600, calm: calm, pace: pace) { seconds in
                    let at = seconds.truncatingRemainder(dividingBy: 20)
                    return at < 13 ? 0.02 : at < 17 ? Float(at - 13) / 4 : at < 18 ? 0.7 : 0.1
                }, seed: seed
            ).events
        }
        #expect(events(calm: 0.37, pace: 0.31, seed: 1).filter(\.isDrop).count >= 28)
        for seed in UInt32(1)...8 {
            let gentle = events(calm: 0.58, pace: 0.17, seed: seed)
            let bursts = gentle.filter(\.isDrop).map(\.seconds)
            #expect(gentle.count >= 28 && (1...8).contains(bursts.count), "\(bursts)")
            #expect(zip(bursts, bursts.dropFirst()).allSatisfy { $1 - $0 >= 70 }, "\(bursts)")
        }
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
