import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// A camera move is one motion (ADR 0466): a look rising over the top turns the view in one
/// rise of speed, and on calm music no move turns back or speeds up twice.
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

    /// A look round from inside, on a form that is loose and then tightens at full speed from
    /// one frame to the next, as the formation's pull does when a field takeover lets go: the
    /// eye's distance gathers its speed over many frames. Scaled by the looseness as it came,
    /// it went from rest to 3.9 a second in one (234 a second squared).
    @Test func aFormTighteningDoesNotLurchTheLookFromInside() {
        let dt: Float = 1 / 60
        var rig = CameraRig()
        let distances = (0..<360).map { index in
            var inputs = CameraRig.Inputs()
            (inputs.dt, inputs.orbits) = (dt, false)
            inputs.move.explore = 1
            inputs.loose = 1 - min(max(Float(index - 60) * dt * 2, 0), 1)
            return rig.step(inputs).camera.distance
        }
        let speeds = zip(distances.dropFirst(), distances).map { ($0 - $1) / dt }
        let jolt = zip(speeds.dropFirst(), speeds).map { abs($0 - $1) / dt }.max() ?? 0
        #expect(jolt < 5, "the distance's speed jumped: \(jolt)")
        #expect(distances[359] < 0.6 * distances[0], "the eye goes in: the case is here")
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
    /// The opening is the rings seen from above. As a cannon (ADR 0511), which takes that view
    /// back, it has one rise too, lower; two when the view went by the cannon's own ease.
    @Test(arguments: [(0.0, Float(0.5)), (1, 0.2)])
    func aTracksOpeningHasOneRise(cannon: Double, fastest: Float) {
        typealias Part = SongPlanTests.Part
        let map = SongPlanTests.map(
            duration: 240,
            [
                Part(start: 0, kind: .intro, intensity: 0.54),
                Part(start: 30, kind: .main, intensity: 0.9),
            ], calm: 0.1)
        let fps = 120.0
        var base = TuningValues()
        // The swing over the top is the plain rings', so the first case holds the cannon at 0.
        base[.cannon] = cannon
        // As loud all through, its intro would count as a hard part and draw another camera
        // (ADR 0555).
        base[.fierceParts] = 0
        // The last track leaves the camera at the front: from the height the course left it at (ADR
        // 0561) the opening's speed dips by 4% on its way up.
        base[.cameraExplore] = 0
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
        #expect((speeds.max() ?? 0) > fastest, "the opening turns: the case is here")
        #expect((director.cannon.draw != nil) == (cannon > 0))
    }
}

extension CameraOneMotionTests {
    /// Two rises this close are two steps of one move, as the two-steps ADR 0446 counted
    /// (two peaks within 1.5 s); a calm path's speed swells over many seconds by design.
    static let stepSeconds: Float = 2

    /// A move that is not one smooth motion, for the report.
    struct Unsteady: CustomStringConvertible {
        var seed: UInt32
        var start: Float
        var seconds: Float
        var rises: Int
        var reverses: Bool
        var description: String {
            String(
                format: "seed %u at %.1f s for %.1f s: %d rises%@", seed, start, seconds, rises,
                reverses ? ", turns back" : "")
        }
    }

    /// The moves of a run's turning `turning`, a frame `dt` apart: stretches of at least half
    /// a second where the speed, over a quarter second, is over `moving` rad/s. Each that
    /// turns back (its turning against the stretch's own way at over `moving`) or rises twice
    /// within `stepSeconds` is unsteady.
    static func unsteady(
        _ turning: [SIMD3<Float>], dt: Float, seed: UInt32, moving: Float = 0.08
    ) -> [Unsteady] {
        let width = Int(0.25 / dt)
        let axes = (0..<3).map { axis in Self.smoothed(turning.map { $0[axis] }, width: width) }
        let turns = turning.indices.map { SIMD3(axes[0][$0], axes[1][$0], axes[2][$0]) }
        let speeds = turns.map { simd_length($0) }
        var found: [Unsteady] = []
        var start: Int?
        for index in speeds.indices {
            let on = speeds[index] > moving
            if on, start == nil { start = index }
            guard !on || index == speeds.count - 1, let first = start else { continue }
            start = nil
            let span = first...index
            guard Float(span.count) * dt >= 0.5 else { continue }
            let way = simd_normalize(span.reduce(SIMD3<Float>.zero) { $0 + turns[$1] })
            let reverses = span.contains { simd_dot(turns[$0], way) < -moving }
            let rises = Self.rises(
                span.map { simd_length(turning[$0]) }, dt: dt, within: Self.stepSeconds)
            if reverses || rises > 1 {
                found.append(
                    Unsteady(
                        seed: seed, start: Float(first) * dt, seconds: Float(span.count) * dt,
                        rises: rises, reverses: reverses))
            }
        }
        return found
    }

