import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// Living idle/paused sleep state, track-seeded resting spread, and track-change haze dissolves
/// (ADR 0255).
@Suite struct IdleSleepTests {
    /// Track seeds vary across all five resting archetypes instead of collapsing into clumps,
    /// and repeat deterministically for the same seed.
    @Test func trackSeedsVaryRestingSpreadBetweenStructuredAndWideHaze() {
        let kinds = (UInt32(0)..<64).map { IdleSleep.restKind(for: $0) }
        for kind in IdleSleep.RestKind.allCases {
            let count = kinds.filter { $0 == kind }.count
            #expect(count >= 5, "only \(count) of \(kind)")
        }
        let clumps = kinds.filter { $0 == .clumps }.count
        #expect(clumps <= 21, "too many clumps: \(clumps)")
        let spreads = (UInt32(0)..<64).map { IdleSleep.restingSpread(for: $0) }
        #expect(spreads.min()! < 0.4 && spreads.max()! > 0.8)
        #expect(IdleSleep.restingSpread(for: 42) == IdleSleep.restingSpread(for: 42))
    }

    /// Idle sleep eases gently down to slow breathing motion, stays alive instead of freezing,
    /// and wakes smoothly when audio resumes.
    @Test func idleSleepBreathesSlowlyAndWakesSmoothly() {
        var sleep = IdleSleep(seed: 12)
        let dt: Float = 1 / 60
        // Enter sleep over 10 seconds.
        var frames: [IdleSleep.Frame] = []
        for _ in 0..<600 { frames.append(sleep.step(isIdle: true, dt: dt)) }
        #expect(frames.first!.depth < 0.02, "snapped into sleep: \(frames.first!.depth)")
        #expect(frames.last!.depth > 0.9, "did not reach sleep: \(frames.last!.depth)")
        #expect(
            frames.last!.speedScale < 0.4 && frames.last!.speedScale > 0.15,
            "sleep speed \(frames.last!.speedScale)")
        // Continue sleeping across a full breathing cycle: breath oscillates smoothly.
        var breaths: [Float] = []
        for _ in 0..<Int(IdleSleep.breathPeriod * 60) {
            breaths.append(sleep.step(isIdle: true, dt: dt).breath)
        }
        #expect((breaths.max() ?? 0) > 0.9 && (breaths.min() ?? 0) < -0.9)
        // Wake smoothly on the first note.
        let beforeWake = sleep.depth
        let firstWake = sleep.step(isIdle: false, dt: dt)
        #expect(beforeWake - firstWake.depth < 0.08, "woke abruptly")
        var awake = firstWake
        for _ in 0..<180 { awake = sleep.step(isIdle: false, dt: dt) }
        #expect(awake.depth < 0.05 && awake.speedScale > 0.95, "did not wake: \(awake)")
    }

    /// Sleep wakes within half a second of the music coming back, and falls asleep as slowly
    /// as ever.
    @Test func sleepWakesQuicklyAndFallsAsleepSlowly() {
        var sleep = IdleSleep(seed: 12)
        let dt: Float = 1 / 60
        for _ in 0..<30 { _ = sleep.step(isIdle: true, dt: dt) }
        #expect(sleep.depth < 0.15, "fell asleep in half a second: \(sleep.depth)")
        for _ in 0..<1200 { _ = sleep.step(isIdle: true, dt: dt) }
        for _ in 0..<30 { _ = sleep.step(isIdle: false, dt: dt) }
        #expect(sleep.depth < 0.15, "still asleep half a second after waking: \(sleep.depth)")
    }

    /// In a rest Density Drag and Bound Outline give way by the depth: a whole rest takes both
    /// to 0, an awake frame leaves them (ADRs 0477, 0462).
    @Test func aRestTakesDensityDragAndTheOutlineAway() {
        var sleep = IdleSleep(seed: 3)
        var frame = IdleSleep.Frame()
        for _ in 0..<1200 { frame = sleep.step(isIdle: true, dt: 1 / 60) }
        func applied(_ frame: IdleSleep.Frame) -> (drag: Float, outline: Float) {
            var direction = Direction(base: TuningValues())
            direction.orchestrated.densityDrag = 0.8
            direction.body.outline.amount = 0.6
            IdleSleep.apply(to: &direction, frame: frame, base: TuningValues(), loosen: 0)
            return (direction.orchestrated.densityDrag, direction.body.outline.amount)
        }
        #expect(applied(IdleSleep.Frame()) == (0.8, 0.6))
        #expect(frame.depth > 0.99)
        #expect(applied(frame).drag < 0.01 && applied(frame).outline < 0.01)
    }

    /// A track skipped while paused, from a haze's rest to the clumps', eases from one rest to
    /// the other: no value it sets jumps between frames (ADR 0266).
    @Test func aChangeOfRestWhilePausedEasesOver() {
        let haze = (UInt32(1)...).first { IdleSleep.restKind(for: $0) == .haze }!
        let clumps = (UInt32(1)...).first { IdleSleep.restKind(for: $0) == .clumps }!
        var sleep = IdleSleep(seed: haze)
        let dt: Float = 1 / 60
        var base = TuningValues()
        base[.orbAttraction] = 1
        func applied(_ frame: IdleSleep.Frame) -> [Float] {
            var direction = Direction(base: base)
            IdleSleep.apply(to: &direction, frame: frame, base: base, loosen: 0)
            return [
                direction.orbAttraction, direction.cameraDistance, direction.topSpeed,
                direction.flowSpeed, direction.orbSpin, direction.swarm.cells,
                direction.swarm.gravity, direction.swarm.wave,
            ]
        }
        for _ in 0..<1200 { _ = sleep.step(isIdle: true, dt: dt) }
        var last = applied(sleep.step(isIdle: true, dt: dt))
        sleep.trackChanged(seed: clumps, hadTrack: false)
        var steepest: Float = 0
        for _ in 0..<600 {
            let now = applied(sleep.step(isIdle: true, dt: dt))
            for (was, value) in zip(last, now) { steepest = max(steepest, abs(value - was)) }
            last = now
        }
        #expect(steepest < 0.05, "a value jumped \(steepest) in a frame")
        let rest = sleep.step(isIdle: true, dt: dt).rest
        #expect(rest.clumps > 0.95, "\(rest)")
    }

    /// Changing tracks while already playing triggers a smooth haze-dissolve bell that starts
    /// at zero, swells into haze, and fades cleanly back to zero.
    @Test func trackChangeTriggersASmoothHazeDissolve() {
        var sleep = IdleSleep(seed: 1)
        let dt: Float = 1 / 60
        sleep.trackChanged(seed: 99, hadTrack: true)
        var values: [Float] = []
        for _ in 0..<Int((IdleSleep.dissolveSeconds + 1) * 60) {
            values.append(sleep.step(isIdle: false, dt: dt).dissolve)
        }
        #expect(values.first! < 0.05, "dissolve snapped at start: \(values.first!)")
        #expect((values.max() ?? 0) > 0.45, "dissolve did not swell: \(values.max() ?? 0)")
        #expect(values.last! == 0, "dissolve did not finish: \(values.last!)")
    }
}
