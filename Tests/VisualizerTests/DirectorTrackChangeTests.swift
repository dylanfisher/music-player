import Foundation
import Testing

@testable import Analysis
@testable import Visualizer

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
                #expect(abs(to.above - from.above) < 0.01, "camera height at \(change)")
                #expect(abs(to.distance - from.distance) < 0.01, "camera distance at \(change)")
            }
        }
    }
}
