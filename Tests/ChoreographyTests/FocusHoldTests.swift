import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The director holding the focus figure in its band (99u2 slice 5, ADR 0271): under the floor
/// it gathers, over the ceiling it opens, inside it and at a Focus hold of 0 it changes
/// nothing, it gives way to what owns the picture, and its loop with the picture doesn't swing.
@Suite(.largeStack) struct FocusHoldTests {
    static let fps = 10.0
    static let dt = Float(1 / fps)

    /// A frame of a run: the direction and the hold's lean as shown.
    struct Frame {
        var direction: Direction
        var shown: Float
    }

    /// The director over `source` for `seconds`, the count giving it the figure `gini` (nil for
    /// none) and the lit share `lit`, at a Focus hold of `strength`.
    static func run(
        _ seconds: Double, gini: Float?, strength: Double = 1, lit: Float? = nil,
        base: TuningValues = TuningValues(), source: (Double) -> LiveFeatures
    ) -> [Frame] {
        var director = Director(seed: 3)
        director.startTrack(nil, seed: 3)
        var base = base
        base[.focusHold] = strength
        // A composition holds dark round the body, so it lets the calm push go (ADR 0523).
        base[.ikebana] = 0
        let focus = gini.map { FocusFigure(gini: $0, dark: 0.5, compact: 0.5) }
        var frames: [Frame] = []
        for index in 0..<Int(seconds * fps) {
            let direction = director.step(
                features: source(Double(index) / fps), occupancy: nil, lit: lit, dt: dt,
                base: base, focus: focus)
            frames.append(Frame(direction: direction, shown: director.focusHold.shown))
        }
        return frames
    }

    /// On a hard signal, a figure under the floor takes spread off and adds to the orbs' pull,
    /// against the same run at a Focus hold of 0. Fails if the gathering's sign is turned
    /// (`let gather = max(-shown, 0)` in `FocusHold.apply`).
    @Test func underTheFloorAHardFlockGathers() {
        let held = Self.run(40, gini: 0.22, source: DirectorTests.hard)
        let plain = Self.run(40, gini: 0.22, strength: 0, source: DirectorTests.hard)
        var gathered = 0
        for (with, without) in zip(held, plain) {
            #expect(with.shown >= 0)
            #expect(with.direction.spread <= without.direction.spread)
            #expect(with.direction.orbAttraction >= without.direction.orbAttraction)
            if with.shown > 0.5
                && with.direction.orbAttraction > 1.4 * without.direction.orbAttraction
            {
                gathered += 1
            }
        }
        #expect(gathered > 0, "the hold never gathered")
    }

    /// On a calm signal whose frame is lit at 0.7, under the panel's 0.8, a figure under the
    /// floor lowers the lit share held, so the push that spreads the flock to fill the frame
    /// lets go instead of growing, and the banks between dense and sparse strengthen. Fails if
    /// the calm push ignores the hold (`let target = base.float(.litShare)` in
    /// `Ambience.step`).
    @Test func underTheFloorACalmFieldGathers() {
        let held = Self.run(50, gini: 0.22, lit: 0.7, source: DirectorTests.ambient)
        let plain = Self.run(50, gini: 0.22, strength: 0, lit: 0.7, source: DirectorTests.ambient)
        let (with, without) = (held.last!.direction.ambience, plain.last!.direction.ambience)
        #expect(with.fill < without.fill - 0.3, "fill \(with.fill) against \(without.fill)")
        #expect(with.reach < without.reach, "reach \(with.reach) against \(without.reach)")
        #expect(with.bank > without.bank, "banks \(with.bank) against \(without.bank)")
    }

    /// One small object alone opens up: on a hard signal more spread and a weaker pull; on a
    /// calm one lit at 0.85, over the panel's 0.8, the push grows to fill a higher share. Fails
    /// if the ceiling is never passed (`let over: Float = 0` in `FocusHold.asked`).
    @Test func overTheCeilingTheObjectGainsSurroundings() {
        let held = Self.run(40, gini: 0.99, source: DirectorTests.hard)
        let plain = Self.run(40, gini: 0.99, strength: 0, source: DirectorTests.hard)
        var opened = 0
        for (with, without) in zip(held, plain) {
            #expect(with.shown <= 0)
            #expect(with.direction.spread >= without.direction.spread)
            #expect(with.direction.orbAttraction <= without.direction.orbAttraction)
            if with.shown < -0.5 { opened += 1 }
        }
        #expect(opened > 0, "the hold never opened")
        let calm = Self.run(50, gini: 0.99, lit: 0.85, source: DirectorTests.ambient)
        let still = Self.run(50, gini: 0.99, strength: 0, lit: 0.85, source: DirectorTests.ambient)
        let (with, without) = (calm.last!.direction.ambience, still.last!.direction.ambience)
        #expect(with.fill > without.fill + 0.3, "fill \(with.fill) against \(without.fill)")
    }

