import Foundation
import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The flock's spin (ADR 0546) on this Mac's GPU: it turns the flock its way, by halves too, and a
/// faster one takes it wider.
@Suite(.serialized, .largeStack) struct MomentumWiringTests {
    /// How the flock goes round the formations' axis, in radians a second, and how far
    /// from it all but a twentieth keep, after 2.5 s of `spin`, 4 s in.
    static func turned(_ spin: Float, halves: Bool) throws -> (rate: Float, round: Float) {
        let fps = halves ? 120.0 : 60
        let made = try DetonationWiringTests.flock(lever: 0, halves ? .halves : .whole)
        var frame = MomentumFrame()
        (frame.spin, frame.before, frame.seed) = (spin, spin, 5)
        var before: [SIMD3<Float>] = []
        for step in 0..<Int(6.5 * fps) {
            if step == Int(6.25 * fps) { before = try places(made) }
            let runs = spin != 0 && step >= Int(4 * fps)
            made.directing = { [frame] in if runs { $0.momentum = frame } }
            try DetonationWiringTests.step(made, step, fps: fps)
            #expect(
                made.passesAfterSteer(try #require(made.lastStep)).contains(.dropAct) == runs)
        }
        let after = try places(made)
        #expect(after.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
        let uniforms = try #require(made.lastStep).axis
        let axis = SIMD3(uniforms.x, uniforms.y, uniforms.z)
        let turns = zip(before, after).map { from, to -> (Float, Float) in
            let (a, b) = (from - simd_dot(from, axis) * axis, to - simd_dot(to, axis) * axis)
            return (
                atan2(simd_dot(simd_cross(a, b), axis), simd_dot(a, b)) / 0.25, simd_length(b)
            )
        }
        return (
            turns.reduce(0) { $0 + $1.0 } / Float(turns.count),
            turns.map(\.1).sorted()[turns.count * 19 / 20]
        )
    }

    static func places(_ made: FlockRenderer) throws -> [SIMD3<Float>] {
        try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
    }

    @Test(arguments: [false, true]) func theSpinTurnsAndWidensTheFlock(halves: Bool) async throws {
        try await FlockPipelines.accentsBuilt()
        let still = try Self.turned(0, halves: halves)
        let slow = try Self.turned(0.8, halves: halves)
        let back = try Self.turned(-0.8, halves: halves)
        let fast = try Self.turned(2.4, halves: halves)
        print("spin halves \(halves): still \(still), slow \(slow), back \(back), fast \(fast)")
        #expect(slow.rate > still.rate + 0.2)
        #expect(back.rate < still.rate - 0.2)
        #expect(fast.rate > slow.rate)
        #expect(fast.round > 1.05 * still.round)
    }

    /// What the spin costs at 2M: the GPU's time for a step while it runs, and with none.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_MOMENTUM_COST"] != nil))
    func theCostOfASpin() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        made.follow(track: VisualizedTrack(title: "Hard", artist: nil, genre: "Techno"), seed: 7)
        for held in [Tune.macroEvents, .directorComet, .cannon, .dropActs, .momentum] {
            made.tuning[held] = 0
        }
        var frame = MomentumFrame()
        (frame.spin, frame.before, frame.slip, frame.seed) = (1, 1, 0.4, 5)
        var times: [Bool: [Double]] = [:]
        for step in 0..<1500 {
            let runs = step / 60 % 2 == 1
            made.directing = { [frame] in if runs { $0.momentum = frame } }
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(
                features: DirectorTests.hard(Double(step) / 60), dt: 1 / 60, on: commands)
            commands.commit()
            await commands.completed()
            guard step >= 240 else { continue }
            times[runs, default: []].append((commands.gpuEndTime - commands.gpuStartTime) * 1000)
        }
        for (runs, all) in times {
            let sorted = all.sorted()
            print(
                "spin cost \(runs): \(all.count) steps, mean "
                    + "\(all.reduce(0, +) / Double(all.count)) ms, median "
                    + "\(sorted[all.count / 2]), p95 \(sorted[all.count * 95 / 100]), worst "
                    + "\(sorted[all.count - 1])")
        }
        #expect(times.count == 2)
    }
}
