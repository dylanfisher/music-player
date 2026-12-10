import Foundation
import Testing

@testable import VisualizerCorpus

/// The flashes found in light grids and matched to the director's causes (ADR 0273).
struct FlickerTests {
    static let fps = 60.0

    /// A grid at `level`, with `lit` of its cells, from the top left, at `bright` instead.
    static func grid(_ level: Float, bright: Float? = nil, cells lit: Int = 0) -> LightGrid {
        var luminance = [Float](repeating: level, count: LightGrid.cells)
        if let bright { for index in 0..<lit { luminance[index] = bright } }
        return LightGrid(luminance: luminance, lit: 0, white: 0)
    }

    /// The flashes of `frames` grids given by `at`.
    static func flashes(_ frames: Int, _ at: (Int) -> LightGrid) -> [Flash] {
        var finder = FlashFinder(framesPerSecond: fps)
        for frame in 0..<frames { finder.add(at(frame), seconds: Double(frame + 1) / fps) }
        return finder.flashes()
    }

    @Test func aWholeFrameBlinkIsOneFlash() {
        let flashes = Self.flashes(60) { (20...22).contains($0) ? Self.grid(0.5) : Self.grid(0.05) }
        #expect(flashes.count == 1)
        #expect(flashes.first?.share == 1)
        #expect(flashes.first?.bright == true)
        #expect(abs((flashes.first?.peak ?? 0) - 21.0 / Self.fps) < 2 / Self.fps)
    }

    @Test func aSlowSwellASmallSwingAndAFewCellsAreNoFlash() {
        // Up and back down over two seconds: a swell.
        let swell = Self.flashes(240) { Self.grid(0.05 + 0.4 * Float(sin(Double($0) / 240 * .pi))) }
        #expect(swell.isEmpty)
        let small = Self.flashes(60) { $0 % 4 == 0 ? Self.grid(0.12) : Self.grid(0.05) }
        #expect(small.isEmpty)
        // Under the share of cells WCAG's area asks for.
        let few = Self.flashes(60) {
            $0 % 6 == 0 ? Self.grid(0.05, bright: 0.6, cells: 40) : Self.grid(0.05)
        }
        #expect(few.isEmpty)
    }

    @Test func aBrightPictureDoesntFlashAtTheTop() {
        // Both sides of each change over 0.8: WCAG counts no flash.
        let flashes = Self.flashes(60) { $0 % 6 < 3 ? Self.grid(0.95) : Self.grid(0.82) }
        #expect(flashes.isEmpty)
    }

    static func flash(_ seconds: Double, share: Double = 1) -> Flash {
        Flash(
            start: seconds, end: seconds, peak: seconds, share: share, left: 0, right: 63,
            top: 0, bottom: 35, swing: 0.3, bright: true)
    }

    static func cause(
        _ kind: Cause.Kind, _ start: Double, _ end: Double? = nil, _ detail: String = ""
    )
        -> Cause
    {
        Cause(start: start, end: end ?? start, kind: kind, detail: detail)
    }

    @Test func aFlashWithACausePassesAtAnyRate() {
        // Ten frame-wide flashes a second, each on a cut.
        let times = (0..<20).map { 1 + Double($0) / 10 }
        let result = FlickerTest.run(
            times.map { Self.flash($0 + 0.02) }, causes: times.map { Self.cause(.camera, $0) })
        #expect(result.uncaused.isEmpty)
        #expect(result.failures.isEmpty)
    }

    @Test func threeUncausedInASecondFailTheRun() {
        let result = FlickerTest.run(
            [1.0, 1.3, 1.6, 5.0].map { Self.flash($0) }, causes: [Self.cause(.camera, 5)])
        #expect(result.uncaused.count == 3)
        #expect(result.failures.count == 1)
        #expect(result.failures.first?.count == 3)
        #expect(result.failures.first?.start == 1.0)
        // Two in a second are findings, not a failure.
        #expect(FlickerTest.run([1.0, 1.5].map { Self.flash($0) }, causes: []).failures.isEmpty)
    }

    @Test func aCauseMustBeNearInTime() {
        let late = FlickerTest.run([Self.flash(2)], causes: [Self.cause(.camera, 1)])
        #expect(late.uncaused.count == 1)
        let early = FlickerTest.run([Self.flash(1)], causes: [Self.cause(.camera, 1.5)])
        #expect(early.uncaused.count == 1)
    }

