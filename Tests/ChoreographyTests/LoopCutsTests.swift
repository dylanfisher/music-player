import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// The cuts a loop brings back (`LoopCuts`, ADR 0627), on a hard map whose bars all repeat the one
/// before them as strongly as `strength` says.
@Suite(.largeStack) struct LoopCutsTests {
    static let seconds = 100.0

    static func loops(_ strength: Double, bars: Int) -> DeepMap.Loops {
        let bar = 4 * SongPlanTests.beat
        return DeepMap.Loops(
            starts: (0..<bars).map { Double($0) * bar }, endSeconds: Double(bars) * bar,
            alike: Data(repeating: UInt8(strength * 255), count: 4 * bars))
    }

    static func frames(strength: Double?, lever: Double = 1, seed: UInt32) -> [DirectorTests.Frame]
    {
        var base = TuningValues()
        base[.loopCuts] = lever
        let map = DirectorPhraseTests.map(duration: seconds) { map in
            var deep = DirectorPhraseTests.deep(
                grid: map.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: map.sections)
            deep.loops = strength.map { loops($0, bars: Int(seconds / SongPlanTests.beat / 4)) }
            return deep
        }
        return DirectorTests.run(
            seconds: seconds, base: base, director: Director(seed: seed), map: map,
            source: DirectorTests.hard)
    }

    @Test func aStrongLoopsBarsTakeTheDrawTheyRepeatAndAWeakOnesTheirOwn() {
        func origins(_ strength: Double, apart: Int = 1, wear: Float = 0) -> [Int] {
            let draw = LoopDraw(loops: Self.loops(strength, bars: 64), seed: 5)
            return (0..<64).map { draw.origin(of: $0, slot: 1, apart: apart, wear: wear) }
        }
        #expect(origins(0.95) == Array(repeating: 0, count: 64))
        // An answer longer than the loop repeats by as many rounds as it takes.
        #expect(origins(0.95, apart: 3) == (0..<64).map { $0 % 4 })
        #expect(origins(0.5) == Array(0..<64))
        let between = Set(origins(0.8)).count
        #expect(between > 5 && between < 60, "\(between)")
        // Worn, a figure changes by parts.
        let worn = Set(origins(0.95, apart: 4, wear: 0.05)).count
        #expect(worn > 4 && worn < 32, "\(worn)")
    }

    /// The cuts of three seeds' runs: the bars they fall nearest, a run each, and the shares of them on
    /// a bar's first beat and to a view cut to before.
    static func cuts(lever: Double) -> (courses: [[Int]], even: Double, kept: Double) {
        let bar = 4 * SongPlanTests.beat
        var courses: [[Int]] = []
        var (even, kept) = (0.0, 0.0)
        for seed: UInt32 in 1...3 {
            let cuts = frames(strength: 0.95, lever: lever, seed: seed).filter {
                $0.direction.camera.cut
            }
            courses.append(cuts.map { Int(($0.time / bar).rounded()) })
            // The angle is given against the camera's own orbit, so a view is known by the rest.
            let views = cuts.map {
                SIMD2($0.direction.camera.elevation, $0.direction.camera.distance)
            }
            for (index, view) in views.enumerated() {
                let bars = cuts[index].time / bar
                if abs(bars - bars.rounded()) < 0.1 { even += 1 }
                if views[..<index].contains(where: { simd_distance($0, view) < 1e-3 }) { kept += 1 }
            }
        }
        let count = Double(courses.joined().count)
        return (courses, even / count, kept / count)
    }

    @Test func aLoopsCutsComeOnTheBarAndGoBackToTheirViews() {
        let (loop, before) = (Self.cuts(lever: 1), Self.cuts(lever: 0))
        #expect(loop.courses.joined().count > 12, "\(loop.courses)")
        #expect(loop.even > max(0.7, before.even + 0.2), "\(loop.even), \(before.even) before")
        #expect(loop.kept > max(0.3, before.kept + 0.2), "\(loop.kept), \(before.kept) before")
        // No course is written down: each seed's is its own.
        #expect(Set(loop.courses).count == 3)
    }

    /// With the lever at 0 a loop's reading changes nothing, nor does the lever without a reading.
    @Test func atZeroOrWithNoReadingTheCameraIsAsBefore() {
        let off = Self.frames(strength: 0.95, lever: 0, seed: 2)
        let unread = Self.frames(strength: nil, seed: 2)
        #expect(off.map(\.direction) == unread.map(\.direction))
        #expect(off.contains { $0.direction.camera.cut })
    }
}
