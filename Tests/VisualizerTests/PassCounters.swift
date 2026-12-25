import Metal

@testable import Visualizer

/// The GPU time of each of a frame's passes on the frame's own command buffer (ADR 0251), from
/// a counter sample buffer that takes the GPU's timestamp where each encoder starts and ends.
/// It hands the renderer a command buffer that stands for the real one and makes each encoder
/// with its samples, and a compute encoder that ends and starts again where a pass changes its
/// kernel, everything bound as it was, so each kernel is a pass. The app's code has no part in
/// it, so a frame without it costs what it did.
final class PassCounters {
    /// One pass of a frame: its name and when it ran, in seconds on the GPU's clock.
    struct Pass {
        var name: String
        var start: Double
        var end: Double
        /// The part of it after every pass before had ended: passes may overlap, and these add
        /// up to the time the GPU had any of them.
        var own: Double
    }

    /// Far more encoders than a frame has, two samples each.
    private static let mostPasses = 256

    private let device: MTLDevice
    private let samples: MTLCounterSampleBuffer
    private let names: [ObjectIdentifier: String]
    private let calibration: (cpu: MTLTimestamp, gpu: MTLTimestamp)
    fileprivate var passes: [String] = []

    /// Nil on a GPU that can't sample where an encoder starts and ends, as some Intel graphics
    /// can't.
    init?(device: MTLDevice, pipelines: FlockPipelines) throws {
        guard device.supportsCounterSampling(.atStageBoundary),
            let set = device.counterSets?.first(where: {
                $0.name == MTLCommonCounterSet.timestamp.rawValue
            })
        else { return nil }
        self.device = device
        let descriptor = MTLCounterSampleBufferDescriptor()
        descriptor.counterSet = set
        descriptor.storageMode = .shared
        descriptor.sampleCount = Self.mostPasses * 2
        samples = try device.makeCounterSampleBuffer(descriptor: descriptor)
        var names: [ObjectIdentifier: String] = [:]
        Self.name(pipelines, "", &names, depth: 0)
        for kernel in FlockOptionalKernel.allCases {
            if let made = pipelines.optional[kernel] {
                names[ObjectIdentifier(made)] = kernel.rawValue
            }
        }
        self.names = names
        calibration = device.sampleTimestamps()
    }

    /// Names every pipeline in `value` by the path of the fields that hold it.
    private static func name(
        _ value: Any, _ path: String, _ names: inout [ObjectIdentifier: String], depth: Int
    ) {
        if let pipeline = value as? any MTLComputePipelineState {
            names[ObjectIdentifier(pipeline)] = path
            return
        }
        guard depth < 8, !(value is NSObject) else { return }
        for child in Mirror(reflecting: value).children {
            var step = child.label ?? ""
            // The steer's kernels are one pass by its many names, and what isn't found is a
            // lean one of them.
            if ["steers", "leanSteers", "steerPipeline"].contains(step) { continue }
            if step.hasSuffix("Pipeline") { step.removeLast("Pipeline".count) }
            // The accents' tiles are the particles', and a tile's kernels go by the names the
            // lane's table has for them.
            step =
                [
                    "particleTiles": "particles", "tiles": "particles", "trailTiles": "slow trails",
                    "line": "bin", "carried": "bin", "timed": "bin", "packedLines": "raster",
                    "accents": "", "built": "", "some": "",
                    "state": "", ".0": "",
                ][step] ?? step
            name(
                child.value, [path, step].filter { !$0.isEmpty }.joined(separator: " "),
                &names, depth: depth + 1)
        }
    }

    fileprivate func name(of pipeline: any MTLComputePipelineState) -> String {
        names[ObjectIdentifier(pipeline)] ?? pipeline.label ?? "steer"
    }

    /// A command buffer for one frame, which stands for `real`: the frame before is over and
    /// read.
    func counting(_ real: MTLCommandBuffer) -> MTLCommandBuffer {
        passes = []
        return unsafeBitCast(CountedCommands(real, self), to: (any MTLCommandBuffer).self)
    }

