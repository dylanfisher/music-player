import Choreography
import Foundation
import Metal

/// The color on screen for the room's lights (`ScreenColor`): five times a second the GPU writes the
/// light the last pass draws at `columns` by `rows` points of the frame into `buffer`, and the
/// command buffer's completion handler picks the color, so nothing waits on the GPU. One
/// sample is on the GPU at a time; `lock` guards the rest of its state.
final class ScreenSample: @unchecked Sendable {
    static let columns = 128
    static let rows = 72
    static let between = 0.2
    /// The seconds from a color on screen to the room's lights showing it, by the owner's eye.
    static let lead: Float = 1

    let pipeline: MTLComputePipelineState
    let buffer: MTLBuffer
    private let lock = NSLock()
    private var pending = false
    private weak var carrier: MTLCommandBuffer?
    private var sampledAt = -Double.infinity
    private var screen = ScreenColor()

    init(device: MTLDevice, library: MTLLibrary) throws {
        pipeline = try device.makeComputePipelineState(
            function: FlockRenderer.function("sampleColors", in: library))
        guard
            let buffer = device.makeBuffer(
                length: Self.columns * Self.rows * MemoryLayout<SIMD4<Float>>.stride,
                options: .storageModeShared)
        else { throw VisualizerError(description: "The GPU couldn't hold the color on screen.") }
        self.buffer = buffer
    }

    /// Whether `commands` carries a sample at `now`: not while the last is on the GPU, unless its
    /// command buffer was dropped, nor before its turn.
    func begin(on commands: MTLCommandBuffer, now: Double) -> Bool {
        lock.withLock {
            guard !pending || carrier == nil, now - sampledAt >= Self.between else { return false }
            (pending, carrier, sampledAt) = (true, commands, now)
            return true
        }
    }

    /// Reads the sample the GPU finished; one that `failed` changes nothing. The color is picked
    /// outside the lock, which each frame takes: it is 2 ms of work in a debug build. Nothing
    /// writes `buffer` or `screen` meanwhile, since `pending` is still set.
    func finish(failed: Bool) {
        var next = lock.withLock { screen }
        if !failed {
            let count = Self.columns * Self.rows
            let points = buffer.contents().bindMemory(to: SIMD4<Float>.self, capacity: count)
            next.take(
                UnsafeBufferPointer(start: points, count: count).lazy
                    .map { SIMD3($0.x, $0.y, $0.z) }, columns: Self.columns)
        }
        lock.withLock { (pending, screen) = (false, next) }
    }

    /// The color, nil before the first sample.
    var color: SIMD3<Float>? { lock.withLock { screen.color } }
}

extension FlockRenderer {
    /// Samples the frame `tone` is of, `width` by `height`, into `sample` when its turn has come.
    func encodeSample(
        _ sample: ScreenSample, of tone: Tone, width: Int, height: Int, now: Double,
        on commands: MTLCommandBuffer
    ) {
        guard sample.begin(on: commands, now: now) else { return }
        guard let encoder = commands.makeComputeCommandEncoder() else {
            return sample.finish(failed: true)
        }
        commands.addCompletedHandler { sample.finish(failed: $0.status == .error) }
        var toned = tone.uniforms
        encoder.setComputePipelineState(sample.pipeline)
        encoder.setTexture(tone.scene, index: 0)
        encoder.setTexture(slowTrails ?? tone.scene, index: 1)
        // Unread unless the lines were drawn in tiles.
        encoder.setTexture(tone.tiled ?? tone.scene, index: 2)
        encoder.setTexture(lineTiles?.around ?? tone.scene, index: 3)
        setOrbReaches(encoder.setBytes, &toned, index: 5)
        encoder.setBytes(&toned, length: MemoryLayout<FlockUniforms>.stride, index: 0)
        setOrbs(encoder.setBytes, index: 1)
        encoder.setBuffer(trailRaster ?? positions, offset: 0, index: 3)
        encoder.setBuffer(trailTiles?.bare ?? positions, offset: 0, index: 7)
        encoder.setBuffer(sample.buffer, offset: 0, index: 4)
        var target = SIMD2(UInt32(width), UInt32(height))
        encoder.setBytes(&target, length: MemoryLayout<SIMD2<UInt32>>.size, index: 6)
        encoder.dispatchThreadgroups(
            MTLSize(width: ScreenSample.columns / 8, height: ScreenSample.rows / 8, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
        encoder.endEncoding()
    }
}
