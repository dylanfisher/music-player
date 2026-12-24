import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// A bass note (ADR 0542) on this Mac's GPU: while it sounds, the particles of its lump go its way
/// and the body's other side doesn't, whole, steered by halves or over the wide canvas (ADR
/// 0538), and with no note the pass doesn't run.
@Suite(.serialized, .largeStack) struct BassNoteWiringTests {
    typealias Way = DetonationWiringTests.Way

    /// A flock 3 s or more into hard music, with `lump` given it from then on.
    static func flock(_ way: Way, lump: BassNotes.Lump?) throws -> FlockRenderer {
        let made = try DetonationWiringTests.flock(way)
        made.tuning[.bassNotes] = 0
        let fps = way == .halves ? 120.0 : 60
        // The wide canvas takes a while to come on.
        let begins = Int((way == .wide ? 8 : 3) * fps)
        for frame in 0..<begins {
            try DetonationWiringTests.step(made, frame, fps: fps)
            #expect(!made.passesAfterSteer(try #require(made.lastStep)).contains(.bass))
        }
        if let lump { made.directing = { $0.bassNotes.lumps[0] = lump } }
        #expect(made.canvas.isOn == (way == .wide))
        for frame in begins..<(begins + Int(0.4 * fps)) {
            try DetonationWiringTests.step(made, frame, fps: fps)
        }
        return made
    }

    /// `made`'s particles from the bound's middle in the body's own space, which the wide canvas
    /// stretches along its axis, in body radii.
    static func places(_ made: FlockRenderer) throws -> [SIMD3<Float>] {
        let step = try #require(made.lastStep)
        let axis = SIMD3(step.wide.0.x, step.wide.0.y, step.wide.0.z)
        func own(_ at: SIMD4<Float>) -> SIMD3<Float> {
            let place = SIMD3(at.x, at.y, at.z)
            return place - step.wide.0.w * simd_dot(place, axis) * axis
        }
        return try made.readPositions().map { (own($0) - own(step.thrown)) / step.reach.x }
    }

    /// The lump on the side of the frame where the flock is thickest, whatever its form.
    @Test(arguments: Way.allCases) func aNoteMovesItsPartAlone(_ way: Way) async throws {
        try await FlockPipelines.accentsBuilt()
        let still = try Self.flock(way, lump: nil)
        let before = try Self.places(still)
        let camera = try #require(still.pose).camera
        var most = (count: 0, place: SIMD3<Float>.zero)
        for index in 0..<24 {
            let angle = Float(index % 8) * .pi / 4
            let place = SIMD3(0.5 * cos(angle), 0.5 * sin(angle), 0.4 * Float(index / 8 - 1))
            let count = before.filter {
                simd_distance($0, Self.world(place, camera)) < 0.3
            }.count
            if count > most.count { most = (count, place) }
        }
        var lump = BassNotes.Lump()
        lump.place = most.place
        lump.way = simd_normalize(SIMD3(most.place.x, most.place.y, 0))
        (lump.radius, lump.push, lump.before, lump.seed) = (0.45, 1, 1, 9)
        let made = try Self.flock(way, lump: lump)
        #expect(made.passesAfterSteer(try #require(made.lastStep)).contains(.bass))
        let (middle, out) = (Self.world(lump.place, camera), Self.world(lump.way, camera))
        var (near, far): ([Float], [Float]) = ([], [])
        for (from, to) in zip(before, try Self.places(made)) {
            let moved = simd_dot(to - from, out)
            if simd_distance(from, middle) < 0.3 { near.append(moved) }
            if simd_dot(from, out) < -0.4 { far.append(abs(moved)) }
        }
        func mean(_ all: [Float]) -> Float { all.reduce(0, +) / Float(max(all.count, 1)) }
        let told = "near \(near.count) \(mean(near)), far \(far.count) \(mean(far))"
        print("bass \(way): \(told)")
        #expect(near.count > 100 && far.count > 100, "\(told)")
        // By halves two runs drift apart by about 0.05 with no note, so it stands out less.
        let (least, over): (Float, Float) = way == .halves ? (0.05, 1.1) : (0.07, 1.5)
        #expect(mean(near) > least && mean(near) > over * mean(far), "\(told)")
    }

    /// `at`, on the frame `camera` sees, in the world.
    static func world(_ at: SIMD3<Float>, _ camera: FlockCamera) -> SIMD3<Float> {
        camera.right * at.x + camera.up * at.y + camera.back * at.z
    }
}
