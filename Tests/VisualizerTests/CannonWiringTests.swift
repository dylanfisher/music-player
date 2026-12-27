import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The cannon (ADR 0511) on this Mac's GPU: over hard music in the rings look, its stream runs
/// toward the mouth in the shaft, and more of the flock is past the mouth than the same seed
/// has at Cannon 0. `LeverZeroPassesTests` holds that nothing runs at 0.
@Suite(.largeStack) struct CannonWiringTests {
    static let begins = 4 * 60
    static let frames = 12 * 60

    /// The flock at the end, and the cannon drawn, which the lever at 0 has none of.
    static func flock(
        lever: Double,
        steerKernel: ((FlockPipelines, FlockUniforms) -> MTLComputePipelineState?)? = nil
    ) throws -> (renderer: FlockRenderer, frame: Cannon.Frame) {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 32768)
        made.steerKernel = steerKernel
        made.tuning[.cannon] = lever
        // The rings with no cannon hold still to be measured against; a cannon eases the spin off.
        if lever == 0 { made.tuning[.momentum] = 0 }
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .rings)!)
        // Nothing that holds the whole flock, which lets a cannon go.
        made.tuning[.macroEvents] = 0
        // The areas' push, a force by the place, makes more of its rounding (ADR 0640).
        made.tuning[.listeningAreas] = 0
        made.tuning[.fieldTakeovers] = 0
        made.follow(track: VisualizedTrack(title: "Hard", artist: nil, genre: "Techno"), seed: 7)
        for start in stride(from: 0, to: frames, by: 60) {
            if start == begins {
                made.director.cannon.always = true
                made.director.cannon.pinnedSwimmers = false
            }
            let commands = try #require(made.makeCommandBuffer())
            for frame in start..<(start + 60) {
                made.encodeStep(
                    features: DirectorTests.hard(Double(frame) / 60), dt: 1.0 / 60, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
        }
        return (made, try #require(made.direction?.cannon))
    }

    @Test func theStreamRunsDownTheShaftAndOutOfTheMouth() throws {
        let (made, cannon) = try Self.flock(lever: 1)
        let (plain, none) = try Self.flock(lever: 0)
        #expect(cannon.amount == 1 && none == .init())
        let draw = cannon.draw
        let shaft = draw.breech + 0.1...draw.mouth - 0.1
        let past = draw.mouth + 0.1...2
        let (fired, rings) = (
            try CannonMeasure(made, sense: draw.sense), try CannonMeasure(plain, sense: draw.sense)
        )
        let stream = fired.within(shaft, 0...draw.shaft)
        let still = rings.within(shaft, 0...draw.shaft)
        let (plume, before) = (
            fired.within(past, 0...0.4).share, rings.within(past, 0...0.4).share
        )
        print("cannon: stream \(stream), at 0 \(still); past the mouth \(plume), at 0 \(before)")
        #expect(stream.share > 4 * still.share)
        #expect(stream.along > 0.5 && stream.along > still.along + 0.4)
        #expect(plume > 1.3 * before)
        // The hoops' particles keep running round, so none stand long enough to pack a grid cell
        // into a bead.
        let hoops = fired.particles.filter { shaft.contains($0.x) && $0.r > 2 * draw.shaft }
        let standing = Float(hoops.filter { abs($0.round) < 0.1 }.count) / Float(hoops.count)
        print("cannon: \(hoops.count) round the shaft, \(standing) of them standing")
        #expect(hoops.count > 1000 && standing < 0.18)
    }
}

/// Where the flock is and how it moves in the cannon's own frame (`oneBodyFrameOf` in Metal).
struct CannonMeasure {
    /// Each particle's place along the axis toward the mouth and out from it, in body radii, and
    /// its speeds along it and round it, in radii a second.
    var particles: [(x: Float, r: Float, along: Float, round: Float)] = []

    init(_ renderer: FlockRenderer, sense: Float) throws {
        let u = try #require(renderer.lastStep)
        let reach = u.reach.x
        let a0 = SIMD3(u.axis.x, u.axis.y, u.axis.z)
        let b0 = simd_normalize(simd_cross(a0, abs(a0.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)))
        let c0 = simd_cross(a0, b0)
        let drawn = u.oneBody.w
        let shown = drawn > 0 ? u.oneBody.x : 0
        func fract(_ x: Float) -> Float { x - x.rounded(.down) }
        let side = 2 * Float.pi * drawn
        let tilt = shown * 0.4 * (0.4 + 0.6 * fract(7.31 * drawn))
        let lean = cos(side) * b0 + sin(side) * c0
        let a = cos(tilt) * a0 + sin(tilt) * lean
        let leaned = cos(tilt) * lean - sin(tilt) * a0
        let turn = u.oneBody.z - side
        let b = cos(turn) * leaned + sin(turn) * simd_cross(a, leaned)
        let c = simd_cross(a, b)
        let kept = (1 - CannonShaders.centred) * shown * u.fold.w
        let shift = kept * SIMD2(fract(29.3 * drawn), fract(41.9 * drawn))
        for (p, v) in zip(try renderer.readPositions(), try renderer.readVelocities()) {
            let (p, v) = (SIMD3(p.x, p.y, p.z), SIMD3(v.x, v.y, v.z))
            let out = SIMD2(simd_dot(p, b), simd_dot(p, c)) + shift
            particles.append(
                (
                    sense * simd_dot(p, a) / reach, simd_length(out) / reach,
                    sense * simd_dot(v, a) / reach,
                    (out.x * simd_dot(v, c) - out.y * simd_dot(v, b))
                        / max(simd_length(out), 1e-4) / reach
                ))
        }
    }

    /// The share of the flock and its mean speed along the axis in `x` and `r`.
    func within(_ x: ClosedRange<Float>, _ r: ClosedRange<Float>) -> (share: Float, along: Float) {
        let held = particles.filter { x.contains($0.x) && r.contains($0.r) }
        guard !held.isEmpty else { return (0, 0) }
        return (
            Float(held.count) / Float(particles.count),
            held.reduce(0) { $0 + $1.along } / Float(held.count)
        )
    }
}
