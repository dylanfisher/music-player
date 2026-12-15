import Foundation
import Testing
import simd

@testable import Choreography

/// Where the form sits in the frame (ADR 0276's body amendment): the aim drifts within its
/// reach, keeps a ball framed by the camera floor mostly in the frame, passes the center now
/// and then without resting there, and never jumps, a new track included.
@Suite struct FormBodyTests {
    /// The share of a ball of `radius` half heights centered `aim` frame halves off center
    /// that lies in a 16:9 frame, counted on a grid over its square.
    static func inFrame(aim: SIMD2<Float>, radius: Float) -> Float {
        let aspect: Float = 16.0 / 9
        let center = SIMD2(aim.x * aspect, aim.y)
        var inside = 0
        var all = 0
        let steps = 24
        for i in 0..<steps {
            for j in 0..<steps {
                let p = SIMD2(
                    (Float(i) + 0.5) / Float(steps) * 2 - 1, (Float(j) + 0.5) / Float(steps) * 2 - 1
                )
                guard simd_length(p) <= 1 else { continue }
                all += 1
                let at = center + radius * p
                if abs(at.x) <= aspect, abs(at.y) <= 1 { inside += 1 }
            }
        }
        return Float(inside) / Float(all)
    }

    @Test func theAimDriftsWithinItsReachAndKeepsTheFormInTheFrame() {
        let dt: Float = 1.0 / 30
        var centered = 0
        var frames = 0
        var leastInFrame: Float = 1
        var largestStep: Float = 0
        var largestTurn: Float = 0
        var farthest = SIMD2<Float>.zero
        var body = FormBody(seed: 1)
        var last = body.advance(dt: dt).aim
        var lastStep = SIMD2<Float>.zero
        for seed in UInt32(1)...8 {
            // A new track each 10 minutes: its drift starts where the last one was.
            body.reseed(seed)
            for _ in 0..<Int(600 / dt) {
                let aim = body.advance(dt: dt).aim
                farthest = simd_max(farthest, simd_abs(aim))
                largestStep = max(largestStep, simd_length(aim - last))
                if frames > 0 { largestTurn = max(largestTurn, simd_length(aim - last - lastStep)) }
                lastStep = aim - last
                last = aim
                frames += 1
                if simd_length(aim) <= 0.1 { centered += 1 }
                if frames % 300 == 0 {
                    leastInFrame = min(
                        leastInFrame, Self.inFrame(aim: aim, radius: CameraFloor.fill))
                }
            }
        }
        #expect(farthest.x <= FormBody.reach.x + 1e-5 && farthest.y <= FormBody.reach.y + 1e-5)
        let share = Float(centered) / Float(frames)
        // The center is one place among others: passed through, not rested in.
        #expect(share > 0.01 && share < 0.1, "centered \(share) of the time")
        #expect(leastInFrame > 0.9, "at least \(leastInFrame) of the ball in the frame")
        // Slow: at 30 fps no faster than the drift itself, 0.0023 frame halves a frame at
        // most, a new track included, and its speed changes by under 0.0015 a frame there.
        #expect(largestStep < 0.0025, "\(largestStep) frame halves in a frame")
        #expect(largestTurn < 0.0015, "the step changed by \(largestTurn) in a frame")
    }

    /// With the director turned off, the renderer's copy of the body eases to the neutral
    /// frame: the aim from rest, as slowly as the drift's own pace allows, and back on again.
    @Test func turningTheDirectorOffEasesTheBodyOut() {
        let far = FormBody.Frame(aim: FormBody.reach, nearer: 1, softness: 1, hardness: 1)
        var follow = FormBody.Follow(shown: far)
        var last = far
        var firstStep: Float?
        var largestStep: Float = 0
        var largestOther: Float = 0
        for _ in 0..<(8 * 60) {
            let shown = follow.step(toward: .neutral, dt: 1.0 / 60)
            let step = simd_length(shown.aim - last.aim)
            if firstStep == nil { firstStep = step }
            largestStep = max(largestStep, step)
            largestOther = max(
                largestOther, abs(shown.nearer - last.nearer), abs(shown.softness - last.softness),
                abs(shown.hardness - last.hardness))
            last = shown
        }
        #expect(firstStep! < 2e-4, "starts at \(firstStep!) a frame")
        // Under 0.17 frame halves a second at 60 fps.
        #expect(largestStep < 0.0029, "\(largestStep) frame halves in a frame")
        #expect(largestOther < 0.005)
        #expect(simd_length(last.aim) < 0.01 && last.nearer < 0.15 && last.softness < 0.15)
    }

