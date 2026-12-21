import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The snare's barrage of comets at a swell's peak (ADR 0501): which parts are peaks, how many
/// draw a barrage, a comet on every snare for the drawn bars each on its own way, nothing
/// outside one, and nothing at Snare Barrage 0.
@Suite(.largeStack) struct SnareBarrageTests {
    static let dt: Float = 1.0 / 60
    /// A beat a little under the snares' half second apart, so no snare lands on a barrage's
    /// last instant.
    static let beat: Float = 0.48

    /// Sections of 30 s each of `intensities`.
    static func sections(_ intensities: [Float]) -> [SongSection] {
        intensities.indices.map { index in
            SongSection(
                startSeconds: Double(index) * 30, endSeconds: Double(index + 1) * 30,
                kind: .main, intensity: intensities[index], rise: 0)
        }
    }

    /// Twelve sections, four of them peaks: 2, 5, 8 and 10.
    static let track = sections([0.2, 0.4, 0.9, 0.5, 0.6, 0.95, 0.3, 0.7, 0.92, 0.5, 0.88, 0.4])

    /// A snare every half second, 30 frames, from `from` on, reported once in the frame it
    /// starts.
    static func drums(_ seconds: Double, from: Double = 0) -> DrumReading {
        let frame = Int(((seconds - from) * 60).rounded())
        guard frame >= 0, frame % 30 == 0 else { return .none }
        var reading = DrumReading.none
        (reading.snare, reading.snareConfidence) = (0.8, 0.5)
        return reading
    }

    /// The first seed from 1 that draws a barrage on section `section` of `sections`.
    static func seed(drawing section: Int, of sections: [SongSection]) -> UInt32 {
        (1...UInt32(500)).first {
            SnareBarrage.draw(sections, seed: $0, lever: 1)[section] != nil
        }!
    }

    /// A peak is in the top quarter of the track's range of sections and above the section
    /// before; a part as high but below its neighbor before, or the first, isn't.
    @Test func peaksAreTheTopOfTheRangeRisenInto() {
        #expect(SnareBarrage.peaks(Self.track) == [2, 5, 8, 10])
        #expect(SnareBarrage.peaks(Self.sections([0.9, 0.2, 0.95, 0.94])) == [2])
        #expect(SnareBarrage.peaks(Self.sections([0.5, 0.5])) == [])
    }

