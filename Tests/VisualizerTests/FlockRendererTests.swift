import Metal
import Testing
import simd

@testable import Analysis
@testable import Visualizer

/// Frames rendered offscreen on this Mac's GPU, with few particles so each test takes about a
/// second.
@Suite struct FlockRendererTests {
    static let particles = 4096
    static let quiet = LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: false)
    static let loud = LiveFeatures(
        bands: SIMD16(repeating: 0.9), level: 0.9, onsets: .zero, isTapped: true)

    private func renderer() throws -> FlockRenderer {
        try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: Self.particles)
    }

    /// Steps `steps` frames at 60 a second, then draws one into a `width` by `height` target.
    private func frame(
        _ renderer: FlockRenderer, steps: Int, features: LiveFeatures, headroom: Float,
        width: Int = 96, height: Int = 64
    ) throws -> [Float] {
        let target = try renderer.makeTarget(width: width, height: height)
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<steps { renderer.encodeStep(features: features, dt: 1.0 / 60, on: commands) }
        renderer.encodeFrame(
            into: target, features: features, dt: 1.0 / 60, headroom: headroom, on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil, "\(String(describing: commands.error))")
        return try renderer.pixels(of: target)
    }

    @Test func aFrameIsFiniteAndNotBlack() throws {
        let pixels = try frame(renderer(), steps: 0, features: Self.quiet, headroom: 1)
        #expect(pixels.allSatisfy { $0.isFinite })
        let lit = stride(from: 0, to: pixels.count, by: 4).filter { pixels[$0 + 2] > 0.01 }.count
        #expect(lit > pixels.count / 4 / 50, "only \(lit) pixels lit")
    }

    @Test func theFlockStaysInItsBoundsFor600Steps() throws {
        let renderer = try renderer()
        let commands = try #require(renderer.makeCommandBuffer())
        for index in 0..<600 {
            renderer.encodeStep(
                features: index < 300 ? Self.quiet : Self.loud, dt: 1.0 / 30, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        let positions = try renderer.readPositions()
        #expect(positions.count == Self.particles)
        let farthest = positions.map { simd_length(SIMD3($0.x, $0.y, $0.z)) }.max() ?? .nan
        #expect(farthest.isFinite)
        // Inside the grid, where the flock can still steer them.
        #expect(farthest < FlockRenderer.gridHalfWidth, "one is \(farthest) out")
        // The flock still moves and hasn't collapsed to a point.
        let spread =
            positions.map { simd_length(SIMD3($0.x, $0.y, $0.z)) }.reduce(0, +)
            / Float(positions.count)
        #expect(spread > 0.1)
    }

    @Test func headroomOneWritesNothingAboveOneAndFourDoes() throws {
        let sdr = try frame(renderer(), steps: 120, features: Self.loud, headroom: 1)
        let edr = try frame(renderer(), steps: 120, features: Self.loud, headroom: 4)
        let sdrPeak = sdr.max() ?? .nan
        let edrPeak = edr.max() ?? .nan
        #expect(sdrPeak <= 1)
        #expect(sdrPeak > 0.5)
        #expect(edrPeak > 1)
        #expect(edrPeak <= 4)
    }

    @Test func aRunRepeats() throws {
        let first = try frame(renderer(), steps: 30, features: Self.quiet, headroom: 1)
        let second = try frame(renderer(), steps: 30, features: Self.quiet, headroom: 1)
        #expect(first == second)
    }

    @Test func theKneeLeavesSDRWhiteAlone() {
        #expect(FlockRenderer.knee(headroom: 1) == FlockRenderer.kneeShare)
        #expect(FlockRenderer.knee(headroom: 4) == 1)
    }

    @Test func theTiersFollowTheMemory() throws {
        let device = try FlockRenderer.systemDevice()
        let count = FlockRenderer.particleCount(for: device)
        #expect(
            count
                == (device.hasUnifiedMemory
                    ? FlockRenderer.unifiedMemoryParticles : FlockRenderer.otherParticles))
    }

    @Test func theUniformsHaveNoPadding() {
        #expect(MemoryLayout<FlockUniforms>.size == 7 * 16 + 64)
        #expect(MemoryLayout<FlockUniforms>.stride == MemoryLayout<FlockUniforms>.size)
    }
}