    /// The fill the floor frames the flock at: on calm music up to 2 of the half height by
    /// the showing's nearness; on music that isn't calm up to `notCalmFill` by how hard the
    /// showing's edge is, a soft one whole; and back to the whole ball while the count's fog
    /// stays over what's allowed.
    @Test func theFillIsNearerByTheMusicAndGivesWayToFog() {
        var floor = CameraFloor()
        #expect(floor.fill(nearer: 0, calm: 1, hardness: 1) == CameraFloor.fill)
        #expect(floor.fill(nearer: 1, calm: 0, hardness: 0) == CameraFloor.fill)
        #expect(abs(floor.fill(nearer: 0, calm: 0, hardness: 1) - CameraFloor.notCalmFill) < 1e-5)
        #expect(abs(floor.fill(nearer: 1, calm: 0.5, hardness: 0) - 1.45) < 1e-5)
        #expect(abs(floor.fill(nearer: 1, calm: 1, hardness: 1) - 2) < 1e-5)
        for _ in 0..<(3 * 60) { floor.heed(fog: 0.95, calm: 1, dt: 1.0 / 60) }
        #expect(abs(floor.fill(nearer: 1, calm: 1, hardness: 1) - CameraFloor.fill) < 1e-5)
        #expect(abs(floor.fill(nearer: 0, calm: 0, hardness: 1) - CameraFloor.fill) < 1e-5)
        for _ in 0..<(3 * 60) { floor.heed(fog: 0, calm: 1, dt: 1.0 / 60) }
        #expect(abs(floor.fill(nearer: 1, calm: 1, hardness: 1) - 2) < 1e-5)
    }

