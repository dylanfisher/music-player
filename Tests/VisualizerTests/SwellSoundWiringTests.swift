import Foundation
import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// A swell's sound (ADR 0550) on this Mac's GPU, by halves too: the wobble moves the flock at its
/// rate and never as one, the noise stirs it, and with neither the pass doesn't run.
@Suite(.serialized, .largeStack) struct SwellSoundWiringTests {
    /// The places of the flock 1, 4, 10 and 36 steps of a 60th after `sound` starts, 4 s in.
    /// The early ones show the push itself; the later ones also hold how far two runs drift apart.
    static func places(_ sound: SwellSoundFrame, halves: Bool) throws -> [[SIMD3<Float>]] {
        let fps = halves ? 120.0 : 60
        let made = try DetonationWiringTests.flock(lever: 0, halves ? .halves : .whole)
        let (from, hz) = (Int(4 * fps), 2.0)
        var seen: [[SIMD3<Float>]] = []
        for step in 0..<Int(5.1 * fps) {
            if [1, 4, 10, 36].contains(where: { step == from + $0 * Int(fps) / 60 }) {
                seen.append(try MomentumWiringTests.places(made))
            }
            var frame = sound
            frame.rate = Float(hz)
            frame.phase = Float(2 * .pi * hz * Double(step - from) / fps)
            frame.turned = Float(step - from) * 0.05
            made.directing = { [frame] in if step >= from { $0.swellSound = frame } }
            try DetonationWiringTests.step(made, step, fps: fps)
            #expect(
                made.passesAfterSteer(try #require(made.lastStep)).contains(.dropAct)
                    == (step >= from && sound.runs))
        }
        return seen
    }

    /// How far the particles are from where they are without it, the mean of the ways, and the
    /// mean of how far.
    static func moved(_ with: [SIMD3<Float>], _ without: [SIMD3<Float>]) -> (Float, Float) {
        let ways = zip(with, without).map { $0 - $1 }
        let count = Float(ways.count)
        return (
            simd_length(ways.reduce(SIMD3<Float>.zero, +) / count),
            ways.reduce(0) { $0 + simd_length($1) } / count
        )
    }

    @Test(arguments: [false, true]) func theSoundMovesPartsOfTheFlock(halves: Bool) async throws {
        try await FlockPipelines.accentsBuilt()
        let still = try Self.places(SwellSoundFrame(), halves: halves)
        for name in ["rock", "stir"] {
            var sound = SwellSoundFrame()
            sound.seed = 9
            if name == "control" { (sound.rock, sound.rocked) = (0.002, 0.002) }
            if name == "rock" { (sound.rock, sound.rocked) = (1, 1) }
            if name == "stir" { (sound.stir, sound.stirred, sound.fine) = (1, 1, 0.5) }
            let there = try Self.places(sound, halves: halves)
            #expect(there[3].allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
            let moved = zip(there, still).map { Self.moved($0, $1) }
            print("sound halves \(halves), \(name): \(moved.map { "\($0.0) of \($0.1)" })")
            if name == "control" { continue }
            #expect(moved[3].1 > 0.02)
            // By halves two runs drift apart by more than the push, so only whole ones tell.
            if !halves { #expect(moved[1].0 < 0.35 * moved[1].1) }
        }
    }

    /// What it costs at 2M: the GPU's time for a step while both run, and with neither.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SWELL_SOUND_COST"] != nil))
    func theCostOfTheSound() async throws {
        var sound = SwellSoundFrame()
        (sound.rock, sound.rocked, sound.rate, sound.seed) = (0.7, 0.7, 2, 5)
        (sound.stir, sound.stirred, sound.fine) = (0.7, 0.7, 0.5)
        try await Self.cost("swell's sound", off: [.swellStir, .wobbleRock]) { [sound] in
            $0.swellSound = sound
        }
    }

    /// Prints the GPU's time at 2M for a step with `gives` and without, a second each in turn.
    static func cost(
        _ name: String, off: [Tune], _ gives: @escaping (inout Direction) -> Void
    ) async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        made.follow(track: VisualizedTrack(title: "Hard", artist: nil, genre: "Techno"), seed: 7)
        for held in [Tune.macroEvents, .directorComet, .cannon, .dropActs, .momentum] + off {
            made.tuning[held] = 0
        }
        var times: [Bool: [Double]] = [:]
        for step in 0..<1500 {
            let runs = step / 60 % 2 == 1
            made.directing = { if runs { gives(&$0) } }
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
                "cost of \(name), \(runs): \(all.count) steps, mean "
                    + "\(all.reduce(0, +) / Double(all.count)) ms, median "
                    + "\(sorted[all.count / 2]), p95 \(sorted[all.count * 95 / 100]), worst "
                    + "\(sorted[all.count - 1])")
        }
        #expect(times.count == 2)
    }
}
