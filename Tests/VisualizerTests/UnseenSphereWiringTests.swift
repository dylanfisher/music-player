import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The unseen spheres (ADR 0544, 0549) on this Mac's GPU, brought in by hand: next to no particle is
/// inside one, whole, by halves or over the wide canvas, and many are on its surface, thin on a
/// crisp one and spread on a soft one; one a sphere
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
            (sphere.soft, sphere.draws) = (1, 0.3)
            return sphere
        }
        return frame
    }

    /// How the flock lies about `ball`, by hundredths of its radius out from its middle to twice it.
    static func lie(_ made: FlockRenderer, _ ball: SIMD4<Float>) throws -> [Int] {
        var lie = [Int](repeating: 0, count: 200)
        for place in try places(made) {
            let far = simd_distance(place, SIMD3(ball.x, ball.y, ball.z)) / ball.w
            if far < 2 { lie[Int(far * 100)] += 1 }
        }
        return lie
    }

    @Test(arguments: Way.allCases, [Float(0), 1]) func theSurfaceHolds(
        _ way: Way, soft: Float
    ) async throws {
        try await FlockPipelines.accentsBuilt()
        let fps = way == .halves ? 120.0 : 60
        let made = try Self.flock(way)
        let begins = Int(4 * fps)
        for frame in 0..<begins { try DetonationWiringTests.step(made, frame, fps: fps) }
        var amount: Float = 0
        made.directing = { direction in
            // Two that grow in and circle, as a drawn set does.
            amount = min(amount + 1 / Float(3 * fps), 1)
            let turn = 0.3 * amount
            var frame = Self.standing([
                SIMD4(0.35 * cos(turn), 0, 0.35 * sin(turn), 0.3 * amount),
                SIMD4(-0.4 * cos(turn), 0.1, -0.4 * sin(turn), 0.15 * amount),
            ])
            for index in frame.spheres.indices { frame.spheres[index].soft = soft }
            direction.unseenSpheres = frame
        }
        for frame in begins..<(begins + Int(8 * fps)) {
            try DetonationWiringTests.step(made, frame, fps: fps)
        }
        let ball = try #require(made.sphereView.last[1])
        let lie = try Self.lie(made, ball)
        let under = lie[..<(soft > 0 ? 82 : 98)].reduce(0, +)
        let skin = lie[82..<130].reduce(0, +)
        let thinnest =
            Float((82..<128).map { lie[$0..<($0 + 2)].reduce(0, +) }.max() ?? 0)
            / Float(max(skin, 1))
        print("spheres \(way) soft \(soft): under \(under), skin \(skin), thinnest \(thinnest)")
        #expect(skin > 300 && under < skin / 100)
        // A crisp one's skin is thin; a soft one's is spread through its push.
        if soft > 0 { #expect(thinnest < 0.15) } else { #expect(thinnest > 0.15) }
    }

    /// Some of the fast ones get in, up to what a sphere keeps, circle in there and stay in
    /// the light of a sphere that hides all behind it; when it keeps none, they come out.
    @Test(arguments: [Way.whole, .halves]) func someAreTrappedInside(_ way: Way) async throws {
        try await FlockPipelines.accentsBuilt()
        let fps = way == .halves ? 120.0 : 60
        let made = try Self.flock(way)
        for frame in 0..<Int(4 * fps) { try DetonationWiringTests.step(made, frame, fps: fps) }
        var amount: Float = 0
        var keeps: Float = 0.1
        made.directing = { direction in
            amount = min(amount + 1 / Float(3 * fps), 1)
            direction.unseenSpheres = Self.standing([SIMD4(0.3, 0, 0, 0.35 * amount)])
            direction.unseenSpheres.spheres[0].keeps = keeps
            (
                direction.unseenSpheres.spheres[0].pace, direction.unseenSpheres.spheres[0].wild,
                direction.unseenSpheres.spheres[0].eye
            ) = (1, 0.3, 0.15)
        }
        func inside() throws -> (share: Float, lit: Float) {
            let ball = try #require(made.sphereView.last[1])
            let lights = try made.readLights()
            let within = try Self.places(made).enumerated().filter {
                simd_distance($0.element, SIMD3(ball.x, ball.y, ball.z)) < 0.8 * ball.w
            }.map { lights[$0.offset] }
            let lit = within.filter { max($0.x, $0.y, $0.z) > 0 }.count
            return (
                Float(within.count) / Float(lights.count), Float(lit) / Float(max(within.count, 1))
            )
        }
        for frame in Int(4 * fps)..<Int(16 * fps) {
            try DetonationWiringTests.step(made, frame, fps: fps)
        }
        let full = try inside()
        keeps = 0
        for frame in Int(16 * fps)..<Int(18 * fps) {
            try DetonationWiringTests.step(made, frame, fps: fps)
        }
        let left = try inside()
        print("spheres \(way): \(full.share) inside, \(full.lit) lit, then \(left.share)")
        #expect(full.share > 0.005 && full.share < 0.1 && full.lit > 0.9)
        #expect(left.share < 0.05 * full.share)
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
        #expect(furthest < 0.1 && least > 0.82 * ball.w)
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
