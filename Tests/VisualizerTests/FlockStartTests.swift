import Choreography
import Metal
import Testing
import simd

@testable import Visualizer

/// The flock's start, drawn from a play's seed (ADR 0626).
@Suite(.serialized, .largeStack) struct FlockStartTests {
    private static func renderer() throws -> FlockRenderer {
        try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 20_000)
    }

    /// Where a particle started before there were seeds, as the kernel works it out.
    private static func today(_ id: UInt32) -> SIMD3<Float> {
        func hash(_ value: UInt32) -> UInt32 {
            var x = value
            x ^= x >> 16
            x &*= 0x7FEB_352D
            x ^= x >> 15
            x &*= 0x846C_A68B
            x ^= x >> 16
            return x
        }
        func random(_ seed: UInt32) -> Float { Float(hash(seed)) / 4_294_967_296 }
        func inBall(_ a: UInt32, _ b: UInt32, _ c: UInt32) -> SIMD3<Float> {
            let z = random(a) * 2 - 1
            let angle = random(b) * 6.2831853
            let round = max(0, 1 - z * z).squareRoot()
            return SIMD3(round * cos(angle), round * sin(angle), z) * pow(random(c), 1 / 3)
        }
        let clump = hash(id &* 3 &+ 1) % 6
        let center = inBall(clump * 7 + 11, clump * 7 + 12, clump * 7 + 13) * 0.6
        return center + inBall(id * 5 + 101, id * 5 + 102, id * 5 + 103) * 0.35
    }

    private static func places(_ renderer: FlockRenderer) throws -> [SIMD3<Float>] {
        try renderer.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
    }

    /// Fails if the seed is left out of the start, or the start with none has moved.
    @Test func aSeedDrawsItsOwnStartAndNoneKeepsTodays() throws {
        let renderer = try Self.renderer()
        let none = try Self.places(renderer)
        for id in stride(from: 0, to: none.count, by: 997) {
            #expect(simd_distance(none[id], Self.today(UInt32(id))) < 1e-4)
        }
        try renderer.start(seed: 1)
        let one = try Self.places(renderer)
        try renderer.start(seed: 2)
        let two = try Self.places(renderer)
        try renderer.start(seed: 1)
        #expect(try Self.places(renderer) == one)
        #expect(one != none)
        #expect(one != two)
    }

    /// Fails if a drawn start leaves the flock's bound, or its shares don't reach everyone.
    @Test func everyDrawnStartLiesInTheBound() throws {
        for seed in UInt32(0)..<500 {
            let clumps = FlockStart.clumps(seed: seed)
            #expect((2...12).contains(clumps.count))
            #expect(clumps.last?.center.w == 1)
            for clump in clumps {
                let axes = [clump.long, clump.across, clump.thin].map {
                    simd_length(SIMD3($0.x, $0.y, $0.z))
                }
                let reach =
                    axes.max()! + simd_length(SIMD3(clump.bend.x, clump.bend.y, clump.bend.z))
                let center = SIMD3(clump.center.x, clump.center.y, clump.center.z)
                #expect(simd_length(center) + reach <= FlockStart.bound + 1e-4, "seed \(seed)")
            }
        }
        let renderer = try Self.renderer()
        for seed in UInt32(3)..<8 {
            try renderer.start(seed: seed)
            #expect(try Self.places(renderer).allSatisfy { simd_length($0) <= 0.951 })
            #expect(
                try renderer.readVelocities().allSatisfy {
                    simd_length(SIMD3($0.x, $0.y, $0.z)) < 0.5
                })
        }
    }

    /// The first track known before a frame starts the flock; after a frame none does. Fails if
    /// the frames never start it, or start over a flock that has been drawn.
    @Test func theFramesStartOnlyAFlockNoOneHasSeen() throws {
        let track = VisualizedTrack(title: "Start", artist: nil, genre: nil)
        for drawsFirst in [false, true] {
            let renderer = try Self.renderer()
            let frames = FlockFrames(
                renderer: renderer, tier: 20_000, tuning: TuningValues(), gpuTimes: GPUTimes()
            ) { _ in }
            frames.take([.track(nil, seed: 4)])
            #expect(renderer.startSeed == nil)
            if drawsFirst {
                frames.window(open: true, visible: true, miniaturized: false)
                _ = frames.frame()
            }
            frames.take([.track(track, seed: 5)])
            #expect(renderer.startSeed == (drawsFirst ? nil : 5))
        }
    }
}