    @Test func aShockCoversASmallFlashOnlyAndOnlyOne() {
        let shock = Self.cause(.shock, 1, nil, "mid 0.50")
        #expect(FlickerTest.run([Self.flash(1.05, share: 0.1)], causes: [shock]).uncaused.isEmpty)
        #expect(
            FlickerTest.run([Self.flash(1.05, share: 0.6)], causes: [shock]).uncaused.count == 1)
        let two = FlickerTest.run(
            [Self.flash(1.03, share: 0.1), Self.flash(1.1, share: 0.1)], causes: [shock])
        #expect(two.uncaused.count == 1)
    }

    @Test func theStrobeCoversAFrameWideFlashOnlyOnAnOnset() {
        let strobe = Self.cause(.strobe, 0, 10, "1.50")
        let hit = Self.cause(.hit, 2, nil, "0.20")
        // Frame-wide, past a soft hit's own reach: the strobe covers it on the hit.
        let onBeat = FlickerTest.run([Self.flash(2.05)], causes: [strobe, hit])
        #expect(onBeat.uncaused.isEmpty)
        #expect(onBeat.matches.first?.cause?.hasPrefix("strobe on hit") == true)
        // The same flash off the beat has no cause, strobe or not.
        #expect(FlickerTest.run([Self.flash(3)], causes: [strobe, hit]).uncaused.count == 1)
        // Without the strobe, the soft hit can't cover the whole frame.
        #expect(FlickerTest.run([Self.flash(2.05)], causes: [hit]).uncaused.count == 1)
    }

    @Test func aTakeoverCoversItsArrivalNotAllItLasts() {
        let takeover = Self.cause(.takeover, 2, 30, "cloud 1.00")
        #expect(FlickerTest.run([Self.flash(2.4)], causes: [takeover]).uncaused.isEmpty)
        #expect(FlickerTest.run([Self.flash(15)], causes: [takeover]).uncaused.count == 1)
        #expect(FlickerTest.run([Self.flash(30.5)], causes: [takeover]).uncaused.isEmpty)
    }

    /// Round 1's track 10 at 5:04: the frame lit on each beat and falling between, while the
    /// pump drives the brightness. Each flash is the pump's, a cut's still the cut's, and one
    /// off the beat stays uncaused.
    @Test func thePumpCoversItsBeatsFlashesAndNothingElse() {
        let ticks = stride(from: 1.0, through: 5.0, by: 0.5).map {
            Self.cause(.pump, $0, nil, "0.45")
        }
        let cut = Self.cause(.camera, 3)
        let flashes = stride(from: 1.0, through: 5.0, by: 0.5).flatMap {
            [Self.flash($0 + 0.017, share: 0.45), Self.flash($0 + 0.27, share: 0.4)]
        }
        let result = FlickerTest.run(flashes + [Self.flash(6)], causes: ticks + [cut])
        #expect(result.uncaused.map(\.peak) == [6])
        #expect(result.pumped.count == flashes.count - 1)
        #expect(result.matches.first { $0.flash.peak == 3.017 }?.cause?.hasPrefix("camera") == true)
    }

    /// Uncaused flashes evenly spaced, as on a timer (round 1: 12, 14 and 16 s on track 10's
    /// clip), are named apart and stay uncaused; uneven ones aren't on a timer.
    @Test func evenlySpacedUncausedFlashesAreOnATimer() {
        let timed = [1.27, 3.17, 5.08, 6.98, 8.88].map { Self.flash($0) }
        let loose = [10.0, 10.9, 12.4, 12.9].map { Self.flash($0) }
        let result = FlickerTest.run(timed + loose, causes: [])
        #expect(result.timers.map(\.peak) == timed.map(\.peak))
        #expect(result.uncaused.count == timed.count + loose.count)
        #expect(FlickerTest.run(Array(timed.prefix(3)), causes: []).timers.isEmpty)
    }

    @Test func aLookEasingInCoversNothing() {
        let look = Self.cause(.look, 1, 4, "rings/tracer")
        #expect(FlickerTest.run([Self.flash(2)], causes: [look]).uncaused.count == 1)
    }
}
