import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// How a voice sings, on this Mac's GPU (ADR 0660): an open sound leaves the part's particles going
/// one way, a noisy one throws them about, and a rest opens a gap where the next line will leave.
@Suite(.serialized, .largeStack) struct VoiceMannerWiringTests {
    /// How far across the part its particles move, and how many are near its root, half a second into
    /// `manner`.
    private static func sung(_ manner: VoiceManner.Frame, out: Bool = true) throws -> (
        across: Float, near: Int
    ) {
        let made = try LeadPartWiringTests.flock(.whole, lift: 0)
        var led = try #require(made.direction?.leadPart)
        if !out { (led.hold, led.before, led.holds) = (0, 0, .zero) }
        made.directing = { [led] in ($0.leadPart, $0.voiceManner) = (led, manner) }
        for frame in 240..<285 { try DetonationWiringTests.step(made, frame, fps: 60) }
        let places = try BassNoteWiringTests.places(made)
        let speeds = try made.readVelocities()
        let right = try #require(made.pose).camera.right
        var (across, count, near) = (Float(0), 0, 0)
        for (place, speed) in zip(places, speeds) {
            let along = simd_dot(place, right)
            let off = simd_length(place - along * right)
            if (0.6...1).contains(along), off < 0.4 {
                let v = SIMD3(speed.x, speed.y, speed.z)
                across += simd_length(v - simd_dot(v, right) * right)
                count += 1
            }
            if (0.4...0.9).contains(along), off < 0.2 { near += 1 }
        }
        return (across / Float(max(count, 1)), near)
    }

    @Test func howItIsSungShapesThePart() async throws {
        try await FlockPipelines.accentsBuilt()
        var (open, noisy, rest) = (
            VoiceManner.Frame(), VoiceManner.Frame(), VoiceManner.Frame()
        )
        open.smooth = SIMD8(repeating: 1)
        noisy.noisy = SIMD8(repeating: 1)
        rest.room = 1
        let (none, smooth, frayed) = (
            try Self.sung(.init()), try Self.sung(open), try Self.sung(noisy)
        )
        let (home, room) = (try Self.sung(.init(), out: false), try Self.sung(rest, out: false))
        let told = "none \(none) open \(smooth) noisy \(frayed) home \(home) room \(room)"
        print("voice manner: \(told)")
        #expect(smooth.across < 0.8 * none.across, "\(told)")
        #expect(frayed.across > 1.2 * none.across && frayed.across > 3 * smooth.across, "\(told)")
        #expect(room.near * 2 < home.near, "\(told)")
    }

    /// What was sung goes to the particles at the part's end, by no lot. Fails if it lands anywhere else.
    @Test func whatWasSungGoesToThePartsEnd() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try LeadPartWiringTests.flock(.whole, lift: 0)
        let led = try #require(made.direction?.leadPart)
        let sung = Tempers.Gift(reach: 0.4, temper: SIMD3(1, 0, 0), isSung: true)
        var isGiven = false
        // Nothing has left the body before.
        let before = Set(try TemperWiringTests.tempers(made))
        made.directing = {
            $0.leadPart = led
            ($0.tempers.weight, $0.tempers.most, $0.tempers.gifts) = (1, 0.5, 700)
            $0.tempers.gift = isGiven ? nil : sung
            isGiven = true
        }
        for frame in 240..<270 { try DetonationWiringTests.step(made, frame, fps: 60) }
        let right = try #require(made.pose).camera.right
        try made.restoreOrder()
        let held = try TemperWiringTests.tempers(made)
        let places = try BassNoteWiringTests.places(made)
        // The newest temper is the one no particle had.
        let given = held.indices.filter { !before.contains(held[$0]) }.map { places[$0] }
        #expect(given.count > 100, "\(given.count)")
        let middle = given.reduce(.zero, +) / Float(max(given.count, 1))
        print("sung temper: \(given.count) round \(middle), right \(right)")
        #expect(
            simd_dot(middle, right) > 0.5 && simd_dot(middle, right) > 0.7 * simd_length(middle))
    }
}
