import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// Strands that walk with a line, in the steer and Form Variety's pass (ADR 0575).
@Suite(.serialized, .largeStack) struct LineStrandsWiringTests {
    /// Every strand `steps` along its walk.
    static func frame(_ steps: Float) -> LineStrands.Frame {
        var frame = LineStrands.Frame()
        frame.steps = SIMD8(repeating: steps)
        return frame
    }

    /// A look's flock stepped with each strand `steps` along its walk, and how far each particle
    /// ends from where it does with none.
    static func moves(_ form: Formation, _ steps: Float) throws -> [Float] {
        func places(_ steps: Float) throws -> [SIMD4<Float>] {
            try FlockShapeTests.live(form, frames: 90, particles: 8192) {
                // A showing's rings and lattice, which only the director draws.
                $0.tuning[.director] = 1
                $0.follow(track: OrganicStills.track("hard"), seed: 7)
                $0.steerUniforms = {
                    $0.strandWalk = FlockOneBodyShaders.walk(Self.frame(steps))
                }
            }.readPositions()
        }
        return zip(try places(steps), try places(0)).map {
            simd_length(SIMD3($0.0.x, $0.0.y, $0.0.z) - SIMD3($0.1.x, $0.1.y, $0.1.z))
        }
    }

    /// A walk moves the strands of each look that has them, finitely, and none moves nothing.
    @Test func aWalkMovesTheStrands() throws {
        for form in [Formation.rings, .columns, .lattice] {
            let moved = try Self.moves(form, 1.5)
            #expect(moved.allSatisfy(\.isFinite) && moved.max()! > 0.02, "\(form)")
        }
        #expect(try Self.moves(.columns, 0).allSatisfy { $0 == 0 })
    }
}
