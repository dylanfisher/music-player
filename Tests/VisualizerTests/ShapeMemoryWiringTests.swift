import Foundation
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// What hits leave in the flock (ADR 0551) on this Mac's GPU, by halves too: a dent holds a hollow
/// open against the form, which fills again as it heals.
@Suite(.serialized, .largeStack) struct ShapeMemoryWiringTests {
    /// How many particles are in the middle of a dent, half a second before it, 1.5 s into it
    /// and 3 s after it is gone; `depth` 0 for none.
    static func inside(_ depth: Float, halves: Bool) throws -> [Int] {
        let fps = halves ? 120.0 : 60
        let made = try DetonationWiringTests.flock(lever: 0, halves ? .halves : .whole)
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .sphere)!)
        var memory = ShapeMemoryFrame()
        (memory.marks[0].place, memory.marks[0].way) = ([0.5, 0, 0], [1, 0, 0])
        (memory.marks[0].radius, memory.marks[0].seed) = (0.45, 9)
        (memory.marks[0].depth, memory.marks[0].before) = (depth, depth)
        var seen: [Int] = []
        for step in 0..<Int(9 * fps) {
            let at = Double(step) / fps
            let runs = depth > 0 && at >= 4 && at < 5.5
            made.directing = { [memory] in if runs { $0.shapeMemory = memory } }
            try DetonationWiringTests.step(made, step, fps: fps)
            let u = try #require(made.lastStep)
            #expect(made.passesAfterSteer(u).contains(.dropAct) == runs)
            guard [3.5, 5.4, 8.5].contains(where: { Int($0 * fps) == step }) else { continue }
            let facing = try #require(made.pose).camera.facing
            let middle =
                SIMD3(u.thrown.x, u.thrown.y, u.thrown.z) + u.reach.x * (facing * [0.55, 0, 0])
            seen.append(
                try MomentumWiringTests.places(made).filter {
                    simd_distance($0, middle) < 0.25 * u.reach.x
                }.count)
        }
        return seen
    }

    @Test(arguments: [false, true]) func aDentHoldsAndHeals(halves: Bool) async throws {
        try await FlockPipelines.accentsBuilt()
        let (without, with) = (
            try Self.inside(0, halves: halves), try Self.inside(1, halves: halves)
        )
        print("memory halves \(halves): without \(without), with \(with)")
        // By halves two runs differ by some hundredths before the mark, so only whole ones tell.
        if !halves { #expect(with[0] == without[0]) }
        #expect(with[1] < without[1] / 2)
        #expect(with[2] > with[1])
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_MEMORY_COST"] != nil))
    func theCostOfTheMarks() async throws {
        var memory = ShapeMemoryFrame()
        for (index, kind) in [ShapeMemoryFrame.Kind.dent, .tear, .piece].enumerated() {
            memory.marks[index].kind = kind
            memory.marks[index].place = [0.5 - 0.5 * Float(index), 0.2, 0]
            (memory.marks[index].radius, memory.marks[index].seed) = (0.45, Float(index + 3))
            (memory.marks[index].depth, memory.marks[index].before) = (0.8, 0.8)
        }
        try await SwellSoundWiringTests.cost("three marks", off: [.shapeMemory]) { [memory] in
            $0.shapeMemory = memory
        }
    }
}