    /// Over many showings the bound's edge is drawn from hard to soft, hard the rarer, and how
    /// much nearer the floor frames the flock from none to all; each showing's values are eased
    /// to, never jumped to.
    @Test func eachShowingDrawsAnEdgeAndANearnessHardTheRarer() {
        var body = FormBody(seed: 3)
        var softness: [Float] = []
        var nearer: [Float] = []
        let showings = 200
        var last = body.advance(dt: 1.0 / 60)
        var largestStep: Float = 0
        for _ in 0..<showings {
            body.draw()
            var frame = last
            // Twenty seconds a showing, the eases' end read as its value.
            for _ in 0..<(20 * 60) {
                frame = body.advance(dt: 1.0 / 60)
                largestStep = max(largestStep, abs(frame.softness - last.softness))
                last = frame
            }
            softness.append(frame.softness)
            nearer.append(frame.nearer)
        }
        let hard = softness.filter { $0 < FormBody.hardUnder }.count
        #expect(
            softness.min()! < 0.05 && softness.max()! > 0.95,
            "\(softness.min()!) to \(softness.max()!)")
        #expect(hard > showings / 5 && hard < 2 * showings / 5, "\(hard) hard of \(showings)")
        #expect(nearer.min()! < 0.05 && nearer.max()! > 0.95)
        #expect(largestStep < 0.005, "softness moved \(largestStep) in a frame")
    }

    /// About one showing in ten keeps the bound's hard wall, with no band (ADR 0346), whatever
    /// its softness, and the band eases in and out, never jumping. Measured 0.09 over 400
    /// showings; drawing the band at even odds (`wallShare` 0.5) puts it near 0.5.
    @Test func aShowingRarelyKeepsTheHardWall() {
        var body = FormBody(seed: 5)
        var walls = 0
        let showings = 400
        var last = body.advance(dt: 1.0 / 60)
        var largestStep: Float = 0
        for _ in 0..<showings {
            body.draw()
            for _ in 0..<(20 * 60) {
                let frame = body.advance(dt: 1.0 / 60)
                largestStep = max(largestStep, abs(frame.band - last.band))
                last = frame
            }
            if last.band < 0.05 { walls += 1 }
        }
        let share = Float(walls) / Float(showings)
        #expect(share > 0.04 && share < 0.16, "\(walls) walls of \(showings)")
        #expect(largestStep < 0.005, "the band moved \(largestStep) in a frame")
    }

    /// The flock's parts conserve its bound's volume: one bound whole, each part's at its
    /// share apart, and between them never more than the whole one's.
    @Test func thePartsConserveTheBoundsVolume() {
        for parts: Float in [2, 2.5, 3] {
            var frame = FormBody.Frame()
            frame.parts = parts
            for apart in stride(from: Float(0), through: 1, by: 0.25) {
                frame.apart = apart
                let scale = FormBody.scale(frame)
                #expect(scale <= 1 && scale >= pow(parts, -1.0 / 3) - 1e-5)
            }
            frame.apart = 1
            let volume = parts * pow(FormBody.scale(frame), 3)
            #expect(abs(volume - 1) < 1e-4, "\(parts) parts: \(volume) of the whole")
            frame.apart = 0
            #expect(FormBody.scale(frame) == 1)
            #expect(FormBody.centers(frame).allSatisfy { simd_length($0) == 0 })
        }
    }

    /// A seed's showings split the same way each time, another seed's differently; some
    /// showings stay whole, the others drift apart and merge again, never jumping.
    @Test func eachSeedSplitsItsShowingsAlike() {
        func run(_ seed: UInt32) -> [Float] {
            var body = FormBody(seed: seed)
            var aparts: [Float] = []
            for _ in 0..<40 {
                body.draw()
                var most: Float = 0
                for _ in 0..<(60 * 2) { most = max(most, body.advance(dt: 0.5).apart) }
                aparts.append(most)
            }
            return aparts
        }
        let once = run(5)
        #expect(once == run(5))
        #expect(once != run(6))
        let whole = once.filter { $0 < 0.01 }.count
        #expect(whole > 5 && whole < 30, "\(whole) of 40 showings whole")
        #expect(once.max()! > 0.9)
        var body = FormBody(seed: 5)
        body.draw()
        var last = body.advance(dt: 1.0 / 60)
        var largest: Float = 0
        for _ in 0..<(60 * 60) {
            let frame = body.advance(dt: 1.0 / 60)
            largest = max(largest, abs(frame.apart - last.apart), simd_length(frame.way - last.way))
            last = frame
        }
        #expect(largest < 0.005, "the parts moved \(largest) in a frame")
    }

    /// The edge swings with the music (ADR 0330): a quiet stretch pushes the edge softer and
    /// a loud one harder, each eased over seconds, not in a frame; Edge Swing scales the push
    /// on a showing's softness, and at 0 leaves it to the bit.
    @Test func theEdgeSwingsWithTheMusic() {
        var body = FormBody(seed: 3)
        body.draw()
        let dt: Float = 1.0 / 60
        var largestStep: Float = 0
        var last = body.advance(dt: dt, intensity: 0.1).swing
        for _ in 0..<(60 * 8) {
            let swing = body.advance(dt: dt, intensity: 0.1).swing
            largestStep = max(largestStep, abs(swing - last))
            last = swing
        }
        #expect(last > 0.6, "a quiet stretch pushed the edge \(last)")
        for _ in 0..<(60 * 16) {
            let swing = body.advance(dt: dt, intensity: 0.95).swing
            largestStep = max(largestStep, abs(swing - last))
            last = swing
        }
        #expect(last < -0.6, "a loud stretch pushed the edge \(last)")
        #expect(largestStep < 0.02, "the push stepped \(largestStep) in a frame")
        #expect(FormBody.swung(0.3, swing: 1, by: 1) > 0.3)
        #expect(FormBody.swung(0.3, swing: -1, by: 0.5) < 0.3)
        #expect(FormBody.swung(0.3, swing: 1, by: 0) == 0.3)
    }

    /// Calm music keeps its edge (ADR 0374): on music the director reads as calm a low
    /// intensity pushes the edge not at all, on music partly calm less than on hard music,
    /// which takes the whole push. Fails if the push ignores the calm.
    @Test func calmMusicKeepsItsEdge() {
        func pushed(calm: Float) -> Float {
            var body = FormBody(seed: 3)
            body.draw()
            var swing: Float = 0
            for _ in 0..<(60 * 8) {
                swing = body.advance(dt: 1.0 / 60, intensity: 0.1, calm: calm).swing
            }
            return swing
        }
        let calm = pushed(calm: 0.8)
        let partly = pushed(calm: 0.6)
        let hard = pushed(calm: 0.1)
        #expect(calm == 0, "calm music pushed the edge \(calm)")
        #expect(partly > 0 && partly < hard, "partly calm \(partly), hard \(hard)")
        #expect(hard > 0.6, "hard music pushed the edge \(hard)")
    }
}
