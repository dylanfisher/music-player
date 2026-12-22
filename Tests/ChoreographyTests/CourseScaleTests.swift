import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The readings after the acid line's taken against the track's own range (ADR 0504): the
/// hats' sparkle, the hats coming in, and the mids' and highs' levels, on written courses.
@Suite(.largeStack) struct CourseScaleTests {
    static let dt: Float = 1.0 / 60

    /// A course of `count` seconds, `value` each, present where that is over 0.
    static func course(_ count: Int, _ value: (Int) -> Float) -> Course {
        let values = (0..<count).map(value)
        return Course(
            values: values, heard: values.map { $0 > 0 }, heldSeconds: 4,
            durationSeconds: Double(count))!
    }

    /// Sparse hats for a minute, then sixteenths.
    static let hats = course(120) { $0 < 60 ? 0.17 : 0.7 }

    /// The share of its size a sparkle keeps each frame over `seconds` at the hats' `rate` a
    /// second, `course` given from `from` seconds on, bars of 2 s.
    static func sizes(
        rate: Float, course: Course?, from: Float = 0, seconds: Float = 8
    ) -> [Float] {
        var hat = HeardHat()
        var accents = AccentFeatures.zero
        accents.hiHatRate = rate
        return (0..<Int(seconds * 60)).map { index in
            hat.size(accents, course: Float(index) * dt < from ? nil : course, bar: 2, dt: dt)
        }
    }

    /// The sparkle is whole at the track's busiest hats and small at its sparsest; with no
    /// course, or one whose rate barely moves, it is whole exactly, as before. Fails without
    /// the course's scale.
    @Test func theSparkleIsSizedAgainstTheTracksBusiestHats() {
        #expect(Self.sizes(rate: 8.5, course: Self.hats).last! > 0.99)
        #expect(Self.sizes(rate: 2, course: Self.hats).last! < 0.4)
        #expect(Self.sizes(rate: 2, course: nil).allSatisfy { $0 == 1 })
        let steady = Self.course(120) { _ in 0.17 }
        #expect(Self.sizes(rate: 2, course: steady).allSatisfy { $0 == 1 })
    }

    /// A course arriving 4 s in, as a map does, eases the sparkle's size, never a jump.
    @Test func aMapArrivingEasesTheScale() {
        let sizes = Self.sizes(rate: 2, course: Self.hats, from: 4, seconds: 14)
        let steps = zip(sizes, sizes.dropFirst()).map { abs($1 - $0) }
        #expect(sizes.last! < 0.4 && steps.max()! < 0.01, "\(steps.max()!)")
        // One map's range giving way to another's eases too.
        var scale = CourseScale()
        var last: Float = 0.5
        for index in 0..<1200 {
            let range =
                index < 600
                ? LevelRange(low: 0, middle: 0.2, high: 0.5)
                : LevelRange(low: 0.5, middle: 0.8, high: 1)
            scale.step(range, ease: SongCues.share(Self.dt, 2))
            let value = scale.mixed(0.5, scale.against(0.5))
            #expect(abs(value - last) < 0.02)
            last = value
        }
        #expect(last < 0.05)
    }

    /// The hats come in on the bar nearest the first stretch of their course, half an
    /// entrance, answered by their own sparkle. Fails without the course's entrance.
    @Test func theHatsComingInAreAnEntrance() throws {
        var map = SongFollowerTests.deepened(
            SongPlanTests.map(
                duration: 60, [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.8)]))
        map.deep?.hats = Self.course(60) { $0 >= 28 ? 0.4 : 0 }
        let entrances = SongPlan(map: map, families: [], phraseBeats: 32).entrances
        #expect(entrances.map(\.family) == [.hats], "\(entrances)")
        let entrance = try #require(entrances.first)
        let bar = InstrumentEntrancesTests.bar
        #expect(abs(entrance.seconds - 16 * bar) < 1e-6 && entrance.size == 0.5)
        var answer = EntranceAnswer()
        var direction = Direction(base: TuningValues())
        for index in 0..<120 {
            _ = answer.step(
                entrances, at: entrance.seconds + Double(index) * Double(Self.dt), lever: 1,
                seed: 3, barSeconds: Float(bar), dt: Self.dt)
        }
        direction.hatSparkle = 0.4
        answer.apply(to: &direction)
        #expect(direction.hatSparkle > 0.55, "\(direction.hatSparkle)")
    }

    /// The mids and highs are taken against the track's own ranges under Arc Answer: a quiet
    /// track's usual level rests at a half and its high at 1; with no range, or Arc Answer at
    /// 0, the level is the bands' mean exactly.
    @Test func theBandsAreTakenAgainstTheirOwnRange() {
        var map = SongFollowerTests.deepened(
            SongPlanTests.map(
                duration: 60, [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.8)]))
        func levels(_ map: SongMap, lever: Double, band: Float) -> (mids: Float, highs: Float) {
            var base = TuningValues()
            base[.arcAnswer] = lever
            let plan = SongPlan(map: map, families: [], phraseBeats: 32)
            var arc = ArcAnswer()
            for _ in 0..<(20 * 60) { _ = arc.step(base, plan: plan, at: 20, dt: Self.dt) }
            return arc.levels(
                LiveFeatures(
                    bands: SIMD16(repeating: band), level: 0.5, onsets: .zero, isTapped: true))
        }
        #expect(levels(map, lever: 1, band: 0.25) == (0.25, 0.25))
        map.deep?.mids = LevelRange(low: 0.05, middle: 0.25, high: 0.4)
        #expect(levels(map, lever: 0, band: 0.25) == (0.25, 0.25))
        let usual = levels(map, lever: 1, band: 0.25)
        #expect(abs(usual.mids - 0.5) < 0.02 && usual.highs == 0.25, "\(usual)")
        #expect(levels(map, lever: 1, band: 0.4).mids > 0.98)
    }
}
