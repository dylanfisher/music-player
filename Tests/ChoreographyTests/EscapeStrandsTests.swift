import Foundation
import Testing
import simd

@testable import Choreography

/// Strands that escape far out (ADR 0490): most showings draw none, some two or three on one
/// side of the body at lengths near 1, 3/4 and 9/16; each grows in, holds and falls back with no
/// jump; Escape Strands 0 draws nothing.
@Suite(.largeStack) struct EscapeStrandsTests {
    static let dt: Float = 1.0 / 60
    static let beat: Float = 0.5

    /// The first showing on `seed` that draws strands, stepped `seconds` past its change.
    static func firstDrawn(seed: UInt32, seconds: Float) -> EscapeStrands? {
        var strands = EscapeStrands()
        for change in 1...100 {
            strands.step(
                changes: change, seed: seed, suit: 1, lever: 1, beat: beat, dt: dt)
            if strands.drawn > 0 {
                for _ in 0..<Int(seconds / dt) {
                    strands.step(
                        changes: change, seed: seed, suit: 1, lever: 1, beat: beat, dt: dt)
                }
                return strands
            }
        }
        return nil
    }

    /// Over 400 showings on 20 tracks, at a middling suit: most draw none and some draw two or
    /// three, near the drawn chance; and a loud part draws more than a calm one.
    @Test func mostShowingsDrawNoneAndSomeDrawTwoOrThree() {
        func counts(suit: Float) -> [Int: Int] {
            var counts: [Int: Int] = [:]
            for seed in UInt32(1)...20 {
                var strands = EscapeStrands()
                for change in 1...20 {
                    strands.step(
                        changes: change, seed: seed, suit: suit, lever: 1, beat: Self.beat,
                        dt: Self.dt)
                    counts[strands.drawn, default: 0] += 1
                }
            }
            return counts
        }
        let middling = counts(suit: 0.5)
        #expect(Set(middling.keys).isSubset(of: [0, 2, 3]), "\(middling)")
        let share = Float(400 - middling[0, default: 0]) / 400
        let expected = EscapeStrands.chance(suit: 0.5, lever: 1)
        #expect(share > 0.1 && share < 0.45, "\(share)")
        #expect(abs(share - expected) < 0.07, "\(share) against \(expected)")
        #expect(middling[2, default: 0] > 10 && middling[3, default: 0] > 10, "\(middling)")
        #expect(counts(suit: 1)[0, default: 0] + 30 < counts(suit: 0)[0, default: 0])
    }

    /// Held at their height, on ten tracks' first drawings: the strands' points lie on one side
    /// (each within 55 degrees of the drawn side and its sway, inside a third of the sphere), at
    /// unequal ways and lengths past the edge near the ratio 1 : 3/4 : 9/16, the longest 1.5 to 2
    /// radii out. Fails if the ways are drawn over the whole sphere or the lengths alike.
    @Test func theStrandsLieOnOneSideAtUnequalLengths() throws {
        for seed in UInt32(1)...10 {
            let strands = try #require(Self.firstDrawn(seed: seed, seconds: 8))
            let out = strands.frame.strands.filter { $0.tip.w == 1 }
            try #require(out.count == strands.drawn, "seed \(seed)")
            let sides = strands.slots.compactMap { $0.shown?.side }
            let side = try #require(sides.first)
            let tips = out.map { SIMD3($0.tip.x, $0.tip.y, $0.tip.z) }
            let lengths = tips.map { simd_length($0) - 1 }.sorted(by: >)
            #expect(EscapeStrands.longest.contains(lengths[0]), "seed \(seed): \(lengths)")
            for (index, length) in lengths.enumerated() {
                #expect(abs(length / lengths[0] - EscapeStrands.ratios[index]) < 1e-3)
            }
            let ways = tips.map { simd_normalize($0) }
            let cap = EscapeStrands.leaving.upperBound + EscapeStrands.sway + 1e-3
            // A third of the sphere is a cap of 70.5 degrees, 1.23 radians.
            #expect(cap < 1.23)
            for way in ways {
                #expect(acos(min(simd_dot(way, side), 1)) < cap, "seed \(seed)")
            }
            for first in ways.indices {
                for second in ways.indices where second > first {
                    #expect(simd_dot(ways[first], ways[second]) < 0.995, "seed \(seed)")
                }
            }
        }
    }

    /// Nothing jumps: over 120 changes of look on three tracks, a track change among them, from
    /// the first frame, no strand's weight or point moves faster than its eases allow while it
    /// pulls, and the strands come out and go back. Fails if a new draw takes a slot that is
    /// still out, or a strand starts or ends at a weight above 0.
    @Test func eachEasesInAndFallsBackWithNoJump() {
        var strands = EscapeStrands()
        var last = strands.frame
        var (steepest, most, moved): (Float, Float, Float) = (0, 0, 0)
        var fellBack = false
        for index in 0..<Int(720 / Self.dt) {
            let seconds = Float(index) * Self.dt
            strands.step(
                changes: Int(seconds / 6), seed: UInt32(1 + Int(seconds / 240)), suit: 1,
                lever: 1, beat: Self.beat, dt: Self.dt)
            for (now, before) in zip(strands.frame.strands, last.strands) {
                steepest = max(steepest, abs(now.tip.w - before.tip.w))
                if now.tip.w > 0 && before.tip.w > 0 {
                    moved = max(
                        moved, simd_distance(now.tip, before.tip) - abs(now.tip.w - before.tip.w))
                }
                if now.tip.w == 0 && before.tip.w > 0 { fellBack = true }
            }
            most = max(most, strands.frame.weight)
            last = strands.frame
        }
        #expect(most == 1, "no strand came out whole")
        #expect(fellBack)
        #expect(steepest <= 1.5 * Self.dt / EscapeStrands.leastSeconds + 1e-5, "\(steepest)")
        // A point sways at most `sway` radians over its quickest sway, about 3 radii out.
        #expect(moved < 0.01, "\(moved)")
    }

    /// At Escape Strands 0 no showing draws a strand and the frame stays empty.
    @Test func atZeroNothingIsDrawn() {
        var strands = EscapeStrands()
        for index in 0..<Int(240 / Self.dt) {
            strands.step(
                changes: index / 360, seed: UInt32(1 + index / 7200), suit: 1, lever: 0,
                beat: Self.beat, dt: Self.dt)
            #expect(strands.drawn == 0 && strands.frame == EscapeStrands.Frame())
        }
        #expect(strands.frame.description == "no strands")
    }

    /// Through the director on the test pattern: on one of the first four tracks' seeds some
    /// strand comes out in five minutes; at Escape Strands 0 none does.
    @Test func theDirectorDrawsStrands() throws {
        func run(_ lever: Double, seed: UInt32) -> [DirectorTests.Frame] {
            var base = TuningValues()
            base[.escapeStrands] = lever
            return DirectorTests.run(
                seconds: 300, base: base, director: Director(seed: seed),
                source: DirectorTests.pattern)
        }
        let found = (UInt32(1)...4).lazy.map { ($0, run(1, seed: $0)) }.first {
            $0.1.contains { $0.direction.escapeStrands.weight > 0.5 }
        }
        let (seed, on) = try #require(found)
        #expect(on.contains { $0.direction.escapeStrands.weight == 0 })
        #expect(
            run(0, seed: seed).allSatisfy { $0.direction.escapeStrands == EscapeStrands.Frame() })
    }
}
