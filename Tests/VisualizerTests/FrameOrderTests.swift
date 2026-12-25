import Metal
import Testing

@testable import Visualizer

/// Frames held off the GPU until the one before is done (ADR 0580).
@Suite struct FrameOrderTests {
    /// A kernel that shares nothing between buffers, so nothing but the order keeps them apart.
    private static func spin(_ device: MTLDevice) throws -> MTLComputePipelineState {
        let library = try device.makeLibrary(
            source: """
                #include <metal_stdlib>
                kernel void spin(device float *out [[buffer(0)]],
                                 uint id [[thread_position_in_grid]]) {
                    float x = float(id);
                    for (int i = 0; i < 2000; i++) x = metal::fract(metal::sin(x) * 43.7 + 0.1);
                    out[id] = x;
                }
                """, options: nil)
        return try device.makeComputePipelineState(
            function: #require(library.makeFunction(name: "spin")))
    }

    @Test func aFrameStartsOnceTheOneBeforeHasEnded() throws {
        let device = try FlockRenderer.systemDevice()
        let queue = try #require(device.makeCommandQueue())
        let pipeline = try Self.spin(device)
        let order = try #require(FrameOrder(device: device))
        let frames = try (0..<6).map { _ in
            let commands = try #require(queue.makeCommandBuffer())
            order.start(commands)
            let encoder = try #require(commands.makeComputeCommandEncoder())
            encoder.setComputePipelineState(pipeline)
            encoder.setBuffer(device.makeBuffer(length: 65536 * 4), offset: 0, index: 0)
            encoder.dispatchThreadgroups(
                MTLSize(width: 256, height: 1, depth: 1),
                threadsPerThreadgroup: MTLSize(width: 256, height: 1, depth: 1))
            encoder.endEncoding()
            order.commit(commands)
            return commands
        }
        frames.last?.waitUntilCompleted()
        for (before, after) in zip(frames, frames.dropFirst()) {
            #expect(before.status == .completed)
            #expect(after.gpuStartTime >= before.gpuEndTime)
        }
    }
}
