import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// A camera move is one motion (ADR 0466): a look rising over the top turns the view in one
/// rise of speed.
@Suite(.largeStack) struct CameraOneMotionTests {
    /// `values` averaged over `width` frames about each.
    static func smoothed(_ values: [Float], width: Int) -> [Float] {
        values.indices.map { index in
            let (low, high) = (max(0, index - width / 2), min(values.count - 1, index + width / 2))
            return values[low...high].reduce(0, +) / Float(high - low + 1)
        }
    }

    /// The rises of `speeds`, a frame `dt` apart: the peaks of its acceleration over a tenth of
    /// the highest, each with a dip under half the lower of it and the one before between
    /// them, counted in the longest run whose peaks follow each other within `within` seconds.
    /// A speed that rises slowly and then jumps has two.
    static func rises(_ speeds: [Float], dt: Float, within: Float = .infinity) -> Int {
        let speed = smoothed(speeds, width: 7)
        let rising = smoothed(
            zip(speed.dropFirst(), speed).map { max(($0 - $1) / dt, 0) }, width: 13)
        let top = rising.max() ?? 0
        var (run, most, last, at, dip) = (0, 0, Float?.none, 0, Float.infinity)
        for index in rising.indices.dropFirst().dropLast() {
            let value = rising[index]
            dip = min(dip, value)
            guard value > rising[index - 1], value >= rising[index + 1], value > 0.1 * top
            else { continue }
            if let previous = last, dip > 0.5 * min(previous, value) {
                last = max(previous, value)
            } else {
                run = last != nil && Float(index - at) * dt <= within ? run + 1 : 1
                (most, last) = (max(most, run), value)
            }
            (at, dip) = (index, value)
        }
        return most
    }

    /// The view's turning, an axis times radians a second, from each way to the next.
    static func turning(_ ways: [simd_quatf], dt: Float) -> [SIMD3<Float>] {
        zip(ways.dropFirst(), ways).map { way, last in
            var turn = way * last.inverse
            if turn.real < 0 { turn = simd_quatf(vector: -turn.vector) }
            return CameraGlide.rotationVector(turn) / dt
        }
    }

    /// A look easing over the top on a shape framed 0.9 rad off its axis, over the look's
    /// 3.7 s smootherstep, the orbit turning slowly; the rig's ways with `release`.
    static func overTheTop(release: Float) -> [simd_quatf] {
        var rig = CameraRig()
        // Off the equator, where the framing's own taper would turn the view as the look
        // starts.
        rig.orbitElevation = 0.35
        let dt: Float = 1 / 120
        return (0..<Int(5 / dt)).map { index in
            var inputs = CameraRig.Inputs()
            (inputs.dt, inputs.orbitSpeed, inputs.glideSeconds) = (dt, 0.04, 0.3)
            inputs.overheadRelease = release
            let x = min(Float(index) * dt / 3.7, 1)
            inputs.shape.above = x * x * x * (x * (6 * x - 15) + 10)
            inputs.shape.framing = CameraFraming(axisAlignment: 0.8, axisAngle: 0.9)
            return rig.step(inputs).camera.orientation
        }
    }

    /// The jerk at a track's start (Gravitational Arch 0:02): a look rising over the top on a
    /// framed shape turned the view slowly, then four times faster within half a second, the
    /// look 0.4 in. Letting the framing go with the rise makes it one rise. Mutation: the
    /// release at 0, as with the director off, gives two rises.
    @Test func aLookOverTheTopTurnsTheViewInOneRise() {
        let dt: Float = 1 / 120
        let speeds = { (release: Float) in
            Self.turning(Self.overTheTop(release: release), dt: dt).map { simd_length($0) }
        }
        #expect(Self.rises(speeds(0), dt: dt) >= 2, "the old path's knee is the case")
        #expect(Self.rises(speeds(1), dt: dt) == 1)
    }

    /// Through the director, at a track's start after another: the first 5 s of a track's
    /// camera have one rise of speed, where at the release's 0 the look's rise over the top
    /// gave a knee (seed 5: 0.4 to 1.6 rad/s within 0.6 s, the acceleration's peak 2.6 rad/s²,
    /// 1.4 after). Mutation: the director's inputs without the release fail.
    @Test func aTracksOpeningHasOneRise() {
        typealias Part = SongPlanTests.Part
        let map = SongPlanTests.map(
            duration: 240,
            [
                Part(start: 0, kind: .intro, intensity: 0.54),
                Part(start: 30, kind: .main, intensity: 0.9),
            ], calm: 0.1)
        let (fps, base) = (120.0, TuningValues())
        var director = Director()
        director.startTrack(nil, seed: 5)
        director.useMap(map)
        var (shaping, rig) = (AudioShaping(), CameraRig())
        var ways: [simd_quatf] = []
        var offset = 0.0
        for index in 0..<Int(69 * fps) {
            if index == Int(64 * fps) {
                director.startTrack(nil, seed: 105)
                director.useMap(map)
                offset = Double(index) / fps
            }
            let seconds = Double(index) / fps - offset
            let features = shaping.features(
                live: DirectorTests.hard(Double(index) / fps), mode: .live,
                smoothingSeconds: base[.audioSmoothing], dt: 1 / fps)
            let direction = director.step(
                features: features, occupancy: nil, dt: Float(1 / fps), base: base,
                position: seconds)
            let way = rig.step(
                CameraRig.Inputs(
                    dt: Float(1 / fps), DirectedTuning(base: base, direction: direction),
                    orbits: base.isOn(.cameraOrbit), look: direction.look,
                    organic: direction.shapeOrganic, ambience: direction.ambience,
                    direction: direction, move: direction.camera)
            ).camera.orientation
            if index >= Int(64 * fps) { ways.append(way) }
        }
        let speeds = Self.turning(ways, dt: Float(1 / fps)).map { simd_length($0) }
        #expect(Self.rises(speeds, dt: Float(1 / fps)) == 1)
        #expect((speeds.max() ?? 0) > 0.5, "the opening turns: the case is here")
    }
}
