import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The flocks of their own on the GPU (ADR 0603).
@Suite(.serialized, .largeStack) struct SmallFlockWiringTests {
    struct Flock {
        var at: SIMD3<Float>
        var size: Float
        var mass: Float
        var life: Float
    }

    /// The flocks that live now, as the last step left them.
    static func flocks(_ made: FlockRenderer) throws -> [Flock] {
        guard let sums = made.largerWorld.sums else { return [] }
        let stride = MemoryLayout<SIMD4<Float>>.stride
        let count = SmallFlockShaders.most * SmallFlockShaders.stateLanes
        let read = try #require(
            made.device.makeBuffer(length: count * stride, options: .storageModeShared))
        let commands = try #require(made.makeCommandBuffer())
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: sums, sourceOffset: sums.length - count * stride, to: read,
            destinationOffset: 0, size: count * stride)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let lanes = read.contents().bindMemory(to: SIMD4<Float>.self, capacity: count)
        return (0..<SmallFlockShaders.most).compactMap { slot in
            let (at, going, along) = (lanes[4 * slot], lanes[4 * slot + 1], lanes[4 * slot + 2])
            guard along.w > 0 else { return nil }
            return Flock(
                at: SIMD3(at.x, at.y, at.z), size: at.w, mass: going.w, life: along.w)
        }.sorted { $0.mass > $1.mass }
    }

    private static func run(lever: Double, inParts: Bool) throws -> FlockRenderer {
        let made = try HalfSteerTests.flock(count: 65536, inParts: inParts)
        made.tuning[.smallFlocks] = lever
        // A track and a look that lean to them.
        made.directing = {
            guard $0.largerWorld.flocks.weight > 0 else { return }
            $0.largerWorld.flocks.open = 1
            $0.largerWorld.flocks.extra = SmallFlocks.mostExtra
        }
        made.follow(track: VisualizedTrack(title: "flocks", artist: nil, genre: nil), seed: 7)
        var shaping = AudioShaping()
        for frame in 0..<1200 {
            try autoreleasepool {
                let commands = try #require(made.makeCommandBuffer())
                let features = shaping.features(
                    live: DirectorTests.hard(Double(frame) / 60), mode: .live, smoothingSeconds: 0,
                    dt: 1 / 60)
                made.encodeStep(features: features, dt: 1 / 60, on: commands)
                commands.commit()
                if frame % 30 == 0 { commands.waitUntilCompleted() }
            }
        }
        return made
    }

    /// Over 20 s some gather, of uneven sizes, and hold particles, stepped whole or in parts; the
    /// same seed and music gather the same large one. The camera's counts come a frame sooner or
    /// later, so two runs are never the same to the last bit.
    @Test(arguments: [false, true]) func someGatherAndHold(inParts: Bool) throws {
        let made = try Self.run(lever: 1, inParts: inParts)
        let flocks = try Self.flocks(made)
        print("small flocks, parts \(inParts): \(flocks)")
        #expect(flocks.count { $0.mass > SmallFlockShaders.least } >= 2)
        #expect(flocks.allSatisfy { $0.mass < 2.5 && $0.size < 1.5 && $0.at.x.isFinite })
        #expect(try made.readPositions().allSatisfy { $0.x.isFinite && $0.y.isFinite })
        guard !inParts else { return }
        let again = try Self.flocks(Self.run(lever: 1, inParts: false))
        #expect(simd_distance(again[0].at, flocks[0].at) < 0.1)
    }

    /// At 0 the larger world's own kernel runs, and no particle past its share may leave.
    @Test func aLeverOf0RunsNone() throws {
        let made = try Self.run(lever: 0, inParts: false)
        #expect(try #require(made.lastStep).world.w == 0)
        #expect(made.direction?.largerWorld.flocks == SmallFlocks.Frame())
    }
}
