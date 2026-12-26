import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// A drop's acts on the flock (ADR 0543) on this Mac's GPU: each moves it as it says, by halves
/// too, and with none asked for the flock is the same to the bit.
@Suite(.serialized, .largeStack) struct DropActWiringTests {
    /// The flock's places after half a second of `act`, 4 s in.
    static func places(_ act: DropActs.Act?, halves: Bool = false) throws -> [SIMD3<Float>] {
        let fps = halves ? 120.0 : 60
        let made = try DetonationWiringTests.flock(lever: 0, halves ? .halves : .whole)
        made.tuning[.dropActs] = 0
        // The track's own turn and stirring move how far the flock reaches by a hundredth.
        made.tuning[.drawnWiring] = 0
        var frame = DropActs.Frame()
        (frame.amount, frame.before, frame.seed, frame.lobes) = (1, 1, 11, 11)
        if let act { frame.act = act }
        for step in 0..<Int(4.5 * fps) {
            let runs = act != nil && step >= Int(4 * fps)
            made.directing = { [frame] in if runs { $0.dropAct = frame } }
            try DetonationWiringTests.step(made, step, fps: fps)
            let passes = made.passesAfterSteer(try #require(made.lastStep))
            #expect(passes.contains(.dropAct) == runs)
        }
        return try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
    }

    @Test(arguments: [false, true]) func eachActMovesTheFlock(halves: Bool) async throws {
        try await FlockPipelines.accentsBuilt()
        /// The middle distance from the flock's own middle.
        func reach(_ at: [SIMD3<Float>]) -> Float {
            let middle = at.reduce(.zero, +) / Float(at.count)
            return at.map { simd_distance($0, middle) }.sorted()[at.count / 2]
        }
        let still = try Self.places(nil, halves: halves)
        let rest = reach(still)
        for act in DropActs.Act.allCases {
            let at = try Self.places(act, halves: halves)
            #expect(at.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
            let now = reach(at) / rest
            let gone = zip(at, still).reduce(0) { $0 + simd_distance($1.0, $1.1) }
            let moved = gone / Float(at.count) / rest
            print("drop act \(act) halves \(halves): reach \(now) of rest, moved \(moved)")
            #expect(moved > 0.2, "\(act)")
            if act == .pull { #expect(now < 0.8) }
            if act == .stretch { #expect(now > 1.05) }
        }
    }
}
