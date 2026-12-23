import Testing
import simd

@testable import Choreography

/// The bound's outline (`BoundOutline`): how far a showing leaves the sphere by the music,
/// what each showing draws, and that the axis and lobes change without a jump.
@Suite struct BoundOutlineTests {
    /// None on hard music or a showing that keeps the hard wall, all of it on calm music,
    /// half at the middle of the calm range.
    @Test func theAmountFollowsTheCalmAndTheBand() {
        #expect(BoundOutline.amount(calm: 1, band: 0) == 0)
        #expect(BoundOutline.amount(calm: 0, band: 1) == 0)
        #expect(BoundOutline.amount(calm: 0.25, band: 1) == 0)
        #expect(abs(BoundOutline.amount(calm: 0.45, band: 1) - 0.5) < 1e-5)
        #expect(abs(BoundOutline.amount(calm: 0.65, band: 1) - 1) < 1e-5)
        #expect(BoundOutline.amount(calm: 1, band: 1) == 1)
    }

    /// Over 200 showings of 20 s on calm music each draws its stretch and lobes within their
    /// ranges and eases to them; the axis stays a unit way and turns no faster than the
    /// fastest rate, so a new showing never jumps it, and the phases drift at their rate.
    @Test func eachShowingDrawsItsOutlineAndNothingJumps() {
        var outline = BoundOutline(seed: 9)
        let dt: Float = 1.0 / 60
        var last = outline.advance(dt: dt, calm: 1, band: 1)
        var fastestTurn: Float = 0
        var largestPhaseStep: Float = 0
        var stretches: [Float] = []
        for _ in 0..<200 {
            outline.draw()
            for _ in 0..<(20 * 60) {
                let frame = outline.advance(dt: dt, calm: 1, band: 1)
                #expect(abs(simd_length(frame.axis) - 1) < 1e-4)
                // The cross product's length, not the dot's arccosine, which is too coarse
                // near 1 in a Float for a frame's small turn.
                let turn = asin(min(simd_length(simd_cross(frame.axis, last.axis)), 1))
                fastestTurn = max(fastestTurn, turn / dt)
                let step = abs(frame.phases - last.phases)
                let wrapped = simd_min(step, SIMD3(repeating: 2 * .pi) - step)
                largestPhaseStep = max(largestPhaseStep, wrapped.max())
                last = frame
            }
            #expect(BoundOutline.stretches.contains(last.stretch))
            #expect(BoundOutline.lobeDepths.contains(last.lobes))
            // 20 s is five of the ease's 4 s, so the first showing comes within e^-5 of it.
            #expect(abs(last.amount - 1) < 0.01)
            stretches.append(last.stretch)
        }
        #expect(fastestTurn <= BoundOutline.turnRates.upperBound * 1.001, "\(fastestTurn)")
        #expect(largestPhaseStep <= BoundOutline.phaseRate * dt * 1.001)
        #expect(Set(stretches).count > 150, "showings draw their own stretch")
    }

    /// While the tunnel's walls show, the outline is drawn out along them on hard music too (ADR
    /// 0513): its axis comes round to theirs and nothing jumps, and it lets go once they do.
    @Test func theTunnelsWallsDrawItOutAlongThem() {
        var outline = BoundOutline(seed: 9)
        outline.draw()
        let dt: Float = 1.0 / 60
        let axis = simd_normalize(SIMD3<Float>(1, 0.3, 0.2))
        var last = outline.advance(dt: dt, calm: 0, band: 1)
        let away = abs(simd_dot(last.axis, axis))
        var frames: [BoundOutline.Frame] = []
        for index in 0..<(60 * 60) {
            let walls = BoundOutline.Walls(axis: axis, share: index < 1800 ? 1 : 0)
            let frame = outline.advance(dt: dt, calm: 0, band: 1, walls: walls)
            #expect(abs(frame.amount - last.amount) < 0.005)
            #expect(simd_length(simd_cross(frame.axis, last.axis)) < 0.02)
            last = frame
            frames.append(frame)
        }
        let shown = frames[1799]
        #expect(away < 0.9 && abs(simd_dot(shown.axis, axis)) > 0.99, "\(away)")
        #expect(shown.amount > 0.99 && shown.walls > 0.99)
        #expect(abs(shown.stretch - BoundOutline.wallStretch) < 0.01)
        #expect(last.amount < 0.01 && last.walls < 0.01)
    }

    /// The body hands the outline on: a showing that keeps the hard wall and hard music ease
    /// it to the sphere, and the renderer's copy eases out with the director off, its axis
    /// kept.
    @Test func theBodyCarriesTheOutline() {
        var body = FormBody(seed: 5)
        var walled = 0
        var banded = 0
        for _ in 0..<40 {
            body.draw()
            var frame = FormBody.Frame.neutral
            for _ in 0..<(30 * 60) { frame = body.advance(dt: 1.0 / 60, calm: 1) }
            if frame.band < 0.05 {
                walled += 1
                #expect(frame.outline.amount < 0.01)
            } else {
                banded += 1
                #expect(frame.outline.amount > 0.99)
            }
            for _ in 0..<(30 * 60) { frame = body.advance(dt: 1.0 / 60, calm: 0) }
            #expect(frame.outline.amount < 0.01)
        }
        #expect(walled > 0 && banded > 0)
        var follow = FormBody.Follow()
        var target = FormBody.Frame.neutral
        target.outline = BoundOutline.Frame(
            axis: SIMD3(1, 0, 0), amount: 1, stretch: 0.3, lobes: 0.1, phases: SIMD3(1, 2, 3))
        for _ in 0..<(30 * 60) { _ = follow.step(toward: target, dt: 1.0 / 60) }
        #expect(follow.shown.outline.amount > 0.99)
        #expect(follow.shown.outline.axis == target.outline.axis)
        var shown = follow.shown
        for _ in 0..<(30 * 60) { shown = follow.step(toward: .neutral, dt: 1.0 / 60) }
        #expect(shown.outline.amount < 0.01 && shown.outline.axis == target.outline.axis)
    }
}
