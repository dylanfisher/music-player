import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// A leading line's part (ADR 0557) on this Mac's GPU: while the line sounds its particles gather
/// along the limb, raised or lowered by the pitch, and the rest of the flock is left as it was,
/// whole, steered by halves or over the wide canvas (ADR 0538).
@Suite(.serialized, .largeStack) struct LeadPartWiringTests {
    typealias Way = DetonationWiringTests.Way

    static func flock(_ way: Way, lift: Float?) throws -> FlockRenderer {
        let made = try DetonationWiringTests.flock(way)
        made.tuning[.leadLine] = 0
        let fps = way == .halves ? 120.0 : 60
        let begins = Int((way == .wide ? 8 : 3) * fps)
        for frame in 0..<begins {
            try DetonationWiringTests.step(made, frame, fps: fps)
            #expect(!made.passesAfterSteer(try #require(made.lastStep)).contains(.lead))
        }
        if let lift {
            var frame = LeadPart.Frame()
            (frame.hold, frame.before, frame.share) = (1, 1, 1)
            frame.holds = SIMD8(repeating: 1)
            (frame.root, frame.way) = (SIMD3(0.4, 0, 0), SIMD3(1, 0, 0))
            (frame.length, frame.width, frame.strands) = (1.2, 0.7, 5)
            frame.lifts = SIMD8(repeating: lift)
            made.directing = { [frame] in $0.leadPart = frame }
        }
        for frame in begins..<(begins + Int(fps)) {
            try DetonationWiringTests.step(made, frame, fps: fps)
        }
        return made
    }

    /// Where the particles are after a second of rest.
    static func rest(_ made: FlockRenderer) throws -> [SIMD3<Float>] {
        let led = try #require(made.direction?.leadPart)
        made.directing = {
            var frame = led
            (frame.hold, frame.holds, frame.homes) = (0, .zero, SIMD8(repeating: 1))
            $0.leadPart = frame
        }
        for frame in 240..<300 { try DetonationWiringTests.step(made, frame, fps: 60) }
        return try BassNoteWiringTests.places(made)
    }

    @Test(arguments: Way.allCases) func theLinesOwnFollowThePitch(_ way: Way) async throws {
        try await FlockPipelines.accentsBuilt()
        let none = try BassNoteWiringTests.places(Self.flock(way, lift: nil))
        let high = try Self.flock(way, lift: 1)
        #expect(high.passesAfterSteer(try #require(high.lastStep)).contains(.lead))
        let camera = try #require(high.pose).camera
        let (up, low) = (
            try BassNoteWiringTests.places(high),
            try BassNoteWiringTests.places(Self.flock(way, lift: -1))
        )
        // The end of the limb, over and under its way.
        func near(_ places: [SIMD3<Float>], _ side: Float) -> Int {
            let end = camera.right * 0.9 + camera.up * (0.35 * side)
            return places.filter { simd_distance($0, end) < 0.3 }.count
        }
        let told =
            "over \(near(up, 1)) \(near(low, 1)) \(near(none, 1)), under \(near(up, -1)) \(near(low, -1)) \(near(none, -1)) of \(none.count)"
        print("lead part \(way): \(told)")
        #expect(near(up, 1) > near(low, 1) && near(low, -1) > near(up, -1), "\(told)")
        // The wide canvas spreads the same particles too thin to gather more there than the body has.
        #expect(
            way == .wide
                ? near(up, 1) > 2 * near(low, 1)
                : near(up, 1) > near(none, 1) + none.count / 200, "\(told)")
        guard way == .whole else { return }
        // Let go, most of it is home a second later. Fails if it hangs where it was led.
        func out(_ places: [SIMD3<Float>]) -> Int {
            places.filter { simd_dot($0, camera.right) > 1.1 }.count
        }
        let rested = try Self.rest(high)
        print("lead part out: led \(out(up)), rested \(out(rested)), none \(out(none))")
        #expect(
            out(rested) - out(none) < (out(up) - out(none)) / 2,
            "\(out(up)) \(out(rested)) \(out(none))")
    }
}
