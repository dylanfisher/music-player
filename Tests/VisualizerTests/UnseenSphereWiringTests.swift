import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The unseen spheres (ADR 0544) on this Mac's GPU, brought in by hand: no particle is inside one
/// in any step, whole, by halves or over the wide canvas, and many are on its surface; one a sphere
/// appears round gets out without a jump; spheres that overlap leave the flock finite; and at the
/// lever's 0 the flock is the same to the bit as with none asked for.
@Suite(.serialized, .largeStack) struct UnseenSphereWiringTests {
    enum Way: CaseIterable { case whole, halves, wide }

    static func flock(lever: Double = 1, _ way: Way = .whole) throws -> FlockRenderer {
        let made = try DetonationWiringTests.flock(lever: 0, way == .wide ? .wide : .whole)
        made.tuning[.unseenSpheres] = lever
        (made.halfSteer.least, made.halfSteer.isOff) = (1, way != .halves)
        return made
    }

    static func places(_ made: FlockRenderer) throws -> [SIMD3<Float>] {
        try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
    }

    /// Spheres standing whole at once, whatever the director has.
    static func standing(_ balls: [SIMD4<Float>]) -> UnseenSpheres.Frame {
        var frame = UnseenSpheres.Frame()
        frame.amount = 1
        frame.spheres = balls.enumerated().map { index, ball in
            var sphere = UnseenSpheres.Sphere()
            (sphere.id, sphere.place) = (Float(index + 1), SIMD3(ball.x, ball.y, ball.z))
            (sphere.radius, sphere.pull, sphere.bounce) = (ball.w, 1.8, 0.7)
            (sphere.hold, sphere.spin, sphere.hiding) = (5, SIMD3(0, 1, 0), 1)
            return sphere
        }
        return frame
    }

    @Test(arguments: Way.allCases) func theSurfaceIsHard(_ way: Way) async throws {
        try await FlockPipelines.accentsBuilt()
        let fps = way == .halves ? 120.0 : 60
        let made = try Self.flock(way)
        let begins = Int((way == .wide ? 8 : 4) * fps)
        for frame in 0..<begins { try DetonationWiringTests.step(made, frame, fps: fps) }
        // The track's thirteenth set, of five that circle.
        for _ in 0..<13 { made.fire(.spheres) }
        var deepest: Float = 0
        var on: Float = 0
        var sunk: Float = 0
        for frame in begins..<(begins + Int(8 * fps)) {
            try DetonationWiringTests.step(made, frame, fps: fps)
            guard frame % 7 == 0 else { continue }
            let at = try Self.places(made)
            on = 0
            for ball in made.sphereView.last.values {
                let middle = SIMD3(ball.x, ball.y, ball.z)
                var (near, under) = (0, 0)
                for place in at {
                    let far = simd_distance(place, middle) / ball.w
                    deepest = max(deepest, 1 - far)
                    if far < 1.05 { near += 1 }
                    if far < 0.996 { under += 1 }
                }
                // Over what an even ball of the flock's reach has there.
                sunk = max(sunk, Float(under) / Float(max(near, 100)))
                on = max(on, Float(near) / Float(at.count) / (0.158 * pow(ball.w, 3)))
            }
        }
        let count = made.sphereView.last.count
        print(
            "spheres \(way): \(count), deepest \(deepest) of a radius, sunk \(sunk), "
                + "on one \(on) of even")
        #expect(count > 1 && on > 3)
        // By halves, a sphere's own turn of speed over the coast is not in the contact.
        #expect(deepest < (way == .halves ? 0.02 : 0.004))
    }

    @Test func whatIsInsideGetsOutWithoutAJump() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try Self.flock()
        for frame in 0..<240 { try DetonationWiringTests.step(made, frame, fps: 60) }
        made.directing = { $0.unseenSpheres = Self.standing([SIMD4(0.1, 0, 0, 0.35)]) }
        var before = try Self.places(made)
        var furthest: Float = 0
        for frame in 240..<300 {
            try DetonationWiringTests.step(made, frame, fps: 60)
            let at = try Self.places(made)
            if frame == 240 {
                let ball = try #require(made.sphereView.last[1])
                let middle = SIMD3(ball.x, ball.y, ball.z)
                #expect(before.contains { simd_distance($0, middle) < 0.5 * ball.w })
                for (now, was) in zip(at, before) where simd_distance(was, middle) < ball.w {
                    furthest = max(furthest, simd_distance(now, was))
                }
            }
            before = at
        }
        let ball = try #require(made.sphereView.last[1])
        let least = before.map { simd_distance($0, SIMD3(ball.x, ball.y, ball.z)) }.min() ?? 0
        print("spheres: moved out by \(furthest) in the first step, nearest \(least / ball.w)")
        #expect(furthest < 0.1 && least > 0.996 * ball.w)
    }

    @Test func overlappingSpheresLeaveTheFlockFinite() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try Self.flock()
        made.directing = { direction in
            direction.unseenSpheres = Self.standing(
                (0..<UnseenSpheres.most).map {
                    let turn = Float($0) * 0.9
                    return SIMD4(0.3 * cos(turn), 0.1 * Float($0 % 3), 0.3 * sin(turn), 0.25)
                })
        }
        for frame in 0..<300 { try DetonationWiringTests.step(made, frame, fps: 60) }
        #expect(made.splat.finite.count == 0)
        #expect(try Self.places(made).allSatisfy { simd_length($0).isFinite })
    }

    @Test func atZeroNothingChanges() throws {
        let made = [try Self.flock(lever: 0), try Self.flock(lever: 0)]
        for frame in 0..<120 {
            if frame == 30 { made[1].fire(.spheres) }
            for flock in made { try DetonationWiringTests.step(flock, frame, fps: 60) }
            #expect(made[1].unseenSpheres == .init())
            #expect(!made[1].passesAfterSteer(try #require(made[1].lastStep)).contains(.spheres))
        }
        #expect(try made[0].readPositions() == made[1].readPositions())
        #expect(try made[0].readVelocities() == made[1].readVelocities())
        #expect(try made[0].readLights() == made[1].readLights())
    }
}
