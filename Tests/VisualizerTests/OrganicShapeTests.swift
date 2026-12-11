import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The organic treatment on the GPU (ADR 0275): what it leaves alone stays as it was, a field
/// form draws finite, its fades are continuous, and its skeleton holds alike at any frame rate.
@Suite(.serialized) struct OrganicShapeTests {
    static let particles = 20_000

    static func step(_ made: FlockRenderer, frames: Int, dt: Float = 1.0 / 60) throws {
        for _ in 0..<frames {
            try autoreleasepool {
                let commands = try #require(made.makeCommandBuffer())
                made.encodeStep(features: .untapped, dt: dt, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
        }
    }

    /// The shapes held by places draw bit for bit the same with the treatment on or off.
    @Test(arguments: [Formation.torusKnot, .mobius])
    func aShapeOfPlacesIsTheSameOnOrOff(_ formation: Formation) throws {
        let on = try FlockShapeTests.live(
            formation, frames: 240, particles: Self.particles, organic: true)
        let off = try FlockShapeTests.live(
            formation, frames: 240, particles: Self.particles, organic: false)
        #expect(try on.readPositions() == off.readPositions())
    }

    /// A field form under the treatment keeps every particle somewhere.
    @Test(arguments: [Formation.helix, .galaxy, .sphere, .torus])
    func aFieldFormDrawsFinite(_ formation: Formation) throws {
        let made = try FlockShapeTests.live(
            formation, frames: 240, particles: Self.particles, organic: true)
        let positions = try made.readPositions()
        #expect(positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
    }

    /// The frame a step is on, for a fade the steer uniforms play.
    final class Clock { var frame = 0 }

    /// The largest frame's change in the particles' velocities while the helix and the knot
    /// trade weights over 2 s, leaving the helix or `entering` it, against the median frame's:
    /// a field form falling back to its places, or switching on in a frame, jumps every
    /// particle at once.
    static func jump(entering: Bool) throws -> (most: Float, median: Float) {
        let made = try FlockShapeTests.live(
            .helix, frames: 300, particles: Self.particles, organic: true)
        let clock = Clock()
        clock.frame = -120
        made.steerUniforms = { u in
            let t = min(max(Float(clock.frame) / 120, 0), 1)
            let knot = entering ? 1 - t : t
            let pull = u.shapeWeights.x + u.shapeWeights.y
            u.shapeKinds = SIMD4(
                Float(ShapeKind.helix.rawValue), u.shapeKinds.y,
                Float(ShapeKind.torusKnot.rawValue), 2)
            u.shapeWeights.x = pull * (1 - knot)
            u.shapeWeights.y = pull * knot
        }
        try step(made, frames: 120)
        clock.frame = 0
        var last = try made.readVelocities()
        var changes: [Float] = []
        for _ in 0..<150 {
            try step(made, frames: 1)
            clock.frame += 1
            let now = try made.readVelocities()
            let change = zip(now, last).reduce(Float(0)) { sum, pair in
                sum
                    + simd_length(
                        SIMD3(pair.0.x, pair.0.y, pair.0.z) - SIMD3(pair.1.x, pair.1.y, pair.1.z))
            }
            changes.append(change / Float(now.count))
            last = now
        }
        let sorted = changes.sorted()
        return (sorted.last!, sorted[sorted.count / 2])
    }

    @Test(arguments: [false, true])
    func aFieldFormsFadeIsContinuous(_ entering: Bool) throws {
        let jump = try Self.jump(entering: entering)
        print("JUMP \(entering) \(jump)")
        #expect(jump.most < 4 * jump.median, "\(jump)")
    }

    /// The helix's skeleton held 6 s at 30, 60 and 120 frames a second turns its particles
    /// about as hard, its mean acceleration over a step: one that chattered across its line at
    /// a slow frame rate would throw them back and forth each step there.
    @Test func itsSkeletonHoldsAtAnyFrameRate() throws {
        func speed(_ fps: Float) throws -> Float {
            let made = try FlockShapeTests.live(
                .helix, frames: 1, particles: Self.particles, organic: true)
            // Every particle on the skeleton, at full prominence.
            made.steerUniforms = { u in u.organicA = SIMD4(1, 1, u.organicA.z, u.organicA.w) }
            try Self.step(made, frames: Int(6 * fps), dt: 1 / fps)
            let before = try made.readVelocities()
            try Self.step(made, frames: 1, dt: 1 / fps)
            let after = try made.readVelocities()
            let change = zip(after, before).reduce(Float(0)) { sum, pair in
                sum
                    + simd_length(
                        SIMD3(pair.0.x, pair.0.y, pair.0.z) - SIMD3(pair.1.x, pair.1.y, pair.1.z))
            }
            return change / Float(after.count) * fps
        }
        let speeds = try [30, 60, 120].map { try speed(Float($0)) }
        print("SPEEDS \(speeds)")
        #expect(speeds.max()! < 1.25 * speeds.min()!, "\(speeds)")
    }
}