    /// The samples of a new pass `name`, or nil with no room left.
    fileprivate func next(_ name: String) -> (buffer: MTLCounterSampleBuffer, index: Int)? {
        guard passes.count < Self.mostPasses else { return nil }
        passes.append(name)
        return (samples, passes.count * 2 - 2)
    }

    /// The passes of the frame that finished, in the order they started. One that ran nothing,
    /// whose times mean nothing, is left out.
    func read() throws -> [Pass] {
        guard !passes.isEmpty, let data = try samples.resolveCounterRange(0..<passes.count * 2)
        else { return [] }
        let times = data.withUnsafeBytes {
            Array($0.bindMemory(to: MTLCounterResultTimestamp.self)).map(\.timestamp)
        }
        let now = device.sampleTimestamps()
        // The GPU's ticks run at a rate of their own, found from two readings of both clocks.
        let ticks = Double(now.gpu - calibration.gpu)
        let seconds = ticks > 0 ? Double(now.cpu - calibration.cpu) / ticks / 1e9 : 0
        var read: [Pass] = []
        for (index, name) in passes.enumerated() where !name.isEmpty {
            let (start, end) = (times[index * 2], times[index * 2 + 1])
            guard start != MTLCounterErrorValue, end != MTLCounterErrorValue, end >= start else {
                continue
            }
            read.append(
                Pass(
                    name: name, start: Double(start) * seconds, end: Double(end) * seconds, own: 0))
        }
        read.sort { $0.start < $1.start }
        var over = 0.0
        for index in read.indices {
            read[index].own = max(read[index].end - max(read[index].start, over), 0)
            over = max(over, read[index].end)
        }
        return read
    }
}

/// Stands for a command buffer: everything but making an encoder goes to `real`.
private final class CountedCommands: NSObject {
    private let real: any MTLCommandBuffer
    private let counters: PassCounters

    init(_ real: any MTLCommandBuffer, _ counters: PassCounters) {
        (self.real, self.counters) = (real, counters)
    }

    override func forwardingTarget(for selector: Selector!) -> Any? { real }

    @objc func computeCommandEncoder() -> AnyObject? {
        CountedEncoder(real, counters)
    }

    /// Its kernels run one after another here, so that each has a time of its own.
    @objc(computeCommandEncoderWithDispatchType:)
    func computeCommandEncoder(_ type: MTLDispatchType) -> AnyObject? {
        CountedEncoder(real, counters)
    }

    @objc func blitCommandEncoder() -> AnyObject? {
        let descriptor = MTLBlitPassDescriptor()
        if let (buffer, index) = counters.next("blits"),
            let sampled = descriptor.sampleBufferAttachments[0]
        {
            sampled.sampleBuffer = buffer
            sampled.startOfEncoderSampleIndex = index
            sampled.endOfEncoderSampleIndex = index + 1
        }
        return real.makeBlitCommandEncoder(descriptor: descriptor)
    }

    /// Timed over its fragments alone: its vertices may run beside the pass before.
    @objc(renderCommandEncoderWithDescriptor:)
    func renderCommandEncoder(_ made: MTLRenderPassDescriptor) -> AnyObject? {
        guard let descriptor = made.copy() as? MTLRenderPassDescriptor else { return nil }
        if let (buffer, index) = counters.next("render"),
            let sampled = descriptor.sampleBufferAttachments[0]
        {
            sampled.sampleBuffer = buffer
            sampled.startOfVertexSampleIndex = MTLCounterDontSample
            sampled.endOfVertexSampleIndex = MTLCounterDontSample
            sampled.startOfFragmentSampleIndex = index
            sampled.endOfFragmentSampleIndex = index + 1
        }
        return real.makeRenderCommandEncoder(descriptor: descriptor)
    }
}

