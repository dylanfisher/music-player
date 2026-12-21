import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A hard edge held, then decaying (ADR 0484): in a hard part the edge comes to the hard wall,
/// stays through a change of look for the seeded bars, then softens over many bars; calm and
/// medium music, and Edge Hold 0, keep each showing's drawn edge.
@Suite(.largeStack) struct EdgeHoldTests {
    static let dt: Float = 1.0 / 60
    /// A beat of 0.5 s, so a bar is 2 s.
    static let beat: Float = 0.5

    /// A showing's body with a drawn `softness`, and the music's push softening it.
    static func body(_ softness: Float) -> FormBody.Frame {
        var body = FormBody.Frame.neutral
        (body.softness, body.hardness, body.swing) = (softness, 1 - softness, 0.6)
        return body
    }

    /// Steps `hold` for `seconds` of music `hardness` and `calm`, the showing's softness
    /// `softness(t)` at each second `t` from the start, and returns each frame's body.
    static func run(
        _ hold: inout EdgeHold, seconds: Float, hardness: Float = 1, calm: Float = 0,
        lever: Float = 1, softness: (Float) -> Float
    ) -> [FormBody.Frame] {
        (0..<Int(seconds / dt)).map { index in
            hold.step(
                hardness: hardness, calm: calm, seed: 7, lever: lever, beat: beat, dt: dt)
            var body = Self.body(softness(Float(index) * dt))
            hold.apply(to: &body)
            return body
        }
    }

    /// Hard music for 120 s, the look changing every 6 s between a soft and a softer draw:
    /// once risen, the edge stays at the hard wall through the look changes for the drawn
    /// hold, 8 to 16 bars, then softens over its drawn 16 to 32 bars back to the showing's
    /// own, never more than a small step a frame. Fails if a look change redraws the held
    /// edge, or if the edge snaps back.
    @Test func aHardPartHoldsTheEdgeThroughALookChangeThenSoftens() throws {
        var hold = EdgeHold()
        let draws: [Float] = [0.9, 0.6, 0.95, 0.7]
        let frames = Self.run(&hold, seconds: 120) { draws[Int($0 / 6) % draws.count] }
        let bar = Float(Director.barBeats) * Self.beat
        #expect(EdgeHold.holdBars.contains(hold.holdLength))
        #expect(EdgeHold.decayBars.contains(hold.decayLength))
        // From the rise's end, two frames' rounding past its 2 s, to the hold's.
        let held = Int(EdgeHold.riseSeconds / Self.dt) + 2..<Int(hold.holdLength * bar / Self.dt)
        // The hold spans at least two of the look's changes.
        #expect(held.count > Int(12 / Self.dt))
        let unheld = held.filter {
            frames[$0].softness != 0 || frames[$0].hardness != 1 || frames[$0].swing != 0
        }
        #expect(unheld.isEmpty, "\(unheld.prefix(3))")
        // Then it softens, over many bars, reaching the showing's own at the decay's end.
        let decayStart = held.upperBound
        let decayEnd = decayStart + Int(hold.decayLength * bar / Self.dt) + 2
        try #require(decayEnd < frames.count)
        let halfway = frames[(decayStart + decayEnd) / 2]
        #expect(halfway.softness > 0 && halfway.softness < 0.95, "\(halfway.softness)")
        let end = Self.body(draws[Int(Float(decayEnd) * Self.dt / 6) % draws.count])
        #expect(frames[decayEnd].softness == end.softness)
        #expect(hold.phase == .idle)
        // No step from the hold's own: the showing's draw jumps on a look change, so the
        // held share is compared, not the softness.
        var shares = EdgeHold()
        var (last, steepest): (Float, Float) = (0, 0)
        for _ in 0..<Int(120 / Self.dt) {
            shares.step(hardness: 1, calm: 0, seed: 7, lever: 1, beat: Self.beat, dt: Self.dt)
            steepest = max(steepest, abs(shares.share - last))
            last = shares.share
        }
        #expect(steepest <= Self.dt / EdgeHold.riseSeconds + 1e-6, "\(steepest)")
    }

    /// Calm music and medium music keep the showing's drawn edge: no hold starts.
    @Test func calmAndMediumMusicKeepTheDrawnEdge() {
        for (hardness, calm) in [(Float(1), Float(0.9)), (0.3, 0.1)] {
            var hold = EdgeHold()
            let frames = Self.run(&hold, seconds: 30, hardness: hardness, calm: calm) { _ in 0.8 }
            #expect(frames.allSatisfy { $0 == Self.body(0.8) }, "\(hardness) \(calm)")
            #expect(hold.phase == .idle)
        }
    }

    /// At Edge Hold 0 the body is as drawn, and nothing is held.
    @Test func atZeroTheEdgeIsAsDrawn() {
        var hold = EdgeHold()
        let frames = Self.run(&hold, seconds: 30, lever: 0) { _ in 0.8 }
        #expect(frames.allSatisfy { $0 == Self.body(0.8) })
        #expect(hold.share == 0 && hold.phase == .idle)
    }

    /// The hold's bars come from the track's seed: the same seed draws the same, another
    /// seed others.
    @Test func theBarsAreTheTracksOwn() {
        func lengths(_ seed: UInt32) -> SIMD2<Float> {
            var hold = EdgeHold()
            hold.step(hardness: 1, calm: 0, seed: seed, lever: 1, beat: Self.beat, dt: Self.dt)
            return SIMD2(hold.holdLength, hold.decayLength)
        }
        #expect(lengths(3) == lengths(3))
        #expect(lengths(3) != lengths(4))
    }

    /// Through the director, on a hard track's map: the quiet intro holds nothing, and the
    /// main part from 60 s holds the edge at the hard wall, which Edge Hold 0 doesn't. Fails
    /// if the director doesn't read the part or doesn't apply the hold.
    @Test func theDirectorHoldsTheEdgeInAHardPart() {
        func run(_ lever: Double) -> [DirectorTests.Frame] {
            var base = TuningValues()
            base[.edgeHold] = lever
            return DirectorTests.run(
                seconds: 75, base: base, director: Director(seed: 5),
                map: PartTraitsTests.hard.map, source: DirectorTests.hard)
        }
        let on = run(1)
        let intro = on.filter { $0.time < 55 }
        #expect(intro.allSatisfy { $0.direction.edgeHold == 0 })
        let late = on.filter { $0.time >= 70 }
        #expect(late.allSatisfy { $0.direction.edgeHold == 1 && $0.direction.body.softness == 0 })
        let off = run(0).filter { $0.time >= 70 }
        #expect(off.allSatisfy { $0.direction.edgeHold == 0 })
        #expect(off.contains { $0.direction.body.softness > 0 })
    }
}
