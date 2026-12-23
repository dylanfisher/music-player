import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The flock over one picture across two displays (ADR 0538): the owner's two stay lit, and a
/// 16:9 frame has nothing of it.
@Suite(.serialized, .largeStack) struct WideCanvasWiringTests {
    static func renderer(_ count: Int, wide: Double, seed: UInt32 = 7) throws -> FlockRenderer {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: count)
        renderer.canvas.compilesNow = true
        renderer.tuning[.wideCanvas] = wide
        renderer.follow(track: VisualizedTrack(title: "wide", artist: nil, genre: nil), seed: seed)
        return renderer
    }

    /// Up to 16:9 the lever changes no uniform, and the kernels are the ones with no wide code.
    @Test func aFrameUpTo16By9IsUntouched() throws {
        let made = try [0, 1].map { try Self.renderer(1024, wide: $0) }
        for frame in 0..<240 {
            let features = DirectorTests.hard(Double(frame) / 60)
            let bytes = made.map { renderer in
                let uniforms = renderer.makeUniforms(
                    features, dt: 1 / 60, headroom: 1, width: 1920, height: 1080)
                #expect(uniforms.wide.0 == .zero && uniforms.wide.4 == .zero)
                return withUnsafeBytes(of: uniforms) { Data($0) }
            }
            try #require(bytes[0] == bytes[1], "frame \(frame)")
        }
        #expect(!made[1].canvas.isOn)
        #expect(MemoryLayout<FlockUniforms>.stride <= 4096)  // What `setBytes` takes.
    }

    /// Over 40 s at the owner's shape neither display is nearly empty for more than 3 s, once the
    /// canvas is in.
    @Test(arguments: ["ambient", "hard"], [UInt32(7), 19])
    func bothDisplaysStayLit(_ music: String, seed: UInt32) throws {
        let renderer = try Self.renderer(100_000, wide: 1, seed: seed)
        renderer.drawnSize = (5120, 1498)
        var (dark, longest): (Float, Float) = (0, 0)
        for frame in 0..<2400 {
            try autoreleasepool {
                let time = Double(frame) / 60
                let commands = try #require(renderer.makeCommandBuffer())
                renderer.encodeStep(
                    features: music == "hard"
                        ? DirectorTests.hard(time) : DirectorTests.ambient(time),
                    dt: 1 / 60, on: commands)
                commands.commit()
                if frame % 30 == 0 { commands.waitUntilCompleted() }
            }
            guard frame > 600, let sides = renderer.occupancyCount.sides else { continue }
            dark = min(sides.x, sides.y) < WideCanvas.empty.lowerBound ? dark + 1 / 60 : 0
            longest = max(longest, dark)
        }
        print("wide \(music) seed \(seed): a display dark for \(longest) s at most")
        #expect(longest < 3, "\(longest) s")
    }
}
