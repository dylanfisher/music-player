import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// Strand Length (`StrandLength`): the lattice's and the columns' strands run longer by forces
/// in the steer kernel, and at 0 the kernel takes none of it.
@Suite(.largeStack) struct StrandLengthTests {
    /// A lattice of 4,096 particles with the director off and Strand Length at `lever`, stepped
    /// `frames` times; `zeroed` sends the kernel a lane of 0 whatever the lever.
    static func lattice(
        _ lever: Double, frames: Int = 300, formation: Formation = .lattice, zeroed: Bool = false
    ) throws -> FlockRenderer {
        try FlockShapeTests.live(formation, frames: frames, particles: 4096) {
            $0.tuning[.strandLength] = lever
            if zeroed { $0.steerUniforms = { $0.lines.x = 0 } }
        }
    }

    /// At its most the lever steps the lattice and the columns for 300 frames with every
    /// position finite and the flock moved from where it is at 0. Fails if the kernel drops the
    /// lane or the stretch gives a NaN.
    @Test(arguments: [Formation.lattice, .columns])
    func atItsMostTheStrandsMoveTheFlock(_ formation: Formation) throws {
        let long = try Self.lattice(1, formation: formation)
        let plain = try Self.lattice(0, formation: formation)
        #expect(try #require(long.lastStep).lines.x == 1)
        let positions = try long.readPositions()
        #expect(positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        let moved = zip(positions, try plain.readPositions()).map {
            simd_length(SIMD3($0.0.x, $0.0.y, $0.0.z) - SIMD3($0.1.x, $0.1.y, $0.1.z))
        }
        #expect(moved.max()! > 1e-2, "\(moved.max()!)")
    }

    /// At 0 the lane is 0 and the lattice steps bit for bit as with the lever up and its lane
    /// zeroed on the way to the kernel: the lever reaches the picture only through it.
    @Test func atZeroTheLatticeStepsAsWithNone() throws {
        let off = try Self.lattice(0, frames: 120)
        let zeroed = try Self.lattice(1, frames: 120, zeroed: true)
        #expect(try #require(off.lastStep).lines.x == 0)
        #expect(try off.readPositions() == zeroed.readPositions())
    }
}
