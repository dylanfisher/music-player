import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The slam (ADR 0562) on this Mac's GPU, fired by hand: it flattens the body against its own
/// surface, whole, steered by halves or over the wide canvas (ADR 0538); at the lever's 0 the flock
/// is the same to the bit as with none asked for.
@Suite(.serialized, .largeStack) struct SlamWiringTests {
    typealias Way = DetonationWiringTests.Way

    static func flock(_ way: Way = .whole, lever: Double = 1) throws -> FlockRenderer {
        let made = try DetonationWiringTests.flock(way)
        made.tuning[.chainDetonation] = 0
        made.tuning[.slam] = lever
        return made
    }

    /// Where the particles are along the way the renderer took for `seen`, from the bound's middle,
    /// in body radii and in order.
    static func along(_ seen: SIMD3<Float>, _ made: FlockRenderer) throws -> [Float] {
        let u = try #require(made.lastStep)
        let (axis, narrows) = (SIMD3(u.wide.0.x, u.wide.0.y, u.wide.0.z), u.wide.0.w)
        func inside(_ p: SIMD3<Float>) -> SIMD3<Float> { p - narrows * simd_dot(p, axis) * axis }
        let middle = inside(SIMD3(u.thrown.x, u.thrown.y, u.thrown.z))
        let way = try #require(made.pose).camera.facing * seen
        return try BassNoteWiringTests.places(made).map {
            simd_dot(inside($0) - middle, way) / u.reach.x
        }.sorted()
    }

    @Test(arguments: Way.allCases) func aSlamFlattensTheBody(_ way: Way) async throws {
        try await FlockPipelines.accentsBuilt()
        let fps = way == .halves ? 120.0 : 60
        let begins = Int((way == .wide ? 8 : 4) * fps)
        var deep: [Float] = []
        for fires in [true, false] {
            let made = try Self.flock(way)
            for frame in 0..<begins { try DetonationWiringTests.step(made, frame, fps: fps) }
            if fires { made.fire(.slam) }
            for frame in begins..<(begins + Int(0.45 * fps)) {
                try DetonationWiringTests.step(made, frame, fps: fps)
            }
            let ran = made.passesAfterSteer(try #require(made.lastStep)).contains(.slam)
            #expect(ran == fires)
            // The unhit flock is read along the same way.
            var slam = Impacts()
            slam.fire()
            slam.step(Impacts.Levers(), seed: 7, dt: 1 / 60)
            let places = try Self.along(slam.slam.frame.way, made)
            deep.append(places[places.count * 4 / 5] - places[places.count / 5])
        }
        print("slam \(way): the middle of the body \(deep[0]) deep, \(deep[1]) without")
        #expect(deep[0] < 0.75 * deep[1])
    }

    @Test func atZeroNothingChanges() throws {
        let made = [try Self.flock(lever: 0), try Self.flock(lever: 0)]
        for frame in 0..<120 {
            if frame == 20 { made[1].fire(.slam) }
            for flock in made { try DetonationWiringTests.step(flock, frame, fps: 60) }
            let passes = made[1].passesAfterSteer(try #require(made[1].lastStep))
            #expect(!passes.contains(.slam))
        }
        #expect(try made[0].readPositions() == made[1].readPositions())
        #expect(try made[0].readVelocities() == made[1].readVelocities())
    }
}
