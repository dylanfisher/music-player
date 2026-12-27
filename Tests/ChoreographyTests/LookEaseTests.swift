import Foundation
import TestSupport
import Testing

@testable import Choreography

/// How a change of look eases (ADR 0439): a slow start, a floor on its length, the director's
/// own cuts kept as they were, and the organic treatment's whole-figure framing eased.
@Suite(.largeStack) struct LookEaseTests {
    static let fps: Float = 60

    /// The share's slope and curvature are 0 at the start: a hundredth of the way in, it has
    /// eased about ten millionths, where smoothstep had eased three ten-thousandths.
    @Test func theEaseStartsAtZeroSlope() {
        #expect(LookEase.share(0.01, slow: true) < 1e-5)
        #expect(LookEase.share(0.5, slow: true) == 0.5)
        #expect(LookEase.share(1, slow: true) == 1)
        // Doubling a small x multiplies the share by about 8: it starts as a cube.
        let ratio = LookEase.share(0.02, slow: true) / LookEase.share(0.01, slow: true)
        #expect(ratio > 7.5 && ratio < 8.1, "\(ratio)")
    }

    /// A change's shape and palette leave the old look nearly whole over its first fifth,
    /// and reach the new one at its end.
    @Test func aChangeStartsGently() {
        var looks = LookDirector()
        var random = SeededRandom(seed: 3)
        looks.change(
            .section, traits: .neutral, fixed: nil, over: 4, random: &random)
        for _ in 0..<Int(0.2 * 4 * Self.fps) { looks.step(dt: 1 / Self.fps) }
        #expect(looks.eased < 0.06, "\(looks.eased)")
        #expect(looks.paletteShare < 0.06 || looks.paletteShare == 1, "\(looks.paletteShare)")
        for _ in 0..<Int(4 * Self.fps) { looks.step(dt: 1 / Self.fps) }
        #expect(looks.eased == 1)
    }

    /// At Look Ease 0 the ease is smoothstep, as before: exactly.
    @Test func lookEaseZeroEasesAsBefore() {
        for x: Float in [0, 0.1, 0.25, 0.5, 0.9, 1] {
            #expect(LookEase.share(x, slow: false) == x * x * (3 - 2 * x))
        }
        var director = Director(seed: 2)
        var base = TuningValues()
        // Kept to its own length, not assembled over bars (ADR 0553), here and below.
        (base[.lookEase], base[.lookBlend]) = (0, 0)
        director.changeLook(.section, over: 1, base: base)
        #expect(director.looks.seconds == 1)
        #expect(!director.looks.slowStart)
    }

    /// A section's change over a beat lasts at least 3 s and 8 beats; at Look Ease 2, twice.
    @Test func theEaseHasAFloor() {
        let beat = BeatClock.defaultSeconds
        for (lever, least) in [(1.0, max(3, 8 * beat)), (2.0, 2 * max(3, 8 * beat))] {
            var director = Director(seed: 2)
            var base = TuningValues()
            (base[.lookEase], base[.lookBlend]) = (lever, 0)
            // Nor a mingle whose length the music leads (ADR 0639).
            base[.formSpread] = 0
            for reason in [LookDirector.Reason.section, .cut, .share, .drift, .recall] {
                director.changeLook(reason, over: beat, base: base)
                #expect(director.looks.seconds == least, "\(reason) at \(lever)")
                #expect(director.looks.slowStart)
            }
            // A change longer than the floor keeps its length.
            director.changeLook(.drift, over: 20, base: base)
            #expect(director.looks.seconds == 20)
        }
    }

    /// A drop's burst, a drop's zoom gathering onto its dense look, and N keep the length
    /// their caller gives; a takeover's ordinary gather is floored.
    @Test func aDropsChangeStaysHard() {
        var director = Director(seed: 2)
        let base = TuningValues()
        director.changeLook(.burst, over: 0, base: base, takeover: false)
        #expect(director.looks.seconds == 0)
        director.changeLook(.burst, over: 0.5, base: base, takeover: false)
        #expect(director.looks.seconds == 0.5)
        director.changeLook(.gather, over: 0.5, base: base, among: DropMoves.dense)
        #expect(director.looks.seconds == 0.5)
        director.changeLook(.hand, over: 0.5, base: base)
        #expect(director.looks.seconds == 0.5)
        director.changeLook(.gather, over: 0.5, base: base)
        #expect(director.looks.seconds > 0.5)
    }

