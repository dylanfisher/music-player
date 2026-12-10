import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A change of track: what the director measures starts over, what it shows doesn't jump.
extension DirectorTests {
    /// A new track starts the beat over: the last one's lock and count say nothing of it.
    @Test func aNewTrackStartsTheBeatOver() {
        var director = Director()
        var shaping = AudioShaping()
        let base = TuningValues()
        for index in 0..<Int(30 * Self.fps) {
            let features = shaping.features(
                live: Self.hard(Double(index) / Self.fps), mode: .live,
                smoothingSeconds: base[.audioSmoothing], dt: 1 / Self.fps)
            _ = director.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: base)
        }
        #expect(director.clock.isLocked && director.clock.beats > 16)
        director.startTrack(VisualizedTrack(title: "next", artist: nil, genre: nil))
        #expect(!director.clock.isLocked && director.clock.beats == 0)
    }

    @Test func aNewTrackSnapsNoValue() {
        var director = Director()
        var shaping = AudioShaping()
        var frames: [Frame] = []
        let base = TuningValues()
        let tracks: [(from: Double, music: (Double) -> LiveFeatures)] = [
            (0, Self.ambient), (60, Self.hard), (120, Self.ambient),
        ]
        var beats = 0
        for index in 0..<Int(180 * Self.fps) {
            let time = Double(index) / Self.fps
            let track = tracks.last { $0.from <= time }!
            // Each track comes with its own seed, as the app gives it.
            if time == track.from, time > 0 { director.startTrack(nil, seed: UInt32(time)) }
            let features = shaping.features(
                live: track.music(time - track.from), mode: .live,
                smoothingSeconds: base[.audioSmoothing], dt: 1 / Self.fps)
            let direction = director.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: base)
            frames.append(
                Frame(
                    time: time, direction: direction, beats: director.clock.beats,
                    beatBegan: director.clock.beats != beats, phraseBeats: director.phraseBeats))
            beats = director.clock.beats
        }
        let dt = Float(1 / Self.fps)
        for tune in Tune.allCases where Direction(base: base).value(of: tune) != nil {
            let steepest = Self.steepest(tune, frames)
            #expect(
                steepest.outside <= Self.smoothest * dt,
                "\(tune.rawValue) stepped \(steepest.outside / dt) spans a second")
            let limit = Self.comebackValues.contains(tune) ? Self.comebackSmoothest : Self.smoothest
            #expect(
                steepest.within <= limit * dt,
                "\(tune.rawValue) stepped \(steepest.within / dt) spans a second in a comeback")
        }
        // Neither the light nor the kick jumps at a change of track, outside a comeback.
        for change in [60.0, 120.0] {
            let at = Int(change * Self.fps)
            let before = frames[at - 1].direction
            let after = frames[at].direction
            #expect(abs(log2(after.light) - log2(before.light)) < 0.1, "light at \(change)")
            #expect(abs(after.kick - before.kick) < 0.05, "kick at \(change)")
            // Nor what the calm frame has eased to: its reach, camera, light and trails.
            let (was, now) = (before.ambience, after.ambience)
            #expect(abs(now.reach - was.reach) < 0.01, "reach at \(change)")
            #expect(abs(now.distance - was.distance) < 0.01, "distance at \(change)")
            #expect(abs(log2(now.light) - log2(was.light)) < 0.02, "calm light at \(change)")
            #expect(abs(now.trail - was.trail) < 0.02, "trail at \(change)")
            #expect(abs(now.formationPull - was.formationPull) < 0.02, "pull at \(change)")
            // Nor the camera, but by a cut, which starts the trails over.
            let (from, to) = (before.camera, after.camera)
            if !to.cut {
                #expect(abs(to.angle - from.angle) < 0.01, "camera angle at \(change)")
                #expect(abs(to.elevation - from.elevation) < 0.01, "camera elevation at \(change)")
                #expect(abs(to.distance - from.distance) < 0.01, "camera distance at \(change)")
            }
        }
    }

    /// Every track change transitions smoothly into a genuinely new formation instead of staying
    /// stuck in the previous track's look or snapping abruptly.
    @Test func aTrackChangeAlwaysTransitionsToANewLook() {
        var director = Director(seed: 1)
        let base = TuningValues()
        let dt = Float(1 / Self.fps)
        for index in 0..<Int(20 * Self.fps) {
            _ = director.step(
                features: Self.hard(Double(index) / Self.fps), occupancy: nil, dt: dt, base: base)
        }
        for seed in UInt32(10)..<30 {
            let before = director.looks.look.formation
            director.startTrack(
                VisualizedTrack(title: "Track \(seed)", artist: nil, genre: nil), seed: seed)
            _ = director.step(features: Self.hard(0), occupancy: nil, dt: dt, base: base)
            #expect(
                director.looks.look.formation != before,
                "seed \(seed) kept formation \(before)")
            #expect(director.looks.progress < 0.1, "track look snapped: \(director.looks.progress)")
            for step in 1..<Int(8 * Self.fps) {
                _ = director.step(
                    features: Self.hard(Double(step) / Self.fps), occupancy: nil, dt: dt, base: base
                )
            }
        }
    }

    /// Pausing a loud hard track eases gently into a slow, living breathing sleep state instead
    /// of keeping hard motion or freezing dead, then wakes smoothly on the first note.
    @Test func pausingEasesIntoLivingSleepAndWakesSmoothly() {
        var director = Director(seed: 5)
        let base = TuningValues()
        let dt = Float(1 / Self.fps)
        var active: Direction?
        for index in 0..<Int(20 * Self.fps) {
            active = director.step(
                features: Self.hard(Double(index) / Self.fps), occupancy: nil, dt: dt, base: base)
        }
        let silent = LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: true)
        var sleeping: [Direction] = []
        for index in 0..<Int(24 * Self.fps) {
            let direction = director.step(features: silent, occupancy: nil, dt: dt, base: base)
            if Double(index) / Self.fps >= 10 { sleeping.append(direction) }
        }
        let awake = active!
        let sleepSpeeds = sleeping.map(\.topSpeed)
        let meanSleepSpeed = sleepSpeeds.reduce(0, +) / Float(sleepSpeeds.count)
        #expect(
            meanSleepSpeed < 0.55 * awake.topSpeed,
            "sleep speed \(meanSleepSpeed) did not slow below awake \(awake.topSpeed)")
        #expect(meanSleepSpeed > 0.05, "sleep froze dead at \(meanSleepSpeed)")
        #expect(Set(sleepSpeeds).count > 30, "sleep stopped breathing")
        #expect(
            sleeping.last!.ambience.steer > 0.1,
            "paused hard track should drift in gentle haze, got \(sleeping.last!.ambience.steer)")
        #expect(sleeping.last!.light >= 0.8, "sleeping light dimmed to \(sleeping.last!.light)")
        #expect(sleeping.last!.kick < 0.05, "sleeping kick stayed \(sleeping.last!.kick)")
        // Resume playback: wakes smoothly without snapping on the first frame.
        let beforeWake = sleeping.last!
        let firstNote = director.step(features: Self.hard(0), occupancy: nil, dt: dt, base: base)
        #expect(
            abs(firstNote.topSpeed - beforeWake.topSpeed) < 0.1,
            "woke with a snap: \(beforeWake.topSpeed) -> \(firstNote.topSpeed)")
        var resumed = firstNote
        for index in 1..<Int(3 * Self.fps) {
            resumed = director.step(
                features: Self.hard(Double(index) / Self.fps), occupancy: nil, dt: dt, base: base)
        }
        #expect(
            resumed.topSpeed > meanSleepSpeed * 1.8,
            "did not wake up: \(resumed.topSpeed) vs sleep \(meanSleepSpeed)")
    }
}
