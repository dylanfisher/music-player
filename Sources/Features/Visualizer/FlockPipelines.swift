import Foundation
import Log
import Metal

private let logger = moduleLogger()

/// Compiled Metal shader library and pipeline states for `FlockRenderer`, cached per GPU device
/// so tests and repeated window opens do not recompile MSL and rebuild 18 pipeline states on
/// every `FlockRenderer` init. Metal libraries and pipeline states are immutable once created.
final class FlockPipelines: @unchecked Sendable {
    let library: MTLLibrary
    let compiledTiles: Bool
    let tileProblem: String?
    let splatPipeline: MTLRenderPipelineState
    let drawPipeline: MTLRenderPipelineState
    let spritePipeline: MTLRenderPipelineState
    let fadePipeline: MTLRenderPipelineState
    let trailPipeline: MTLRenderPipelineState
    let tonePipeline: MTLRenderPipelineState
    let steerPipeline: MTLComputePipelineState
    let gradientPipeline: MTLComputePipelineState
    let countPipeline: MTLComputePipelineState
    let seedPipeline: MTLComputePipelineState
    let sort: ParticleSort.Pipelines
    let particleTiles: LineTiles.Pipelines?
    let trailTiles: LineTiles.Pipelines?

    /// `lock` guards `byDevice`, the cache's only mutable state.
    private final class Cache: @unchecked Sendable {
        private let lock = NSLock()
        private var byDevice: [UInt64: FlockPipelines] = [:]

        func get(_ device: MTLDevice) throws -> FlockPipelines {
            let key = device.registryID
            lock.lock()
            if let cached = byDevice[key] {
                lock.unlock()
                return cached
            }
            lock.unlock()
            let built = try FlockPipelines(device: device)
            lock.lock()
            defer { lock.unlock() }
            if let existing = byDevice[key] { return existing }
            byDevice[key] = built
            return built
        }
    }

    private static let cache = Cache()

    /// Returns the compiled pipelines for `device`, compiling once per device registry ID.
    static func forDevice(_ device: MTLDevice) throws -> FlockPipelines {
        try cache.get(device)
    }

    /// Logs a line-tile setup failure and returns the fallback status message.
    static func logTileFailure(_ error: Error) -> String {
        logger.error("the line tiles couldn't be made: \(error, privacy: .public)")
        return "line tiles couldn't be made: lines drawn singly"
    }

    private init(device: MTLDevice) throws {
        let options = MTLCompileOptions()
        options.languageVersion = .version2_4
        let library: MTLLibrary
        var compiledTiles = false
        var tileProblem: String?
        do {
            // The tiles' kernels are compiled where they're drawn; if they fail, the rest
            // still draws the lines as lines.
            if device.supportsFamily(.apple1) {
                do {
                    library = try device.makeLibrary(
                        source: FlockShaders.tileSource, options: options)
                    compiledTiles = true
                } catch {
                    logger.error(
                        "the line tiles' shaders didn't compile: \(error, privacy: .public)")
                    tileProblem = "line tiles didn't compile: lines drawn singly"
                    library = try device.makeLibrary(source: FlockShaders.source, options: options)
                }
            } else {
                library = try device.makeLibrary(source: FlockShaders.source, options: options)
            }
        } catch {
            throw VisualizerError(
                description:
                    "The visualizer's shaders didn't compile:\n\(error.localizedDescription)")
        }
        self.library = library
        self.compiledTiles = compiledTiles

        func function(_ name: String) throws -> MTLFunction {
            try FlockRenderer.function(name, in: library)
        }
        /// `blend`: what the destination is multiplied by before the fragment is added; nil
        /// to replace it.
        func pipeline(_ vertex: String, _ fragment: String, blend: MTLBlendFactor?) throws
            -> MTLRenderPipelineState
        {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = try function(vertex)
            descriptor.fragmentFunction = try function(fragment)
            let color = descriptor.colorAttachments[0]!
            color.pixelFormat = FlockRenderer.pixelFormat
            if let blend {
                color.isBlendingEnabled = true
                color.rgbBlendOperation = .add
                color.alphaBlendOperation = .add
                color.sourceRGBBlendFactor = .one
                color.sourceAlphaBlendFactor = .one
                color.destinationRGBBlendFactor = blend
                color.destinationAlphaBlendFactor = blend
            }
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }

        splatPipeline = try pipeline("splatVertex", FlockRenderer.splatFragmentName, blend: .one)
        drawPipeline = try pipeline("drawVertex", "drawFragment", blend: .one)
        spritePipeline = try pipeline("spriteVertex", "spriteFragment", blend: .one)
        fadePipeline = try pipeline("screenVertex", "fadeFragment", blend: .blendColor)
        trailPipeline = try pipeline("trailVertex", "trailFragment", blend: .one)
        tonePipeline = try pipeline("screenVertex", "toneFragment", blend: nil)
        steerPipeline = try device.makeComputePipelineState(
            function: try function("steerParticles"))
        gradientPipeline = try device.makeComputePipelineState(
            function: try function("gradientField"))
        countPipeline = try device.makeComputePipelineState(
            function: try function("countOccupied"))
        seedPipeline = try device.makeComputePipelineState(
            function: try function("seedParticles"))
        sort = try ParticleSort.Pipelines(device: device, library: library)

        var particleTiles: LineTiles.Pipelines?
        var trailTiles: LineTiles.Pipelines?
        if compiledTiles {
            do {
                particleTiles = try LineTiles.Pipelines(
                    device: device, library: library, kind: .particles)
                trailTiles = try LineTiles.Pipelines(
                    device: device, library: library, kind: .trails)
            } catch {
                particleTiles = nil
                trailTiles = nil
                tileProblem = Self.logTileFailure(error)
            }
        }
        self.particleTiles = particleTiles
        self.trailTiles = trailTiles
        self.tileProblem = tileProblem
    }
}