    /// After a comeback a change of look ran in two beats, under the floor, and at another
    /// pace from the frame the comeback came (ADR 0446). Now a floored change starting in one
    /// lasts the floor, set as it starts, and eases at one pace through the comeback; a burst
    /// keeps the two beats, and at Look Ease 0 every change does, as before.
    @Test func aComebacksChangeKeepsTheFloor() {
        let beat = BeatClock.defaultSeconds
        var director = Director(seed: 2)
        var base = TuningValues()
        (base[.lookEase], base[.lookBlend]) = (1, 0)
        director.comebackAim = 1
        director.changeLook(.section, over: 20, base: base)
        #expect(director.looks.seconds == max(3, 8 * beat))
        #expect(LookEase.comebackCap(director.looks, beat, base) == nil)
        var looks = director.looks
        var paces: Set<Float> = []
        for frame in 0..<Int(2 * Self.fps) {
            let before = looks.progress
            let cap = frame < Int(Self.fps) ? LookEase.comebackCap(looks, beat, base) : nil
            looks.step(dt: 1 / Self.fps, fastest: cap)
            paces.insert(((looks.progress - before) * 1e4).rounded())
        }
        #expect(paces.count == 1, "\(paces)")
        director.changeLook(.burst, over: 3, base: base, takeover: false)
        #expect(director.looks.seconds == 3)
        #expect(LookEase.comebackCap(director.looks, beat, base) == 2 * beat)
        base[.lookEase] = 0
        director.changeLook(.section, over: 20, base: base)
        #expect(director.looks.seconds == 20)
        #expect(LookEase.comebackCap(director.looks, beat, base) == 2 * beat)
    }

    /// The panel's change of look is floored too.
    @Test func thePanelsChangeIsFloored() {
        var director = Director(seed: 2)
        var base = TuningValues()
        base[.formation] = Double(Formation.allCases.firstIndex(of: .sphere)!)
        director.holdFixedLook(over: 1, base: base)
        #expect(director.looks.seconds == max(3, 8 * BeatClock.defaultSeconds))
    }

    /// A change from a figure read whole (the torus knot) to a look the treatment leaves
    /// alone moved its cover and thickness a third of their ranges in a frame; now no frame
    /// moves either more than 2% of it.
    @Test func theWholeFiguresFramingEases() {
        var organic = ShapeOrganic(seed: 5)
        organic.draw(for: .torusKnot)
        var last = organic.advance(
            ShapeOrganicTests.moment(0, dt: 1 / Self.fps), formation: .torusKnot)
        for index in 1..<120 {
            last = organic.advance(
                ShapeOrganicTests.moment(index, dt: 1 / Self.fps), formation: .torusKnot)
        }
        var worst: (cover: Float, thickness: Float) = (0, 0)
        for index in 120..<180 {
            let frame = organic.advance(
                ShapeOrganicTests.moment(index, dt: 1 / Self.fps), formation: .cells,
                mix: ShapeMix(.torusKnot))
            worst.cover = max(worst.cover, abs(frame.c.x - last.c.x))
            worst.thickness = max(
                worst.thickness, abs(frame.c.z - last.c.z) / max(last.c.z, 1e-3))
            last = frame
        }
        #expect(worst.cover < 0.02, "\(worst)")
        #expect(worst.thickness < 0.02, "\(worst)")
    }

    /// A new showing draws the flow's way along the form again; turned round in a frame, every
    /// particle on the form reversed at once. Now no frame moves the flow more than 5% of its
    /// size, over eight seeds' redraws.
    @Test func theFlowTurnsRoundOverTime() {
        for seed: UInt32 in 1...8 {
            var organic = ShapeOrganicTests.showing(.helix, seed: seed, seconds: 1)
            var last = organic.advance(
                ShapeOrganicTests.moment(60, dt: 1 / Self.fps), formation: .helix
            ).d.x
            organic.draw(for: .helix)
            var (largest, size): (Float, Float) = (0, abs(last))
            for index in 61..<180 {
                let flow = organic.advance(
                    ShapeOrganicTests.moment(index, dt: 1 / Self.fps), formation: .helix
                ).d.x
                (largest, size) = (max(largest, abs(flow - last)), max(size, abs(flow)))
                last = flow
            }
            #expect(largest <= 0.05 * size, "seed \(seed): \(largest) of \(size)")
        }
    }
}
