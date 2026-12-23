import Foundation
import Metal
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The kernels one effect alone needs (`FlockOptionalKernel`): one that can't be built, as on
/// some Intel graphics, turns its effect off and nothing else.
@Suite(.largeStack) struct OptionalKernelsTests {
    /// A renderer without the kernels in `missing`, on the plain steer kernel alone, with their
    /// levers asked for and the steps' music hard: it steps and draws 120 frames with the
    /// effects off and finite places, and names the kernels in the stats line. Fails if a
    /// failure stops the pipelines, or its effect's lanes still reach the steer.
    @Test(arguments: [[.speciesField, .populationField], FlockOptionalKernel.allCases])
    func aKernelThatFailsTurnsItsEffectOff(_ missing: [FlockOptionalKernel]) throws {
        let device = try FlockRenderer.systemDevice()
        let failure = VisualizerError(description: "not on this GPU")
        let pipelines = try FlockPipelines(
            device: device,
            steers: .alongside { _, _, _ in { _, done in done(.failure(failure)) } },
            optionalKernel: { name in
                if missing.contains(where: { $0.rawValue == name }) { throw failure }
                return nil
            })
        #expect(pipelines.optional.failed == missing)
        let made = try FlockRenderer(device: device, particleCount: 4096, pipelines: pipelines)
        made.tuning[.director] = 1
        for lever in missing.flatMap(\.levers) {
            made.tuning[lever] = lever.range.upperBound
            #expect(made.tuning[lever] == 0, "\(lever)")
        }
        let note = try #require(made.drawNote)
        for kernel in missing { #expect(note.contains(kernel.rawValue)) }
        let target = try made.makeTarget(width: 320, height: 180)
        for frame in 0..<120 {
            let commands = try #require(made.makeCommandBuffer())
            made.encodeFrame(
                into: target, features: DirectorTests.hard(Double(frame) / 60), dt: 1.0 / 60,
                headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
            let step = try #require(made.lastStep)
            #expect(step.species.x == 0 && step.population.x == 0, "frame \(frame)")
            if missing.count > 2 {
                #expect(step.wave.x == 0 && step.wave.z == 0 && step.lightning.x == 0)
                #expect(step.swim.x == 0 && step.release.z == 0 && step.flash == .zero)
            }
        }
        #expect(try made.readPositions().allSatisfy { $0.x.isFinite && $0.y.isFinite })
        #expect(try made.pixels(of: target).contains { $0 > 0.01 })
    }

    /// Each kernel that fails is reported once, with its name and its effect's lever.
    @Test func aFailureIsReportedOnceByName() throws {
        let steer = try FlockPipelines.forDevice(FlockRenderer.systemDevice()).steerPipeline
        var reports: [String] = []
        let made = FlockOptionalPipelines(
            build: { name in
                if name == "speciesField" { throw VisualizerError(description: "no") }
                return steer
            }, report: { reports.append($0) })
        #expect(reports.count == 1 && made.failed == [.speciesField])
        #expect(reports.allSatisfy { $0.contains("speciesField") && $0.contains("speciesLife") })
    }
}
