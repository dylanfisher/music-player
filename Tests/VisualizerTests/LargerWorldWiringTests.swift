import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The world past the old edge on the GPU (ADR 0573).
@Suite(.serialized, .largeStack) struct LargerWorldWiringTests {
    /// How many stand past the old edge and past the first grid, and the reach the camera frames.
    private static func run(
        _ music: (Double) -> LiveFeatures, lever: Double, inParts: Bool, seconds: Double,
        count: Int = 65536, seed: UInt32 = 7
    ) throws -> (out: Int, far: Int, reach: Float, fastest: Float) {
        let made = try HalfSteerTests.flock(count: count, inParts: inParts)
        made.tuning[.largerWorld] = lever
        made.tuning[.escapeStrands] = 0
        made.follow(track: VisualizedTrack(title: "world", artist: nil, genre: nil), seed: seed)
        var shaping = AudioShaping()
        for frame in 0..<Int(seconds * 60) {
            try autoreleasepool {
                let commands = try #require(made.makeCommandBuffer())
                let features = shaping.features(
                    live: music(Double(frame) / 60), mode: .live, smoothingSeconds: 0, dt: 1 / 60)
                made.encodeStep(features: features, dt: 1 / 60, on: commands)
                commands.commit()
                if frame % 30 == 0 { commands.waitUntilCompleted() }
            }
        }
        let places = try made.readPositions().map { simd_length(SIMD3($0.x, $0.y, $0.z)) }
        #expect(places.allSatisfy { $0.isFinite })
        let half = FlockSpace.gridHalfWidth
        let fastest =
            zip(places, try made.readVelocities()).filter { $0.0 > half }
            .map { simd_length(SIMD3($0.1.x, $0.1.y, $0.1.z)) }.max() ?? 0
        return (
            places.count { $0 > LargerWorldGrid.border * half }, places.count { $0 > half },
            try #require(try made.readCounts().reach), fastest
        )
    }

    /// Over 20 s of hard music some leave and roam past the old grid, stepped whole or in parts,
    /// never more than the share that may, and the reach the camera frames stays. At 0 none passes
    /// the old guard.
    @Test(arguments: [false, true]) func hitsSendAFewOutForGood(inParts: Bool) throws {
        let count = 65536
        let on = try Self.run(DirectorTests.hard, lever: 1, inParts: inParts, seconds: 20)
        let off = try Self.run(DirectorTests.hard, lever: 0, inParts: inParts, seconds: 20)
        print("larger world, parts \(inParts): \(on) and at 0 \(off)")
        #expect(on.far > count / 1000)
        #expect(Float(on.far) < 1.1 * LargerWorld.most * Float(count))
        #expect(off.far == 0)
        #expect(abs(on.reach / off.reach - 1) < 0.1)
    }

    /// Calm music throws nothing out (rule 6), and what is called out to the empty part of the view
    /// (ADR 0578) goes at a slow pace, one by one.
    @Test func calmMusicLetsAFewDriftOut() throws {
        let count = 65536
        let on = try Self.run(
            DirectorTests.ambient, lever: 1, inParts: false, seconds: 20, count: count, seed: 11)
        #expect(on.far > count / 1000, "\(on)")
        #expect(Float(on.far) < 1.1 * LargerWorld.most * Float(count))
        #expect(on.fastest < 1.5)
    }
}
