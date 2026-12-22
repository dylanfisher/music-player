import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The kick thinning, dropping out and coming back, and a break's top, known ahead from the
/// map's courses (ADR 0504), on hand-built maps at 138 BPM.
@Suite(.largeStack) struct KickPatternTests {
    static let beat = SongPlanTests.beat
    static let bar = 4 * beat
    static let fps = 60.0

    /// The course of a kick that strikes `hits(bar)` times, evenly, in each bar of `bars`.
    static func kick(bars: Int, _ hits: (Int) -> Int) -> Course {
        let times = (0..<bars).flatMap { index in
            (0..<hits(index)).map {
                (Double(index) + Double($0) / Double(max(hits(index), 1))) * bar
            }
        }
        let count = SoundLayers.secondCount(durationSeconds: Double(bars) * bar)
        let rates = CourseCollector.hitsABar(times, barSeconds: bar, count: count)
        return Course(
            values: rates.map { $0 / DrumReading.fullHits },
            heard: rates.map { $0 >= CourseCollector.leastHits },
            heldSeconds: CourseCollector.heldSeconds, durationSeconds: Double(bars) * bar)!
    }

    /// One main part of `bars` bars, four on the floor, with the `kick` given.
    static func map(bars: Int, kick: Course?) -> SongMap {
        DirectorPhraseTests.map(duration: Double(bars) * bar) {
            var deep = DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: $0.sections)
            deep.kick = kick
            return deep
        }
    }

    /// In from bar 8, out over bars 24 to 28, at half time over 36 to 44, and out from 60.
    static let pattern = kick(bars: 64) { bar in
        bar < 8 || (24..<28).contains(bar) || bar >= 60 ? 0 : (36..<44).contains(bar) ? 2 : 4
    }

    /// Each spell is found with its kind, from the bar line it starts on to the one the kick is
    /// back on; its returns are entrances there; a steady kick, or none known, has none. Fails
    /// if the course's fall is taken from the second it lies in rather than its crossing.
    @Test func theKicksSpellsLieOnTheirBars() {
        let map = Self.map(bars: 64, kick: Self.pattern)
        let found = KickPattern(map: map)
        #expect(found.spells.map(\.kind) == [.out, .out, .half, .out], "\(found.spells)")
        let bars = found.spells.map {
            [Int(($0.start / Self.bar).rounded()), Int(($0.end / Self.bar).rounded())]
        }
        #expect(bars == [[0, 8], [24, 28], [36, 44], [60, 64]], "\(bars)")
        #expect(found.kind(at: 26 * Self.bar) == .out && found.kind(at: 40 * Self.bar) == .half)
        // Not a drop-out: the intro has no kick yet, and the end none after it.
        #expect(found.kind(at: 4 * Self.bar) == nil && found.kind(at: 62 * Self.bar) == nil)
        let kicks = InstrumentEntrances.entrances(in: map).filter { $0.family == .kick }
        #expect(kicks.map { Int(($0.seconds / Self.bar).rounded()) } == [8, 28, 44], "\(kicks)")
        #expect(kicks.allSatisfy { $0.size == 1 })
        // The first hit back is whole: the budget is told a beat ahead.
        #expect(found.returns(after: 28 * Self.bar - 0.3, within: Self.beat))
        #expect(!found.returns(after: 26 * Self.bar, within: Self.beat))
        let steady = Self.map(bars: 64, kick: Self.kick(bars: 64) { _ in 4 })
        #expect(KickPattern(map: steady).spells.isEmpty)
        #expect(KickPattern(map: Self.map(bars: 64, kick: nil)).spells.isEmpty)
    }

    /// Rhythm Answer's share each frame, playing `map` from bar 20 to 32 with no kick heard.
    static func rhythm(_ map: SongMap, lever: Double = 1) -> [(bar: Double, share: Float)] {
        var base = TuningValues()
        base[.rhythmAnswer] = lever
        var director = DirectorPhraseTests.director(map, at: 20 * bar, base: base)
        return (1...Int(12 * bar * fps)).map { index in
            let time = 20 * bar + Double(index) / fps
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                base: base, position: time)
            return (time / bar, direction.rhythm)
        }
    }

    /// The pulse is already going as the kick drops out and is on its way back over the bar
    /// before its return, easing throughout; with no course, or Rhythm Answer at 0, it stays.
    /// Fails if the spell is read where it is, not a bar ahead.
    @Test func theKicksReturnIsSeenABarAhead() throws {
        let run = Self.rhythm(Self.map(bars: 64, kick: Self.pattern))
        func share(_ bar: Double) throws -> Float {
            try #require(run.first { $0.bar >= bar }).share
        }
        #expect(try share(22.9) == 0)
        #expect(try share(24) > 0.5)
        #expect(try share(26.9) > 0.9)
        #expect(try share(28) < 0.5)
        #expect(try share(31) < 0.05)
        #expect(zip(run, run.dropFirst()).allSatisfy { abs($1.share - $0.share) < 0.02 })
        #expect(Self.rhythm(Self.map(bars: 64, kick: nil)).allSatisfy { $0.share == 0 })
        let off = Self.rhythm(Self.map(bars: 64, kick: Self.pattern), lever: 0)
        #expect(off.allSatisfy { $0.share == 0 })
    }

    /// A plain beat to bar 16 and a dense break from there to 24, as the pass steps the density.
    static func breaks(bars: Int = 40) -> Course {
        let run = BreakIntensityTests.run(
            {
                (16..<24).contains($0)
                    ? BreakIntensityTests.dense($0) : BreakIntensityTests.sparse($0)
            },
            seconds: Double(bars) * 2)
        let values = (0..<(2 * bars)).map { second in run[second * 60 + 30].density }
        return Course(
            values: values, heard: values.map { $0 >= CourseCollector.leastDensity },
            heldSeconds: CourseCollector.heldSeconds, durationSeconds: Double(2 * bars))!
    }

    /// A map whose one part's break rises from 0.2 to 0.9 at `seconds`.
    static func broken(at seconds: Int, events: [SongPlanTests.Part] = []) -> SongMap {
        var map = SongFollowerTests.deepened(
            SongPlanTests.map(
                duration: 120,
                [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.6)] + events))
        map.deep?.breaks = CourseScaleTests.course(120) { second in
            (seconds..<(seconds + 12)).contains(second) ? 0.9 : 0.2
        }
        return map
    }

    /// The top of the break is prepared over the 8 beats before it as a lesser drop is, rising
    /// to its bar, none at Break Intensity 0, and none at a planned drop, which has its own.
    @Test func aBreaksTopIsPreparedAhead() throws {
        var plan = SongPlan(map: Self.broken(at: 60), families: [], phraseBeats: 16)
        let peak = try #require(plan.breakPeak)
        let raised = 60 - BreakIntensity.lagBars * Self.bar
        #expect(abs(peak - raised) <= Self.bar / 2 + 0.01, "\(peak)")
        #expect((peak / Self.bar).rounded() * Self.bar - peak < 1e-6)
        func prepared(_ breaks: Float) -> [(time: Double, prepare: Float)] {
            var plan = plan
            return (0..<(80 * 60)).map { index in
                let time = Double(index) / 60
                return (
                    time, plan.advance(to: time, dt: 1 / 60, leadBeats: 8, breaks: breaks).prepare
                )
            }
        }
        let rising = prepared(1).filter { $0.prepare > 0 }
        let first = try #require(rising.first)
        let last = try #require(rising.last)
        #expect(abs(first.time - (peak - 8 * Self.beat)) < 0.05, "\(first) \(peak)")
        #expect(last.time < peak && abs(last.prepare - SongPlan.lesserSize) < 0.02)
        #expect(prepared(0).allSatisfy { $0.prepare == 0 })
        let drop = Self.broken(
            at: 60,
            events: [SongPlanTests.Part(start: 60, kind: .drop, intensity: 0.95, dropRank: 1)])
        plan = SongPlan(map: drop, families: [], phraseBeats: 16)
        #expect(plan.breakPeak == nil)
        // A break played through the density the pass steps tops out on the bar it starts.
        var played = SongFollowerTests.deepened(
            SongPlanTests.map(
                duration: 80, [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.6)]))
        played.beats = BeatGrid(firstSeconds: 0, beatSeconds: 0.5, count: 160, confidence: 1)
        played.deep?.breaks = Self.breaks()
        #expect(BreakIntensity.peak(in: played, events: []) == 32)
    }

    /// The densest break swells on its bar in the director and not before; at Break Intensity 0
    /// it doesn't.
    @Test func aBreaksTopSwellsOnItsBar() throws {
        let map = Self.broken(at: 20)
        let peak = try #require(
            SongPlan(map: map, families: [], phraseBeats: 16).breakPeak)
        func aims(_ lever: Double) -> (before: Float, after: Float) {
            var base = TuningValues()
            base[.breakIntensity] = lever
            base[.entranceAnswer] = 0
            var director = DirectorPhraseTests.director(map, at: peak - 8, base: base)
            var (before, after): (Float, Float) = (0, 0)
            for index in 1...Int(8.5 * Self.fps) {
                let time = peak - 8 + Double(index) / Self.fps
                _ = director.step(
                    features: BreakIntensityTests.breakbeat(time, BreakIntensityTests.dense),
                    occupancy: nil, dt: Float(1 / Self.fps), base: base, position: time)
                if time < peak - 0.05 {
                    before = max(before, director.swellAim)
                } else {
                    after = max(after, director.swellAim)
                }
            }
            return (before, after)
        }
        let on = aims(1)
        #expect(on.before == 0 && on.after > 0.2, "\(on)")
        #expect(aims(0) == (0, 0))
    }

    /// The density is taken against the track's own breaks: a break as dense as the track's
    /// densest reads whole where the fixed scale leaves it under the threshold, and a middling
    /// one small; a track of plain beats, or none known, reads as before exactly. A course
    /// arriving eases in.
    @Test func aBreakIsMeasuredAgainstTheTracksOwn() {
        func run(_ course: Course?, from: Double = 0) -> [BreakIntensity] {
            var breaks = BreakIntensity()
            return (0..<(30 * 60)).map { index in
                let seconds = Double(index) / 60
                breaks.step(
                    BreakIntensityTests.drums(seconds) { _ in
                        BreakIntensityTests.Bar(kicks: [0, 8], snares: [2, 4, 7, 10, 12, 14])
                    }, seed: 7, course: seconds < from ? nil : course, lever: 1, beat: 0.5,
                    dt: 1 / 60)
                return breaks
            }
        }
        let fixed = run(nil)
        let level = fixed.last!.density
        #expect(level > 0.25 && level < 0.75, "\(level)")
        #expect(fixed.allSatisfy { $0.measured == $0.density })
        let top = CourseScaleTests.course(120) { $0 < 60 ? 0.12 : max(level, 0.6) - 0.05 }
        let above = CourseScaleTests.course(120) { $0 < 60 ? max(level - 0.02, 0.1) : 1 }
        #expect(run(top).last!.measured > 0.75, "\(run(top).last!.measured)")
        #expect(run(above).last!.measured < 0.35, "\(run(above).last!.measured)")
        let plain = CourseScaleTests.course(120) { $0 < 60 ? 0.1 : 0.35 }
        #expect(run(plain).last!.measured == run(plain).last!.density)
        let late = run(above, from: 10).map(\.measured)
        let steepest = zip(late, late.dropFirst()).map { abs($1 - $0) }.max()!
        let before = zip(fixed, fixed.dropFirst()).map { abs($1.measured - $0.measured) }.max()!
        #expect(steepest <= before + 0.01, "\(steepest) \(before)")
    }
}
