import Accelerate
import Analysis
import Metal
import simd

/// Why the flock can't draw: no Metal device, or the shaders didn't compile, with the
/// compiler's text.
struct VisualizerError: Error, CustomStringConvertible {
    var description: String
}

/// The flock on the GPU (ADR 0244): the particles in private buffers, the density and momentum
/// grid as an atlas of slices, the half-float scene, and the passes that step and draw them.
/// It draws one frame into any texture it's given, the view's drawable or a test's offscreen
/// target, and holds nothing of AppKit. After it's made, a frame allocates only when the
/// target's size changes.
final class FlockRenderer {
    /// The grid: 64 cells a side, as 64 slices of 64 by 64 in an 8 by 8 atlas.
    static let gridCells = 64
    static let atlasColumns = 8
    /// The grid spans this far from the center each way; the sphere the flock is pulled back
    /// into sits inside it with room to overshoot.
    static let gridHalfWidth: Float = 1.6
    static let sphereRadius: Float = 1
    static let pixelFormat = MTLPixelFormat.rgba16Float
    /// The particle tiers: Apple silicon draws a million; an Intel Mac's GPU, with its own
    /// memory or sharing the CPU's, until the 2015 MacBook Pro is measured, 150,000.
    static let unifiedMemoryParticles = 1_000_000
    static let otherParticles = 150_000

    // The flock's character; the look is tuned against `--snapshot-of visualizer`.
    static let alignment: Float = 3
    static let densityForce: Float = 3
    /// The density, in particles per cell over the mean of a full sphere, the flock settles
    /// at: above it the crowd pushes out, below it pulls in.
    static let settleDensity: Float = 6
    static let flowPull: Float = 0.6
    static let flowSpeed: Float = 0.35
    static let topSpeed: Float = 0.35
    static let lowestSpeed: Float = 0.05
    static let spherePull: Float = 8
    /// What one particle adds to a pixel at the reference size, for a million on 2560 by
    /// 1440; fewer particles or more pixels make each brighter.
    static let particleBrightness: Float = 0.2
    static let referencePixels: Float = 2560 * 1440
    static let tint = SIMD4<Float>(0.55, 0.75, 1, 1)
    static let cameraDistance: Float = 3.4
    static let orbitRadiansPerSecond: Float = 0.04
    static let fieldOfViewRadians: Float = 0.7
    /// Below the headroom by this share, light passes unchanged, up to SDR white at most.
    static let kneeShare: Float = 0.8

    let device: MTLDevice
    let particleCount: Int
    let positions: MTLBuffer
    let velocities: MTLBuffer
    private let queue: MTLCommandQueue
    private let splatPipeline: MTLRenderPipelineState
    private let steerPipeline: MTLComputePipelineState
    private let drawPipeline: MTLRenderPipelineState
    private let tonePipeline: MTLRenderPipelineState
    private let atlas: MTLTexture
    private var scene: MTLTexture?
    private let atlasPass = MTLRenderPassDescriptor()
    private let scenePass = MTLRenderPassDescriptor()
    private let tonePass = MTLRenderPassDescriptor()
    /// Seconds simulated, which move the flow field and the camera.
    private(set) var seconds: Float = 0

