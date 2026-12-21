import Foundation
import Testing
import simd

@testable import Choreography

/// The escape field (ADR 0493): most showings draw none, the drawn share spans a wide range, the
/// field grows in, holds and falls back with no drawn value changing while it is out, and Escape
/// Strands 0 draws nothing.
@Suite(.largeStack) struct EscapeStrandsTests {
    static let dt: Float = 1.0 / 60
    static let beat: Float = 0.5

    /// Over 400 showings on 20 tracks, at a middling suit: most draw none, near the drawn
    /// chance, and a loud part draws more than a calm one; the drawn shares span most of their
    /// range, so some showings have a wisp or two and some many.
    @Test func mostShowingsDrawNoneAndTheShareSpansItsRange() {
        func showings(suit: Float) -> (none: Int, shares: [Float]) {
            var (none, shares) = (0, [Float]())
            for seed in UInt32(1)...20 {
                var strands = EscapeStrands()
                for change in 1...20 {
                    strands.step(
                        changes: change, seed: seed, suit: suit, lever: 1, beat: Self.beat,
                        dt: Self.dt)
                    if !strands.drawn { none += 1 }
                    // The new draw waits while the last falls back, or shows at once.
                    if strands.drawn, let new = strands.next ?? strands.shown {
                        shares.append(new.share)
                    }
                }
            }
            return (none, shares)
        }
        let middling = showings(suit: 0.5)
        let share = Float(400 - middling.none) / 400
        let expected = EscapeStrands.chance(suit: 0.5, lever: 1)
        #expect(share > 0.1 && share < 0.45, "\(share)")
        #expect(abs(share - expected) < 0.07, "\(share) against \(expected)")
        #expect(showings(suit: 1).none + 30 < showings(suit: 0).none)
        let shares = middling.shares
        #expect(shares.count > 40)
        let range = EscapeStrands.shares
        #expect(shares.allSatisfy { range.contains($0) })
        #expect(shares.min()! < 2 * range.lowerBound && shares.max()! > range.upperBound / 2)
    }

    /// Nothing jumps: over 120 changes of look on three tracks, a track change among them, from
    /// the first frame, the weight moves no faster than its eases allow, no drawn value changes
    /// while the weight is above 0 and the drift moves smoothly, and the field comes out whole
    /// and goes back. Fails if a new draw shows while the last is still out.
    @Test func theFieldEasesInAndFallsBackWithNoJump() {
        var strands = EscapeStrands()
        var last = strands.frame
        var (steepest, most, drifted): (Float, Float, Float) = (0, 0, 0)
        var (fellBack, changed) = (false, false)
        for index in 0..<Int(720 / Self.dt) {
            let seconds = Float(index) * Self.dt
            strands.step(
                changes: Int(seconds / 6), seed: UInt32(1 + Int(seconds / 240)), suit: 1,
                lever: 1, beat: Self.beat, dt: Self.dt)
            let now = strands.frame
            steepest = max(steepest, abs(now.weight - last.weight))
            if now.weight > 0 && last.weight > 0 {
                if now.side != last.side || now.share != last.share || now.reach != last.reach
                    || now.scale != last.scale || now.seed != last.seed
                {
                    changed = true
                }
                drifted = max(drifted, simd_distance(now.drift, last.drift))
            }
            if now.weight == 0 && last.weight > 0 { fellBack = true }
            most = max(most, now.weight)
            last = now
        }
        #expect(most == 1, "the field never came out whole")
        #expect(fellBack && !changed)
        #expect(steepest <= 1.5 * Self.dt / EscapeStrands.leastSeconds + 1e-5, "\(steepest)")
        let fastest = EscapeStrands.drifts.upperBound * EscapeStrands.scales.upperBound
        #expect(drifted <= fastest * Self.dt + 1e-5, "\(drifted)")
    }

    /// At Escape Strands 0 no showing draws a field and the frame stays empty.
    @Test func atZeroNothingIsDrawn() {
        var strands = EscapeStrands()
        for index in 0..<Int(240 / Self.dt) {
            strands.step(
                changes: index / 360, seed: UInt32(1 + index / 7200), suit: 1, lever: 0,
                beat: Self.beat, dt: Self.dt)
            #expect(!strands.drawn && strands.frame == EscapeStrands.Frame())
        }
        #expect(strands.frame.description == "no strands")
    }

    /// Through the director on the test pattern: on one of the first four tracks' seeds the
    /// field comes out in five minutes; at Escape Strands 0 it never does.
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
