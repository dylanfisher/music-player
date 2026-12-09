import Foundation
import Testing

@testable import Analysis
@testable import Visualizer

/// Living idle/paused sleep state, track-seeded resting spread, and track-change haze dissolves
/// (ADR 0255).
@Suite struct IdleSleepTests {
    /// Track seeds vary between structured resting spread and wide sand/haze/fog pixel spread,
    /// and repeat deterministically for the same seed.
    @Test func trackSeedsVaryRestingSpreadBetweenStructuredAndWideHaze() {
        let spreads = (UInt32(0)..<64).map { IdleSleep.restingSpread(for: $0) }
        let structured = spreads.filter { $0 < 0.48 }
        let wide = spreads.filter { $0 > 0.65 }
        #expect(structured.count >= 16, "only \(structured.count) structured seeds")
        #expect(wide.count >= 16, "only \(wide.count) wide haze seeds")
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
        #expect(beforeWake - firstWake.depth < 0.05, "woke abruptly")
        var awake = firstWake
        for _ in 0..<180 { awake = sleep.step(isIdle: false, dt: dt) }
        #expect(awake.depth < 0.05 && awake.speedScale > 0.95, "did not wake: \(awake)")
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