    /// Inside the band, on a calm and a hard signal, every value of the direction is the one at
    /// a Focus hold of 0. Fails if the floor's lean isn't held at 0 over it
    /// (`let under = min((band.lowerBound - gini) / gatherSpan, 1)` in `FocusHold.asked`).
    @Test func insideTheBandNothingMoves() {
        for source in [DirectorTests.hard, DirectorTests.ambient] {
            let held = Self.run(20, gini: 0.6, lit: 0.7, source: source)
            let plain = Self.run(20, gini: 0.6, strength: 0, lit: 0.7, source: source)
            #expect(zip(held, plain).allSatisfy { $0.direction == $1.direction })
        }
    }

    /// At a Focus hold of 0 a figure under the floor changes no value of the direction from
    /// the run with no figure at all, which is the director before the hold. Fails if the
    /// strength doesn't scale the lean (`let target = max(strength, 0.1) * …` in
    /// `FocusHold.step`).
    @Test func atNoStrengthTheDirectionIsTheOldOne() {
        for source in [DirectorTests.hard, DirectorTests.ambient] {
            let off = Self.run(20, gini: 0.22, strength: 0, lit: 0.7, source: source)
            let blind = Self.run(20, gini: nil, lit: 0.7, source: source)
            #expect(zip(off, blind).allSatisfy { $0.direction == $1.direction })
            #expect(off.allSatisfy { $0.shown == 0 })
        }
    }

    /// A stand-in picture whose figure follows the hold's lean over `pictureSeconds`, read by
    /// a count every half second that arrives a count late: the figure starts at `start` and a
    /// whole lean moves it by `reach`. Returns the lean shown and the figure, a step each.
    static func loop(start: Float, reach: Float, pictureSeconds: Float) -> [(Float, Float)] {
        let countSeconds: Float = 0.5
        var hold = FocusHold()
        var picture = start
        var counted: [Float] = [start, start]
        var sinceCount: Float = 0
        var steps: [(Float, Float)] = []
        let dt: Float = 1 / 30
        for _ in 0..<Int(600 / dt) {
            picture += (start + reach * hold.shown - picture) * SongCues.share(dt, pictureSeconds)
            sinceCount += dt
            if sinceCount >= countSeconds {
                sinceCount -= countSeconds
                counted = [counted[1], picture]
            }
            hold.step(counted[0], dt: dt, strength: 1, yielding: 0)
            steps.append((hold.shown, picture))
        }
        return steps
    }

