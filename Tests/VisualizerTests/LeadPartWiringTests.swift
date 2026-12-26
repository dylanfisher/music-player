import Foundation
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
        // Flocks past the edge (ADR 0603) would count as what is let go there.
        made.tuning[.smallFlocks] = 0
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

    /// How many particles are out past the grid's edge a while after a syllable let a puff go.
    static func drifted(_ way: Way, puffs: Bool) throws -> Int {
        let made = try flock(way, lift: 0)
        let led = try #require(made.direction?.leadPart)
        let fps = way == .halves ? 120 : 60
        var sung = VoicePuffs()
        var at: Float = 0
        made.directing = {
            $0.leadPart = led
            // A loud, held note every 0.4 s.
            if puffs {
                at += 1 / Float(fps)
                let pulse = exp(-at.truncatingRemainder(dividingBy: 0.4) / 0.09)
                sung.step(
                    VoicePuffs.Moment(
                        voice: 1, isSinging: true, syllable: pulse, band: 1, loudness: 1, calm: 0,
                        beatSeconds: 0.6, seed: 3), lever: 1, dt: 1 / Float(fps))
            }
            $0.voicePuffs = sung
        }
        let begins = (way == .wide ? 9 : 4) * fps
        for frame in begins..<(begins + fps) {
            try DetonationWiringTests.step(made, frame, fps: Double(fps))
        }
        let right = try #require(made.pose).camera.right
        // Past the grid's edge, where the guard stops the part, on the part's side of the body.
        let step = try #require(made.lastStep)
        let edge = FlockSpeedShaders.gridEdge * step.grid.z
        let past = (edge + 0.02)...(edge + VoicePuffShaders.room * step.reach.x)
        return try BassNoteWiringTests.places(made).filter {
            past.contains(simd_length($0)) && simd_dot($0, right) > 0.8 * simd_length($0)
        }.count
    }

    /// A syllable's puffs (ADR 0609) carry particles off past where the part ends.
    @Test(arguments: [Way.whole, .halves]) func aSyllableLetsAPuffGo(_ way: Way) async throws {
        try await FlockPipelines.accentsBuilt()
        let (with, without) = (
            try Self.drifted(way, puffs: true), try Self.drifted(way, puffs: false)
        )
        print("voice puffs \(way): \(with) out, \(without) without")
        // Other forces send some out too, more in halves; the puffs add one in 200 of the flock.
        #expect(with > without + DetonationWiringTests.count / 200, "\(with) \(without)")
    }

    /// A puff drawn to go past the eye, or into the lit half of the frame, stays in sight and ends in
    /// the dark (ADR 0609).
    @Test(arguments: [SIMD3<Float>(0.3, 0, 1), SIMD3(1, 0, 0), SIMD3(0.6, 0.8, 0)])
    func aPuffGoesIntoTheDark(_ way: SIMD3<Float>) throws {
        let columns = OccupancyCount.screenColumns
        let sight = VoicePuffShaders.Sight(
            right: SIMD3(1, 0, 0), up: SIMD3(0, 1, 0), back: SIMD3(0, 0, 1),
            // The body fills the right half.
            cells: (0..<OccupancyCount.screenCells).map { $0 % columns < columns / 2 ? 0 : 2 },
            at: { place in
                let depth = 1.4 - place.z
                return SIMD4(place.x / depth, 16 / 9 * place.y / depth, 0, depth)
            })
        let course = sight.course(SIMD3(0.4, 0.2, 0.8), simd_normalize(way), middle: .zero, far: 1)
        let end = sight.at(course.start + course.way)
        #expect(end.x > -1 && end.x < 0 && abs(end.y) < 1 && end.w > 0.8, "\(course) \(end)")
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
        if way == .wide {
            // The wide canvas spreads the limb thin and throws the body past its end, so there the
            // twentieth the pitch lifts most is followed itself.
            let lifted = zip(up, low).map { simd_dot($0 - $1, camera.up) }.sorted()
            let most = lifted[lifted.count * 19 / 20]
            #expect(most > 0.15, "\(most) up")
        } else {
            #expect(near(up, 1) > near(low, 1) && near(low, -1) > near(up, -1), "\(told)")
            #expect(near(up, 1) > near(none, 1) + none.count / 200, "\(told)")
        }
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