    /// Over many seeds about half the peaks draw a barrage, at most two a track, of 2 to 8
    /// bars; a track all peaks draws more; Snare Barrage 0 draws none.
    @Test func aboutHalfThePeaksDrawAtMostTwo() {
        var (count, lengths) = (0, Set<Int>())
        for seed in UInt32(1)...400 {
            let drawn = SnareBarrage.draw(Self.track, seed: seed, lever: 1)
            #expect(drawn.count <= 2 && Set(drawn.keys).isSubset(of: [2, 5, 8, 10]))
            count += drawn.count
            lengths.formUnion(drawn.values)
            #expect(SnareBarrage.draw(Self.track, seed: seed, lever: 0).isEmpty)
        }
        let share = Float(count) / (400 * 4)
        #expect(share > 0.3 && share < 0.55, "\(share)")
        #expect(lengths == Set(SnareBarrage.bars))
        let climax = Self.sections([0.1, 0.9, 0.5, 0.95, 0.6, 0.97, 0.6, 0.99, 0.6, 0.98])
        #expect(
            (UInt32(1)...400).contains {
                SnareBarrage.draw(climax, seed: $0, lever: 1).count > 2
            })
    }

    /// In a drawn peak, from its first snare, every snare throws a comet for the drawn bars,
    /// easing in over the first two to the top size, each on its own way; none before the
    /// peak nor after the bars, and the marker eases.
    @Test func aBarrageThrowsACometOnEverySnareForItsBars() {
        let seed = Self.seed(drawing: 5, of: Self.track)
        let bars = SnareBarrage.draw(Self.track, seed: seed, lever: 1)[5]!
        var barrage = SnareBarrage()
        // The snares start 10 s before the peak, which begins at 150 s.
        let first = 150.0
        let end = first + Double(Float(bars * Director.barBeats) * Self.beat)
        var (comets, ways, aims) = ([Float](), [SIMD3<Float>](), [SIMD3<Float>]())
        var (snares, lastShare) = (0, Float(0))
        for index in Int(140 * 60)..<Int(185 * 60) {
            let seconds = Double(index) / 60
            let drums = Self.drums(seconds, from: 140)
            barrage.step(
                drums: drums, sections: Self.track, section: seconds < 150 ? 4 : 5, seed: seed,
                lever: 1, beat: Self.beat, dt: Self.dt)
            if drums.snare > 0, seconds >= first, seconds < end { snares += 1 }
            #expect(abs(barrage.frame.share - lastShare) < 0.05)
            lastShare = barrage.frame.share
            guard barrage.comet > 0 else {
                #expect(barrage.frame.path == nil)
                continue
            }
            #expect(seconds >= first && seconds < end && drums.snare > 0, "\(seconds)")
            comets.append(barrage.comet)
            ways.append(barrage.frame.way)
            aims.append(barrage.frame.aim)
        }
        #expect(comets.count == snares && snares > 2 * bars)
        let top = SnareBarrage.size
        #expect(Array(comets.prefix(3)) == [0.55 * top, 0.8 * top, top])
        #expect(comets.dropFirst(2).allSatisfy { $0 == top })
        for (last, next) in zip(ways, ways.dropFirst()) {
            #expect((last * next).sum() <= SnareBarrage.unlike + 1e-5)
        }
        #expect(ways.allSatisfy { abs((($0 * $0).sum()).squareRoot() - 1) < 1e-4 })
        #expect(Set(aims.map { "\($0)" }).count == aims.count)
        #expect(!barrage.isRunning && barrage.frame.share < 0.01)
    }

    /// A barrage ends with its part, before its bars, and the part draws none again.
    @Test func aBarrageEndsWithItsPart() {
        let seed = Self.seed(drawing: 5, of: Self.track)
        var barrage = SnareBarrage()
        var last: Double = 0
        for index in Int(150 * 60)..<Int(160 * 60) {
            let seconds = Double(index) / 60
            barrage.step(
                drums: Self.drums(seconds), sections: Self.track,
                section: seconds < 151 || seconds >= 155 ? 5 : 6, seed: seed, lever: 1,
                beat: Self.beat, dt: Self.dt)
            if barrage.comet > 0 { last = seconds }
        }
        #expect(last > 150 && last < 151, "\(last)")
    }

    /// Outside a drawn peak, with no map, and at Snare Barrage 0 every snare throws nothing:
    /// the director's comets keep their cadence.
    @Test func outsideABarrageNoSnareThrowsAComet() {
        let seed = Self.seed(drawing: 5, of: Self.track)
        let drawn = SnareBarrage.draw(Self.track, seed: seed, lever: 1)
        let undrawn = Self.track.indices.filter { drawn[$0] == nil }
        let cases: [(sections: [SongSection]?, section: Int?, lever: Float)] =
            undrawn.map { (Self.track, $0, 1) } + [(nil, nil, 1), (Self.track, 5, 0)]
        for (sections, section, lever) in cases {
            var barrage = SnareBarrage()
            for index in 0..<(20 * 60) {
                barrage.step(
                    drums: Self.drums(Double(index) / 60), sections: sections, section: section,
                    seed: seed, lever: lever, beat: Self.beat, dt: Self.dt)
                #expect(barrage.comet == 0 && barrage.frame == SnareBarrage.Frame())
                if barrage.comet > 0 { return }
            }
        }
    }

    /// Through the director with a map: in a drawn peak the snares throw comets on their own
    /// paths and the snare leads the budget of answers; before it none, and at Snare Barrage 0
    /// none at all.
    @Test func theDirectorThrowsTheBarrage() {
        let map = PartTraitsTests.hard.map
        let seed = Self.seed(drawing: 1, of: map.sections)
        for lever in [1.0, 0] {
            var base = TuningValues()
            base[.snareBarrage] = lever
            var director = Director(seed: seed)
            director.useMap(map)
            #expect(director.trackSeed == seed)
            var (thrown, led) = (0, false)
            for index in 0..<(75 * 60) {
                let time = Double(index) / 60
                let direction = director.step(
                    features: BreakIntensityTests.breakbeat(time, BreakIntensityTests.sparse),
                    occupancy: nil, dt: Self.dt, base: base, position: time)
                if direction.snareBarrage.path != nil {
                    #expect(time >= 60 && direction.comet > 0)
                    thrown += 1
                }
                if director.heardSnare.barrage.isRunning {
                    led = led || director.answerBudget.lead == .snare
                }
            }
            #expect(lever == 0 ? thrown == 0 : thrown >= 4 && led, "\(thrown)")
        }
    }
}