    /// Dutchwallpaper 1:18.7 ("unsteady ... not a single smooth movement"), with no cause read
    /// from the snapshot: over 120 s of calm generated music, three seeds, every move the
    /// rig's view makes (a stretch over 0.08 rad/s, the orbit's drift being 0.03) is one
    /// motion: it neither turns back nor rises twice within 2 s.
    @Test func calmMusicsMovesAreEachOneMotion() {
        typealias Part = SongPlanTests.Part
        let map = SongPlanTests.map(
            duration: 130,
            [
                Part(start: 0, kind: .intro, intensity: 0.2),
                Part(start: 30, kind: .main, intensity: 0.35),
                Part(start: 60, kind: .breakdown, intensity: 0.15),
                Part(start: 90, kind: .main, intensity: 0.35),
            ], calm: 0.85)
        let (fps, base) = (60.0, TuningValues())
        var found: [Unsteady] = []
        for seed in UInt32(1)...3 {
            var director = Director()
            director.startTrack(nil, seed: seed)
            director.useMap(map)
            var (shaping, rig) = (AudioShaping(), CameraRig())
            var ways: [simd_quatf] = []
            for index in 0..<Int(120 * fps) {
                let seconds = Double(index) / fps
                let features = shaping.features(
                    live: DirectorTests.ambient(seconds), mode: .live,
                    smoothingSeconds: base[.audioSmoothing], dt: 1 / fps)
                let direction = director.step(
                    features: features, occupancy: nil, dt: Float(1 / fps), base: base,
                    position: seconds)
                ways.append(
                    rig.step(
                        CameraRig.Inputs(
                            dt: Float(1 / fps), DirectedTuning(base: base, direction: direction),
                            orbits: base.isOn(.cameraOrbit), look: direction.look,
                            organic: direction.shapeOrganic, ambience: direction.ambience,
                            direction: direction, move: direction.camera)
                    ).camera.orientation)
            }
            let turning = Self.turning(ways, dt: Float(1 / fps))
            found += Self.unsteady(turning, dt: Float(1 / fps), seed: seed)
        }
        #expect(found.isEmpty, "\(found)")
    }

    /// On hard music the view's own wander doesn't zoom in and out: how large the flock's middle
    /// shows, by the distance and the field of view, turns back by over 4% a few times a minute at
    /// most (Dutchwallpaper 1:18, "not a single smooth movement"). On the drift's clock it did so
    /// some three times as often.
    @Test func hardMusicDoesNotZoomTheViewInAndOut() {
        var turns = 0
        for seed in 1...4 as ClosedRange<UInt32> {
            var base = TuningValues()
            base[.formation] = Double(Formation.allCases.firstIndex(of: .columns)!)
            let frames = DirectorTests.run(
                seconds: 90, base: base, director: Director(seed: seed), source: DirectorTests.hard)
            let sizes = frames.dropFirst(1800).map { frame in
                -log2(frame.direction.cameraDistance * tan(frame.direction.fieldOfView / 2))
            }
            var (high, low, way) = (sizes[0], sizes[0], 0)
            for size in sizes {
                (high, low) = (max(high, size), min(low, size))
                if way >= 0, high - size > 0.06 {
                    turns += way
                    (way, low) = (-1, size)
                } else if way <= 0, size - low > 0.06 {
                    turns -= way
                    (way, high) = (1, size)
                }
            }
        }
        print("the view turned back \(turns) times in 4 minutes")
        #expect(turns < 24)
    }
}
