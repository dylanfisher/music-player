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

    private static func run(
        lever: Double, inParts: Bool, mingle: Float = 0, prepare: (FlockRenderer) -> Void = { _ in }
    ) throws -> FlockRenderer {
        let made = try HalfSteerTests.flock(count: 65536, inParts: inParts)
        made.tuning[.smallFlocks] = lever
        // A track and a look that lean to them.
        made.directing = {
            guard $0.largerWorld.flocks.weight > 0 else { return }
            $0.largerWorld.flocks.open = 1
            $0.largerWorld.flocks.extra = SmallFlocks.mostExtra
            $0.largerWorld.flocks.mingle = mingle
        }
        prepare(made)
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

    /// Mingling (ADR 0604) leaves less of the body sparse beside what is dense, and the flocks live on.
    @Test func minglingSendsTheFuzzHome() throws {
        func sparse(_ made: FlockRenderer) throws -> Int {
            let settle = try #require(made.lastStep).steer.z
            let edge = LargerWorldGrid.border * FlockSpace.gridHalfWidth
            return try zip(made.readPositions(), made.readVelocities()).count { place, moving in
                simd_length(SIMD3(place.x, place.y, place.z)) < edge
                    && moving.w < 0.5 * FuzzHome.loose * settle
            }
        }
        let apart = try Self.run(lever: 1, inParts: false)
        let mingled = try Self.run(lever: 1, inParts: false, mingle: 1)
        let counts = try (sparse(apart), sparse(mingled))
        print("fuzz apart and mingled: \(counts), \(try Self.flocks(mingled))")
        #expect(Double(counts.1) < 0.95 * Double(counts.0))
        #expect(try !Self.flocks(mingled).isEmpty)
    }

    /// Most of what is outside has a scheme's color where the wash toward white had left it gray.
    @Test func theFlocksAreColored() throws {
        func vivid(lever: Double) throws -> Float {
            let made = try Self.run(lever: lever, inParts: false) { made in
                made.tuning[.palette] = Double(Palette.allCases.firstIndex(of: .hues)!)
                let before = made.directing
                made.directing = {
                    before?(&$0)
                    ($0.ambience.white, $0.whiteness) = (1, 0)
                }
            }
            let edge = LargerWorldGrid.border * FlockSpace.gridHalfWidth * 1.1
            let each = try zip(made.readPositions(), made.readLights()).compactMap {
                place, light -> Float? in
                let rgb = SIMD3(light.x, light.y, light.z)
                guard simd_length(SIMD3(place.x, place.y, place.z)) > edge, rgb.max() > 0 else {
                    return nil
                }
                return (rgb.max() - rgb.min()) / rgb.max()
            }
            return try #require(each.sorted().dropFirst(each.count / 2).first)
        }
        let (without, with) = try (vivid(lever: 0), vivid(lever: 1))
        print("vivid outside without and with: \(without) \(with)")
        #expect(with > without + 0.2)
    }

    /// At 0 the larger world's own kernel runs, and no particle past its share may leave.
    @Test func aLeverOf0RunsNone() throws {
        let made = try Self.run(lever: 0, inParts: false)
        #expect(try #require(made.lastStep).world.w == 0)
        #expect(try #require(made.lastStep).pulse.z == 0)
        #expect(made.direction?.largerWorld.flocks == SmallFlocks.Frame())
    }
}