    /// The push changes the figure, which changes the push. With a picture that answers the
    /// lean late, as the spread does over seconds and the calm push over a minute, the lean
    /// may pass where it settles while the picture catches up, but each swing back is under
    /// half the one before, it settles, it never turns from gathering to opening, and the
    /// figure ends nearer the band; for a field under the floor and an object over the
    /// ceiling. Fails if the floor's lean is all or nothing (`let under = (band.lowerBound -
    /// gini) > 0 ? Float(1) : 0` in `FocusHold.asked`).
    @Test func theLoopWithThePictureDoesNotSwing() {
        for (start, reach) in [(Float(0.22), Float(0.3)), (0.99, 0.08)] {
            for pictureSeconds: Float in [5, 60] {
                let steps = Self.loop(start: start, reach: reach, pictureSeconds: pictureSeconds)
                let label = "start \(start), picture \(pictureSeconds) s"
                let leans = steps.map(\.0)
                #expect(leans.allSatisfy { start < 0.5 ? $0 >= 0 : $0 <= 0 }, "\(label)")
                // The lean at each turn of its course, and the swings between them.
                var turns: [Float] = []
                var rising: Bool?
                for (a, b) in zip(leans, leans.dropFirst()) where abs(b - a) > 1e-6 {
                    if let was = rising, was != (b > a) { turns.append(a) }
                    rising = b > a
                }
                let swings = zip(turns, turns.dropFirst()).map { abs($1 - $0) }
                for (first, next) in zip(swings, swings.dropFirst()) {
                    #expect(next < 0.5 * first, "\(label): swings \(swings.prefix(4))")
                }
                let last = leans.suffix(60 * 30)
                #expect(last.max()! - last.min()! < 0.005, "\(label): still moving")
                let figure = steps.last!.1
                #expect(
                    start < 0.5 ? figure > start + 0.05 : figure < start - 0.01,
                    "\(label): \(figure)")
            }
        }
    }

    /// It gives way, wholly, to a takeover, a field, a macro-event, a drop's move or lead-in
    /// and a burst's beats; while it does, the lean holds where it was, and after, it comes
    /// back over seconds. While a mingle runs it holds still: the lean doesn't move. Fails if
    /// a burst's beats are left out (`let burst: Float = 0` in `FocusHold.yielding`).
    @Test func itGivesWayToWhatOwnsThePicture() {
        func yielding(
            takeover: Float = 0, field: Float = 0, macro: Float = 0, dropMove: Float = 0,
            leadIn: Float = 0, beatsSinceBurst: Float = .infinity
        ) -> Float {
            FocusHold.yielding(
                takeover: takeover, field: field, macro: macro, dropMove: dropMove,
                leadIn: leadIn, beatsSinceBurst: beatsSinceBurst)
        }
        #expect(yielding() == 0)
        #expect(yielding(beatsSinceBurst: CameraCuts.afterBurstBeats + 1) == 0)
        for owned in [
            yielding(takeover: 1), yielding(field: 1), yielding(macro: 1),
            yielding(dropMove: 1), yielding(leadIn: 1), yielding(beatsSinceBurst: 2),
        ] {
            #expect(owned == 1)
        }
        var hold = FocusHold()
        for _ in 0..<Int(5 * Self.fps) { hold.step(0.22, dt: Self.dt, strength: 1, yielding: 0) }
        let early = hold.lean
        for _ in 0..<Int(10 * Self.fps) {
            hold.step(0.22, dt: Self.dt, strength: 1, yielding: 0, mingles: true)
        }
        #expect(hold.lean == early, "a mingle moved the lean from \(early) to \(hold.lean)")
        for _ in 0..<Int(20 * Self.fps) { hold.step(0.22, dt: Self.dt, strength: 1, yielding: 0) }
        let lean = hold.lean
        for _ in 0..<Int(10 * Self.fps) { hold.step(0.22, dt: Self.dt, strength: 1, yielding: 1) }
        #expect(abs(hold.shown) < 1e-3, "\(hold.shown)")
        #expect(abs(hold.lean - lean) < 0.02, "the lean moved from \(lean) to \(hold.lean)")
        var largest: Float = 0
        var last = hold.shown
        for _ in 0..<Int(10 * Self.fps) {
            hold.step(0.22, dt: Self.dt, strength: 1, yielding: 0)
            largest = max(largest, abs(hold.shown - last))
            last = hold.shown
        }
        #expect(largest < 0.05, "the hold came back by \(largest) in a step")
        #expect(hold.shown > 0.5 * lean)
    }

    /// A step with no figure, a black frame's or a count not in yet, keeps the reading, so the
    /// next figure eases in from it. Fails if it starts over (`reading = nil` for no figure in
    /// `FocusHold.step`).
    @Test func aFrameWithoutAFigureKeepsTheReading() {
        var hold = FocusHold()
        for _ in 0..<Int(10 * Self.fps) { hold.step(0.6, dt: Self.dt, strength: 1, yielding: 0) }
        hold.step(nil, dt: Self.dt, strength: 1, yielding: 0)
        hold.step(0.2, dt: Self.dt, strength: 1, yielding: 0)
        let reading = hold.reading ?? 0
        #expect(reading > 0.5, "the reading restarted at \(reading)")
    }

    /// While the counts stop, the lean holds for a moment and then, its reading stale, lets
    /// go. Fails if a stale reading still steers (`let current = reading` in
    /// `FocusHold.step`).
    @Test func aStaleReadingLetsTheLeanGo() {
        var hold = FocusHold()
        for _ in 0..<Int(30 * Self.fps) { hold.step(0.2, dt: Self.dt, strength: 1, yielding: 0) }
        let lean = hold.lean
        for _ in 0..<Int(1 * Self.fps) { hold.step(nil, dt: Self.dt, strength: 1, yielding: 0) }
        #expect(abs(hold.lean - lean) < 0.02, "the lean moved from \(lean) to \(hold.lean)")
        for _ in 0..<Int(40 * Self.fps) { hold.step(nil, dt: Self.dt, strength: 1, yielding: 0) }
        #expect(hold.lean < 0.1 * lean, "the lean held at \(hold.lean) of \(lean)")
    }

    /// The panel's Focus hold reaches the hold: 1 by default, and set to half, half the lean.
    /// Fails if the step ignores the panel (`strength: 1` in `Director.holdFocus`).
    @MainActor @Test func thePanelsFocusHoldReachesTheDirector() {
        #expect(TuningValues()[.focusHold] == 1)
        let panel = TuningPanelModel(overriding: TuningValues())
        panel.set(.focusHold, 0.5)
        var director = Director(seed: 3)
        director.startTrack(nil, seed: 3)
        let focus = FocusFigure(gini: 0.2, dark: 0.5, compact: 0.5)
        for index in 0..<Int(40 * Self.fps) {
            _ = director.step(
                features: DirectorTests.ambient(Double(index) / Self.fps), occupancy: nil,
                dt: Self.dt, base: panel.values, focus: focus)
        }
        let lean = director.focusHold.lean
        #expect(abs(lean - 0.5 * FocusHold.asked(0.2)) < 0.02, "\(lean)")
    }
}
