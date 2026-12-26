import Foundation
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// Each swimmer's shape (ADR 0478) under Swimmers Join, on this Mac's GPU: 65,536 particles,
/// all of them swimmers, to `SwimmersWiringTests`' music. `VISUALIZER_SHAPE_STILLS=<folder>`
/// also writes the last frame there.
@Suite(.largeStack) struct SwimmerShapeTests {
    static let draw = Swimmers.Draw(share: 1, drums: 1)

    static func mean(_ values: [Float]) -> Float {
        values.reduce(0, +) / Float(max(values.count, 1))
    }

    /// Three numbers of ten bits from a hash, as `swimShapeAt` takes them.
    static func tens(_ drawn: UInt32) -> SIMD3<Float> {
        SIMD3(Float(drawn & 1023), Float((drawn >> 10) & 1023), Float(drawn >> 22)) / 1024
    }

    /// The shader's `swimShapeAt` curl, -1 to 1, the axis it turns round and the ring, 0 to 1,
    /// at `p` for the play's `seed`.
    static func curl(
        at p: SIMD3<Float>, seed: Float
    ) -> (curl: Float, axis: SIMD3<Float>, ring: Float) {
        let q = p / SwimmerShape.place
        let base = q.rounded(.down)
        var f = q - base
        f = f * f * (3 - 2 * f)
        let key0 = UInt32(seed * 16_777_216)
        var curl: Float = 0
        var ring: Float = 0
        var axis = SIMD3<Float>.zero
        for corner in 0..<8 {
            let c = SIMD3<Float>(Float(corner & 1), Float((corner >> 1) & 1), Float(corner >> 2))
            let w3 = (1 - f) + (f - (1 - f)) * c
            let at = SIMD3<Int32>(base + c)
            let key =
                (UInt32(bitPattern: at.x) &* 73_856_093 ^ UInt32(bitPattern: at.y) &* 19_349_663
                    ^ UInt32(bitPattern: at.z) &* 83_492_791) ^ key0
            let w = w3.x * w3.y * w3.z
            let (one, two) = (
                Self.tens(FlockShapeTests.hash(key &+ 1)),
                Self.tens(FlockShapeTests.hash(key &+ 2))
            )
            axis += w * simd_normalize(2 * two - 0.999)
            let pick = one.x
            let amount = 0.5 + 0.5 * one.y
            if pick >= SwimmerShape.kinds.z { ring += w * amount }
            guard pick >= SwimmerShape.kinds.x, pick < SwimmerShape.kinds.y else { continue }
            let way: Float = FlockShapeTests.hash(key &+ 1) & 1 << 20 != 0 ? -1 : 1
            curl += w * amount * way
        }
        return (curl, simd_normalize(axis), ring)
    }

    /// The tracks' seeds the turn is measured over: each lays its own places out. One layout's
    /// turn spreads by about 0.015 round a mean of 0.02, so four miss the bar one time in five.
    static let tracks: [UInt32] = Array(11..<21)

    /// A renderer at Swimmers Join 1 for the track `track`, stepped to frame 600, then one step
    /// more with the lever at `last`: the velocities and positions before and after that step.
    func step600(track: UInt32, join last: Double) throws -> (
        made: FlockRenderer, seed: Float, before: [SIMD4<Float>], after: [SIMD4<Float>],
        from: [SIMD4<Float>], to: [SIMD4<Float>]
    ) {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 65536)
        made.tuning.silenceSwarm()
        made.tuning[.director] = 1
        made.tuning[.swimmersJoin] = 1
        made.tuning[.swimmerMusic] = 0
        // A calm look's growth moves the speeds the turn is read from (ADR 0614).
        made.tuning[.boundOutline] = 0
        made.trackSeed = track
        made.restartTrack()
        try SwimmersWiringTests.steps(made, 0..<600) { frame in
            if frame == 1 { made.director.heardSnare.swimmers.pinned = Self.draw }
        }
        let seed = try #require(made.lastStep).swimJoin.y
        made.tuning[.swimmersJoin] = last
        let before = try made.readVelocities()
        let from = try made.readPositions()
        try SwimmersWiringTests.steps(made, 600..<601)
        return (made, seed, before, try made.readVelocities(), from, try made.readPositions())
    }

    /// At Swimmers Join 1 the swimmers in places drawn curled one way turn round their place's
    /// axis that way over one step more than those in places curled the other way. The flock's
    /// own turning follows the places' layout too, and a layout is a few hundred places, not
    /// tens of thousands of swimmers, so the shape's own turn is measured (each swimmer's turn
    /// over the step with the lever at 1, less its turn from the same state with the lever
    /// at 0) over several layouts. Places with any ring, whose spin turns them too, are left
    /// out. Fails if the shape's seed doesn't reach the swimmers' step or the curl's force
    /// doesn't turn them.
    @Test func curledSwimmersTurnTheirWay() throws {
        var left: [Float] = []
        var right: [Float] = []
        var still: FlockRenderer?
        var each: [String] = []
        for track in Self.tracks {
            let on = try step600(track: track, join: 1)
            let off = try step600(track: track, join: 0)
            #expect(on.seed > 0)
            if still == nil { still = on.made }
            var mine: (left: [Float], right: [Float]) = ([], [])
            for index in on.to.indices {
                let p = SIMD3(on.to[index].x, on.to[index].y, on.to[index].z)
                let from = SIMD3(on.from[index].x, on.from[index].y, on.from[index].z)
                let v0 = SIMD3(on.before[index].x, on.before[index].y, on.before[index].z)
                let v1 = SIMD3(on.after[index].x, on.after[index].y, on.after[index].z)
                let w0 = SIMD3(off.before[index].x, off.before[index].y, off.before[index].z)
                let w1 = SIMD3(off.after[index].x, off.after[index].y, off.after[index].z)
                guard simd_length(p - from - v1 * SwimmersWiringTests.step) < 1e-5,
                    simd_length(v0 - w0) < 1e-4,
                    simd_length(v0) > 1e-4, simd_length(v1) > 1e-4, simd_length(w1) > 1e-4
                else { continue }
                let shape = Self.curl(at: p, seed: on.seed)
                guard shape.ring < 0.05, abs(shape.curl) > 0.4 else { continue }
                func turn(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float {
                    simd_dot(simd_cross(simd_normalize(a), simd_normalize(b)), shape.axis)
                }
                let own = turn(v0, v1) - turn(w0, w1)
                if shape.curl > 0 { mine.left.append(own) } else { mine.right.append(own) }
            }
            each.append("\(Self.mean(mine.left) - Self.mean(mine.right)) seed \(on.seed)")
            left += mine.left
            right += mine.right
        }
        let line =
            "curled one way \(left.count) turn \(Self.mean(left)), the other \(right.count) "
            + "turn \(Self.mean(right)); by layout \(each.joined(separator: ", "))"
        print("swimmer shapes: \(line)")
        #expect(left.count > 4000 && right.count > 4000, "\(line)")
        #expect(Self.mean(left) - Self.mean(right) > 0.01, "\(line)")
        let made = try #require(still)
        if let folder = ProcessInfo.processInfo.environment["VISUALIZER_SHAPE_STILLS"] {
            let target = try made.makeTarget(
                width: FlockClipTests.width, height: FlockClipTests.height)
            let commands = try #require(made.makeCommandBuffer())
            made.encodeFrame(
                into: target, features: SwimmersWiringTests.features(601),
                dt: SwimmersWiringTests.step, headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            try FlockClipTests.writePNG(
                try made.pixels(of: target),
                to: URL(fileURLWithPath: folder).appendingPathComponent("swimmer-shapes.png"))
        }
    }
}