    /// The device to draw with, or why there's none.
    static func systemDevice() throws -> MTLDevice {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw VisualizerError(description: "This Mac has no Metal device.")
        }
        return device
    }

    static func particleCount(for device: MTLDevice) -> Int {
        device.hasUnifiedMemory ? unifiedMemoryParticles : otherParticles
    }

    /// Compiles the shaders and seeds `particleCount` particles, the same ones every time.
    init(device: MTLDevice, particleCount: Int) throws {
        self.device = device
        self.particleCount = particleCount
        let options = MTLCompileOptions()
        options.languageVersion = .version2_4
        let library: MTLLibrary
        do {
            library = try device.makeLibrary(source: FlockShaders.source, options: options)
        } catch {
            throw VisualizerError(
                description:
                    "The visualizer's shaders didn't compile:\n\(error.localizedDescription)")
        }
        func function(_ name: String) throws -> MTLFunction {
            guard let made = library.makeFunction(name: name) else {
                throw VisualizerError(description: "The visualizer's shaders have no \(name).")
            }
            return made
        }
        func pipeline(_ vertex: String, _ fragment: String, additive: Bool) throws
            -> MTLRenderPipelineState
        {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = try function(vertex)
            descriptor.fragmentFunction = try function(fragment)
            let color = descriptor.colorAttachments[0]!
            color.pixelFormat = Self.pixelFormat
            if additive {
                color.isBlendingEnabled = true
                color.rgbBlendOperation = .add
                color.alphaBlendOperation = .add
                color.sourceRGBBlendFactor = .one
                color.sourceAlphaBlendFactor = .one
                color.destinationRGBBlendFactor = .one
                color.destinationAlphaBlendFactor = .one
            }
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }
        guard let queue = device.makeCommandQueue(),
            let positions = device.makeBuffer(
                length: particleCount * MemoryLayout<SIMD4<Float>>.stride,
                options: .storageModePrivate),
            let velocities = device.makeBuffer(
                length: particleCount * MemoryLayout<SIMD4<Float>>.stride,
                options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the particles.") }
        self.queue = queue
        self.positions = positions
        self.velocities = velocities
        splatPipeline = try pipeline("splatVertex", "splatFragment", additive: true)
        drawPipeline = try pipeline("drawVertex", "drawFragment", additive: true)
        tonePipeline = try pipeline("screenVertex", "toneFragment", additive: false)
        steerPipeline = try device.makeComputePipelineState(
            function: try function("steerParticles"))
        let side = Self.gridCells * Self.atlasColumns
        let atlasDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.pixelFormat, width: side, height: side, mipmapped: false)
        atlasDescriptor.storageMode = .private
        atlasDescriptor.usage = [.renderTarget, .shaderRead]
        guard let atlas = device.makeTexture(descriptor: atlasDescriptor) else {
            throw VisualizerError(description: "The GPU couldn't hold the flock's grid.")
        }
        self.atlas = atlas
        for pass in [atlasPass, scenePass] {
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            pass.colorAttachments[0].storeAction = .store
        }
        atlasPass.colorAttachments[0].texture = atlas
        tonePass.colorAttachments[0].loadAction = .dontCare
        tonePass.colorAttachments[0].storeAction = .store
        try seed(try device.makeComputePipelineState(function: try function("seedParticles")))
    }

    private func seed(_ pipeline: MTLComputePipelineState) throws {
        guard let commands = queue.makeCommandBuffer(),
            let encoder = commands.makeComputeCommandEncoder()
        else { throw VisualizerError(description: "The GPU couldn't seed the particles.") }
        var count = UInt32(particleCount)
        encoder.setComputePipelineState(pipeline)
        encoder.setBuffer(positions, offset: 0, index: 0)
        encoder.setBuffer(velocities, offset: 0, index: 1)
        encoder.setBytes(&count, length: MemoryLayout<UInt32>.size, index: 2)
        dispatch(encoder, pipeline)
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
    }

    func makeCommandBuffer() -> MTLCommandBuffer? { queue.makeCommandBuffer() }

    /// Steps the flock by `dt` seconds, already clamped by the caller, and draws it into
    /// `target`, an `rgba16Float` texture, mapped to `headroom`, the brightest value the
    /// screen shows now (1 on an SDR screen).
    func encodeFrame(
        into target: MTLTexture, features: LiveFeatures, dt: Float, headroom: Float,
        on commands: MTLCommandBuffer
    ) {
        var uniforms = makeUniforms(
            AudioDrive(features), dt: dt, headroom: headroom, width: target.width,
            height: target.height)
        encodeStep(&uniforms, on: commands)
        guard let scene = sceneTexture(width: target.width, height: target.height) else { return }
        scenePass.colorAttachments[0].texture = scene
        if let encoder = commands.makeRenderCommandEncoder(descriptor: scenePass) {
            encoder.setRenderPipelineState(drawPipeline)
            encoder.setVertexBuffer(positions, offset: 0, index: 0)
            encoder.setVertexBuffer(velocities, offset: 0, index: 1)
            encoder.setVertexBytes(
                &uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: particleCount)
            encoder.endEncoding()
        }
        tonePass.colorAttachments[0].texture = target
        if let encoder = commands.makeRenderCommandEncoder(descriptor: tonePass) {
            encoder.setRenderPipelineState(tonePipeline)
            encoder.setFragmentTexture(scene, index: 0)
            encoder.setFragmentBytes(
                &uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
        tonePass.colorAttachments[0].texture = nil
    }

    /// Steps the flock without drawing it.
    func encodeStep(features: LiveFeatures, dt: Float, on commands: MTLCommandBuffer) {
        var uniforms = makeUniforms(AudioDrive(features), dt: dt, headroom: 1, width: 1, height: 1)
        encodeStep(&uniforms, on: commands)
    }

    /// Splats the particles into the grid, then steers each by it.
    private func encodeStep(_ uniforms: inout FlockUniforms, on commands: MTLCommandBuffer) {
        if let encoder = commands.makeRenderCommandEncoder(descriptor: atlasPass) {
            encoder.setRenderPipelineState(splatPipeline)
            encoder.setVertexBuffer(positions, offset: 0, index: 0)
            encoder.setVertexBuffer(velocities, offset: 0, index: 1)
            encoder.setVertexBytes(
                &uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: particleCount)
            encoder.endEncoding()
        }
        if let encoder = commands.makeComputeCommandEncoder() {
            encoder.setComputePipelineState(steerPipeline)
            encoder.setBuffer(positions, offset: 0, index: 0)
            encoder.setBuffer(velocities, offset: 0, index: 1)
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            encoder.setTexture(atlas, index: 0)
            dispatch(encoder, steerPipeline)
            encoder.endEncoding()
        }
        seconds += uniforms.motion.x
    }

    /// One thread a particle, in whole threadgroups: the Mac1 family has no uneven ones.
    private func dispatch(_ encoder: MTLComputeCommandEncoder, _ pipeline: MTLComputePipelineState)
    {
        let width = min(256, pipeline.maxTotalThreadsPerThreadgroup)
        encoder.dispatchThreadgroups(
            MTLSize(width: (particleCount + width - 1) / width, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1))
    }

    /// The scene target, made again only when the size changes.
    private func sceneTexture(width: Int, height: Int) -> MTLTexture? {
        if let scene, scene.width == width, scene.height == height { return scene }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.pixelFormat, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget, .shaderRead]
        scene = device.makeTexture(descriptor: descriptor)
        return scene
    }

    /// The light below which the last pass changes nothing: most of the headroom, and never
    /// past SDR white, so everything up to white looks as it would without EDR.
    static func knee(headroom: Float) -> Float {
        min(kneeShare * headroom, 1)
    }

    private func makeUniforms(
        _ drive: AudioDrive, dt: Float, headroom: Float, width: Int, height: Int
    ) -> FlockUniforms {
        let cells = Float(Self.gridCells)
        let cellWidth = 2 * Self.gridHalfWidth / cells
        let sphereCells =
            4 / 3 * Float.pi * Self.sphereRadius * Self.sphereRadius * Self.sphereRadius
            / (cellWidth * cellWidth * cellWidth)
        let count = Float(particleCount)
        let pixels = Float(width * height)
        let room = max(headroom, 1)
        return FlockUniforms(
            grid: SIMD4(cells, Float(Self.atlasColumns), Self.gridHalfWidth, count),
            steer: SIMD4(Self.alignment, Self.densityForce, Self.settleDensity, Self.flowPull),
            motion: SIMD4(dt, Self.topSpeed * drive.speed, Self.lowestSpeed, seconds + dt),
            bounds: SIMD4(Self.sphereRadius, Self.spherePull, sphereCells / count, Self.flowSpeed),
            viewProjection: viewProjection(aspect: Float(width) / Float(max(height, 1))),
            look: SIMD4(
                Self.particleBrightness * drive.brightness * pixels / Self.referencePixels
                    * Float(Self.unifiedMemoryParticles) / count,
                1, Self.cameraDistance - Self.sphereRadius,
                Self.cameraDistance + 1.2 * Self.sphereRadius),
            tint: Self.tint,
            tone: SIMD4(room, Self.knee(headroom: room), 0, 0))
    }

    /// A camera that circles the flock slowly, rising and falling a little.
    private func viewProjection(aspect: Float) -> simd_float4x4 {
        let angle = seconds * Self.orbitRadiansPerSecond
        let eye =
            SIMD3<Float>(
                sin(angle), 0.3 * sin(angle * 0.7), cos(angle)) * Self.cameraDistance
        return Self.perspective(fovY: Self.fieldOfViewRadians, aspect: aspect, near: 0.1, far: 20)
            * Self.lookAt(eye: eye, up: SIMD3(0, 1, 0))
    }

    /// Metal's clip space: depth from 0 at `near` to 1 at `far`.
    private static func perspective(fovY: Float, aspect: Float, near: Float, far: Float)
        -> simd_float4x4
    {
        let y = 1 / tan(fovY / 2)
        let x = y / aspect
        let z = far / (near - far)
        return simd_float4x4(
            SIMD4(x, 0, 0, 0), SIMD4(0, y, 0, 0), SIMD4(0, 0, z, -1),
            SIMD4(0, 0, z * near, 0))
    }

    /// Looking from `eye` at the center.
    private static func lookAt(eye: SIMD3<Float>, up: SIMD3<Float>) -> simd_float4x4 {
        let back = simd_normalize(eye)
        let right = simd_normalize(simd_cross(up, back))
        let top = simd_cross(back, right)
        return simd_float4x4(
            SIMD4(right.x, top.x, back.x, 0), SIMD4(right.y, top.y, back.y, 0),
            SIMD4(right.z, top.z, back.z, 0),
            SIMD4(-simd_dot(right, eye), -simd_dot(top, eye), -simd_dot(back, eye), 1))
    }

    /// The particles' positions, read back; for the tests.
    func readPositions() throws -> [SIMD4<Float>] {
        let length = particleCount * MemoryLayout<SIMD4<Float>>.stride
        guard let shared = device.makeBuffer(length: length, options: .storageModeShared),
            let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder()
        else { throw VisualizerError(description: "The GPU couldn't read the particles back.") }
        blit.copy(from: positions, sourceOffset: 0, to: shared, destinationOffset: 0, size: length)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let values = shared.contents().bindMemory(to: SIMD4<Float>.self, capacity: particleCount)
        return Array(UnsafeBufferPointer(start: values, count: particleCount))
    }

    /// An `rgba16Float` texture of this size to draw into offscreen.
    func makeTarget(width: Int, height: Int) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.pixelFormat, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = [.renderTarget, .shaderRead]
        guard let target = device.makeTexture(descriptor: descriptor) else {
            throw VisualizerError(
                description: "The GPU couldn't make a \(width) by \(height) target.")
        }
        return target
    }

    /// `target`'s pixels as RGBA floats, rows from the top. Swift has no `Float16` on Intel,
    /// so the halves are widened with vImage.
    func pixels(of target: MTLTexture) throws -> [Float] {
        let values = target.width * target.height * 4
        let rowBytes = target.width * 4 * MemoryLayout<UInt16>.size
        guard let shared = device.makeBuffer(length: values * 2, options: .storageModeShared),
            let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder()
        else { throw VisualizerError(description: "The GPU couldn't read the frame back.") }
        blit.copy(
            from: target, sourceSlice: 0, sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: target.width, height: target.height, depth: 1),
            to: shared, destinationOffset: 0, destinationBytesPerRow: rowBytes,
            destinationBytesPerImage: rowBytes * target.height)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        var floats = [Float](repeating: 0, count: values)
        let status = floats.withUnsafeMutableBytes { output in
            var source = vImage_Buffer(
                data: shared.contents(), height: 1, width: vImagePixelCount(values),
                rowBytes: values * 2)
            var destination = vImage_Buffer(
                data: output.baseAddress, height: 1, width: vImagePixelCount(values),
                rowBytes: values * 4)
            return vImageConvert_Planar16FtoPlanarF(&source, &destination, 0)
        }
        guard status == kvImageNoError else {
            throw VisualizerError(
                description: "Couldn't widen the frame's pixels: vImage \(status).")
        }
        return floats
    }
}