/// Stands for a compute encoder: one real encoder a kernel, each with what the ones before had
/// bound. It handles the calls the flock's passes make; another goes to the real encoder, and
/// if it binds something, it holds only until the next kernel.
private final class CountedEncoder: NSObject {
    private let commands: any MTLCommandBuffer
    private let counters: PassCounters
    private var real: any MTLComputeCommandEncoder
    /// Where the pass is in the counters' list, nil with no room.
    private var pass: Int?
    private var pipeline: (any MTLComputePipelineState)?
    private var ran = false
    private var buffers: [Int: (any MTLBuffer, Int)] = [:]
    private var bytes: [Int: [UInt8]] = [:]
    private var textures: [Int: any MTLTexture] = [:]

    init?(_ commands: any MTLCommandBuffer, _ counters: PassCounters) {
        guard let (real, pass) = Self.make(commands, counters) else { return nil }
        (self.commands, self.counters, self.real, self.pass) = (commands, counters, real, pass)
    }

    private static func make(
        _ commands: any MTLCommandBuffer, _ counters: PassCounters
    ) -> (any MTLComputeCommandEncoder, Int?)? {
        let descriptor = MTLComputePassDescriptor()
        var pass: Int?
        // Named once it runs something.
        if let (buffer, index) = counters.next(""),
            let sampled = descriptor.sampleBufferAttachments[0]
        {
            sampled.sampleBuffer = buffer
            sampled.startOfEncoderSampleIndex = index
            sampled.endOfEncoderSampleIndex = index + 1
            pass = index / 2
        }
        return commands.makeComputeCommandEncoder(descriptor: descriptor).map { ($0, pass) }
    }

    override func forwardingTarget(for selector: Selector!) -> Any? { real }

    @objc func setComputePipelineState(_ state: any MTLComputePipelineState) {
        if ran, state !== pipeline {
            // Metal takes one encoder at a time.
            real.endEncoding()
            guard let (next, pass) = Self.make(commands, counters) else {
                preconditionFailure("the GPU gave no encoder for the next kernel")
            }
            (real, self.pass, ran) = (next, pass, false)
            for (index, bound) in buffers { real.setBuffer(bound.0, offset: bound.1, index: index) }
            for (index, bound) in bytes { real.setBytes(bound, length: bound.count, index: index) }
            for (index, bound) in textures { real.setTexture(bound, index: index) }
        }
        pipeline = state
        real.setComputePipelineState(state)
    }

    @objc(setBuffer:offset:atIndex:)
    func setBuffer(_ buffer: (any MTLBuffer)?, offset: Int, index: Int) {
        buffers[index] = buffer.map { ($0, offset) }
        bytes[index] = nil
        real.setBuffer(buffer, offset: offset, index: index)
    }

    @objc(setBytes:length:atIndex:)
    func setBytes(_ from: UnsafeRawPointer, length: Int, index: Int) {
        bytes[index] = Array(UnsafeRawBufferPointer(start: from, count: length))
        buffers[index] = nil
        real.setBytes(from, length: length, index: index)
    }

    @objc(setTexture:atIndex:)
    func setTexture(_ texture: (any MTLTexture)?, index: Int) {
        textures[index] = texture
        real.setTexture(texture, index: index)
    }

    @objc(dispatchThreadgroups:threadsPerThreadgroup:)
    func dispatch(_ groups: MTLSize, _ threads: MTLSize) {
        run()
        real.dispatchThreadgroups(groups, threadsPerThreadgroup: threads)
    }

    @objc(dispatchThreadgroupsWithIndirectBuffer:indirectBufferOffset:threadsPerThreadgroup:)
    func dispatch(_ buffer: any MTLBuffer, _ offset: Int, _ threads: MTLSize) {
        run()
        real.dispatchThreadgroups(
            indirectBuffer: buffer, indirectBufferOffset: offset, threadsPerThreadgroup: threads)
    }

    private func run() {
        ran = true
        if let pass, let pipeline { counters.passes[pass] = counters.name(of: pipeline) }
    }

    @objc func endEncoding() { real.endEncoding() }
}
