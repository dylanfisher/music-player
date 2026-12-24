import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// Strands that follow a line in the steer pass (ADR 0554).
@Suite(.serialized, .largeStack) struct LineStrandsWiringTests {
    /// A look's flock stepped with the line at `line`, and how far each particle ends from where
    /// it does with none.
    static func moves(_ form: Formation, _ line: Float) throws -> [Float] {
        func places(_ line: Float) throws -> [SIMD4<Float>] {
            try FlockShapeTests.live(form, frames: 90, particles: 8192) {
                $0.steerUniforms = { $0.strandLine = SIMD4(repeating: line) }
            }.readPositions()
        }
        return zip(try places(line), try places(0)).map {
            simd_length(SIMD3($0.0.x, $0.0.y, $0.0.z) - SIMD3($0.1.x, $0.1.y, $0.1.z))
        }
    }

    /// The line moves the strands of each look that has them, finitely, and no line moves nothing.
    @Test func aLineMovesTheStrands() throws {
        for form in [Formation.rings, .columns, .lattice, .sheets] {
            let moved = try Self.moves(form, FlockOneBodyShaders.strandReach)
            #expect(moved.allSatisfy(\.isFinite) && moved.max()! > 0.02, "\(form)")
        }
        #expect(try Self.moves(.columns, 0).allSatisfy { $0 == 0 })
    }
}
