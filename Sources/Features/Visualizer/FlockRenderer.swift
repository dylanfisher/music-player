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
/// grid as an atlas of slices, the orbs, the half-float scene with its trails, and the passes
/// that step and draw them.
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
    /// The particle tiers: an Apple silicon GPU draws a million; an Intel Mac's GPU, with its
    /// own memory or sharing the CPU's, until the 2015 MacBook Pro is measured, 150,000.
    static let appleSiliconParticles = 1_000_000
    static let otherParticles = 150_000

    // The flock's character; the look is tuned against `--snapshot-of visualizer`.
    static let alignment: Float = 10
    static let densityForce: Float = 0.6
    /// The density, in particles per cell over the mean of a full sphere, the flock settles
    /// at: above it the crowd pushes out, below it pulls in.
    static let settleDensity: Float = 6
    static let flowPull: Float = 0.6
    static let flowSpeed: Float = 0.35
    static let topSpeed: Float = 0.45
    static let lowestSpeed: Float = 0.15
    static let spherePull: Float = 8
    /// The spring toward the center, weak, so the flock stays centered without being pulled
    /// into a ball.
    static let centerPull: Float = 0.4
    /// How much the level raises the top speed, at full scale.
    static let levelPace: Float = 0.8
    /// The light one particle adds in a frame at the reference size, for a million on 2560 by
    /// 1440; fewer particles or more pixels make each brighter, so the light stays the same at
    /// any count.
    static let particleBrightness: Float = 0.2
    static let referencePixels: Float = 2560 * 1440
    /// The most pixels the particles are drawn into: a bigger target gets a smaller scene
    /// that the last pass scales up, since drawing the particles costs more with the pixels
    /// and a screen that big is seen from far enough not to tell.
    static let largestScenePixels: Float = 1920 * 1200
    /// The frames of motion a particle's line spans, more where there are fewer particles to
    /// fill the picture, up to `longestLine`.
    static let lineFrames: Float = 1
    static let longestLine: Float = 3
    /// How far toward white a fast particle in a crowd goes.
    static let heat: Float = 0.45
    /// How long a particle's trail takes to fade to 1/e: the scene keeps a running average of
    /// the frames, weighted this way.
    static let trailSeconds: Float = 0.08
    /// The orbs' light: a core's peak at strength 1, well past SDR white so it uses the
    /// headroom; its size in orb radii, smaller than the shell the particles gather in; how
    /// white it is; its halo's light and reach in orb radii.
    static let coreLight: Float = 7
    static let coreSize: Float = 0.3
    static let coreWhite: Float = 0.5
    static let haloLight: Float = 0.15
    static let haloReach: Float = 1.2
    /// An onset's burst: its peak light, how far it travels and how wide it is in orb radii,
    /// its rays.
    static let burstLight: Float = 4
    static let burstTravel: Float = 4
    static let burstWidth: Float = 0.08
    static let burstRays: Float = 7
    /// The lens: how far out it samples, as a share of the distance; its reach in orb radii;
    /// how far it turns the sample around the orb.
    static let lensPull: Float = 0.35
    static let lensReach: Float = 4
    static let lensTwist: Float = 0.25
    /// How far, in orb radii, the last pass draws an orb, its lens and its burst: past it all
    /// of them are below a hundredth of the dimmest light a particle adds.
    static let orbDrawnRadii: Float = 16
    static let cameraDistance: Float = 2.9
    static let orbitRadiansPerSecond: Float = 0.04
    static let fieldOfViewRadians: Float = 0.7
    /// Below the headroom by this share, light passes unchanged, up to SDR white at most.
    static let kneeShare: Float = 0.8

    let device: MTLDevice
    /// The particles the buffers hold, and the first `particleCount` of them that are drawn.
    let capacity: Int
    private(set) var particleCount: Int
    let positions: MTLBuffer
    let velocities: MTLBuffer
    private let queue: MTLCommandQueue
    private let splatPipeline: MTLRenderPipelineState
    private let gradientPipeline: MTLComputePipelineState
    private let steerPipeline: MTLComputePipelineState
    private let drawPipeline: MTLRenderPipelineState
    private let fadePipeline: MTLRenderPipelineState
    private let tonePipeline: MTLRenderPipelineState
    private let atlas: MTLTexture
    /// The density gradient at each cell, laid out like `atlas`.
    private let field: MTLTexture
    private var scene: MTLTexture?
    private let atlasPass = MTLRenderPassDescriptor()
    private let scenePass = MTLRenderPassDescriptor()
    private let tonePass = MTLRenderPassDescriptor()
    private(set) var orbs = Orbs()
    /// The weight of the frames the scene's running average holds; 0 for a scene with none.
    private var trailWeight: Float = 0
    /// Seconds simulated, which move the flow field, the orbs and the camera.
    private(set) var seconds: Float = 0

    /// The device to draw with, or why there's none.
    static func systemDevice() throws -> MTLDevice {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw VisualizerError(description: "This Mac has no Metal device.")
        }
        return device
    }

    /// Intel integrated GPUs report unified memory too, so the tier keys on the Apple GPU
    /// families, which only Apple silicon supports on a Mac.
    static func particleCount(for device: MTLDevice) -> Int {
        particleCount(isAppleGPU: device.supportsFamily(.apple1))
    }

    static func particleCount(isAppleGPU: Bool) -> Int {
        isAppleGPU ? appleSiliconParticles : otherParticles
    }

    /// The orbs' force constants the steps use; a test changes one to see its effect alone.
    var forces = Orbs.forces

    /// Compiles the shaders and seeds `particleCount` particles, the same ones every time.
    init(device: MTLDevice, particleCount: Int) throws {
        self.device = device
        capacity = particleCount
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
        /// `blend`: what the destination is multiplied by before the fragment is added; nil
        /// to replace it.
        func pipeline(_ vertex: String, _ fragment: String, blend: MTLBlendFactor?) throws
            -> MTLRenderPipelineState
        {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = try function(vertex)
            descriptor.fragmentFunction = try function(fragment)
            let color = descriptor.colorAttachments[0]!
            color.pixelFormat = Self.pixelFormat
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
        splatPipeline = try pipeline("splatVertex", "splatFragment", blend: .one)
        drawPipeline = try pipeline("drawVertex", "drawFragment", blend: .one)
        fadePipeline = try pipeline("screenVertex", "fadeFragment", blend: .blendColor)
        tonePipeline = try pipeline("screenVertex", "toneFragment", blend: nil)
        steerPipeline = try device.makeComputePipelineState(
            function: try function("steerParticles"))
        gradientPipeline = try device.makeComputePipelineState(
            function: try function("gradientField"))
        let side = Self.gridCells * Self.atlasColumns
        let atlasDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.pixelFormat, width: side, height: side, mipmapped: false)
        atlasDescriptor.storageMode = .private
        atlasDescriptor.usage = [.renderTarget, .shaderRead]
        guard let atlas = device.makeTexture(descriptor: atlasDescriptor) else {
            throw VisualizerError(description: "The GPU couldn't hold the flock's grid.")
        }
        atlasDescriptor.usage = [.shaderWrite, .shaderRead]
        guard let field = device.makeTexture(descriptor: atlasDescriptor) else {
            throw VisualizerError(description: "The GPU couldn't hold the flock's grid.")
        }
        self.atlas = atlas
        self.field = field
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
        var count = UInt32(capacity)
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

    /// Draws only the first `count` particles from now on, at most `capacity`; the rest stay
    /// where they are.
    func reduce(to count: Int) {
        precondition(count > 0 && count <= capacity, "\(count) particles of \(capacity)")
        particleCount = count
    }

    /// Steps the flock by `dt` seconds, already clamped by the caller, and draws it into
    /// `target`, an `rgba16Float` texture, mapped to `headroom`, the brightest value the
    /// screen shows now (1 on an SDR screen).
    func encodeFrame(
        into target: MTLTexture, features: LiveFeatures, dt: Float, headroom: Float,
        on commands: MTLCommandBuffer
    ) {
        var uniforms = makeUniforms(
            features, dt: dt, headroom: headroom, width: target.width, height: target.height)
        encodeStep(&uniforms, on: commands)
        let scale = Self.sceneScale(width: target.width, height: target.height)
        guard
            let scene = sceneTexture(
                width: max(Int((Float(target.width) * scale).rounded()), 1),
                height: max(Int((Float(target.height) * scale).rounded()), 1))
        else { return }
        // The scene is a running average of the frames, so a particle leaves a trail that
        // fades over `trailSeconds`: what it holds is scaled down and the new frame added at
        // the weight that keeps the average's light the same, all of it for the first frame.
        let keep = exp(-dt / Self.trailSeconds)
        let held = trailWeight * keep
        trailWeight = held + 1
        uniforms.look.x /= trailWeight
        scenePass.colorAttachments[0].texture = scene
        scenePass.colorAttachments[0].loadAction = held > 0 ? .load : .clear
        if let encoder = commands.makeRenderCommandEncoder(descriptor: scenePass) {
            if held > 0 {
                let fade = held / trailWeight
                encoder.setRenderPipelineState(fadePipeline)
                encoder.setBlendColor(red: fade, green: fade, blue: fade, alpha: fade)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            }
            encoder.setRenderPipelineState(drawPipeline)
            encoder.setVertexBuffer(positions, offset: 0, index: 0)
            encoder.setVertexBuffer(velocities, offset: 0, index: 1)
            encoder.setVertexBytes(
                &uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            setOrbs(encoder.setVertexBytes, index: 3)
            encoder.drawPrimitives(type: .line, vertexStart: 0, vertexCount: 2 * particleCount)
            encoder.endEncoding()
        }
        tonePass.colorAttachments[0].texture = target
        if let encoder = commands.makeRenderCommandEncoder(descriptor: tonePass) {
            encoder.setRenderPipelineState(tonePipeline)
            encoder.setFragmentTexture(scene, index: 0)
            encoder.setFragmentBytes(
                &uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            setOrbs(encoder.setFragmentBytes, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
        tonePass.colorAttachments[0].texture = nil
    }

    /// Steps the flock without drawing it. The scene's trail no longer matches the flock, so
    /// the next frame starts a new one.
    func encodeStep(features: LiveFeatures, dt: Float, on commands: MTLCommandBuffer) {
        var uniforms = makeUniforms(features, dt: dt, headroom: 1, width: 1, height: 1)
        encodeStep(&uniforms, on: commands)
        trailWeight = 0
    }

    /// Splats the particles into the grid, takes its gradient, then steers each particle by
    /// them and the orbs.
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
            encoder.setComputePipelineState(gradientPipeline)
            encoder.setTexture(atlas, index: 0)
            encoder.setTexture(field, index: 1)
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            // 512 pixels a side, a whole number of 16 by 16 groups.
            let group = MTLSize(width: 16, height: 16, depth: 1)
            encoder.dispatchThreadgroups(
                MTLSize(
                    width: atlas.width / group.width, height: atlas.height / group.height, depth: 1),
                threadsPerThreadgroup: group)
            encoder.setComputePipelineState(steerPipeline)
            encoder.setBuffer(positions, offset: 0, index: 0)
            encoder.setBuffer(velocities, offset: 0, index: 1)
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            setOrbs(encoder.setBytes, index: 3)
            dispatch(encoder, steerPipeline)
            encoder.endEncoding()
        }
        seconds += uniforms.motion.x
    }

    private func setOrbs(_ set: (UnsafeRawPointer, Int, Int) -> Void, index: Int) {
        orbs.orbs.withUnsafeBytes { set($0.baseAddress!, $0.count, index) }
    }

    /// One thread a particle, in whole threadgroups: the Mac1 family has no uneven ones.
    private func dispatch(_ encoder: MTLComputeCommandEncoder, _ pipeline: MTLComputePipelineState)
    {
        let width = min(256, pipeline.maxTotalThreadsPerThreadgroup)
        encoder.dispatchThreadgroups(
            MTLSize(width: (particleCount + width - 1) / width, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1))
    }

    /// What the scene's sides are of a `width` by `height` target's.
    static func sceneScale(width: Int, height: Int) -> Float {
        min(1, (largestScenePixels / Float(max(width * height, 1))).squareRoot())
    }

    /// The scene target, made again, with no trail, only when the size changes.
    private func sceneTexture(width: Int, height: Int) -> MTLTexture? {
        if let scene, scene.width == width, scene.height == height { return scene }
        trailWeight = 0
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

    /// The orbs and the uniforms for a step of `dt` drawn into a `width` by `height` target.
    private func makeUniforms(
        _ features: LiveFeatures, dt: Float, headroom: Float, width: Int, height: Int
    ) -> FlockUniforms {
        let cells = Float(Self.gridCells)
        let cellWidth = 2 * Self.gridHalfWidth / cells
        let sphereCells =
            4 / 3 * Float.pi * Self.sphereRadius * Self.sphereRadius * Self.sphereRadius
            / (cellWidth * cellWidth * cellWidth)
        let count = Float(particleCount)
        let room = max(headroom, 1)
        let viewProjection = viewProjection(aspect: Float(width) / Float(max(height, 1)))
        orbs.update(features, seconds: seconds + dt)
        project(viewProjection, width: Float(width), height: Float(height))
        let level = features.isTapped ? min(max(features.level, 0), 1) : 0
        // Light per particle for the same total light at any count and size; fewer particles
        // each draw a longer line, so the picture stays as full.
        let scale = Self.sceneScale(width: width, height: height)
        let sceneWidth = Float(width) * scale
        let sceneHeight = Float(height) * scale
        let share =
            sceneWidth * sceneHeight / Self.referencePixels * Float(Self.appleSiliconParticles)
            / count
        let line = min(max(Self.lineFrames * share.squareRoot(), Self.lineFrames), Self.longestLine)
        return FlockUniforms(
            grid: SIMD4(cells, Float(Self.atlasColumns), Self.gridHalfWidth, count),
            steer: SIMD4(Self.alignment, Self.densityForce, Self.settleDensity, Self.flowPull),
            motion: SIMD4(
                dt, Self.topSpeed * (1 + Self.levelPace * level), Self.lowestSpeed, seconds + dt),
            bounds: SIMD4(Self.sphereRadius, Self.spherePull, sphereCells / count, Self.flowSpeed),
            viewProjection: viewProjection,
            look: SIMD4(Self.particleBrightness * share, line, Self.heat, Self.coreWhite),
            view: SIMD4(
                sceneWidth, sceneHeight, Self.cameraDistance - Self.sphereRadius,
                Self.cameraDistance + 1.2 * Self.sphereRadius),
            orbForce: forces,
            orbShape: SIMD4(Orbs.shell, Orbs.reach, Float(Orbs.count), Self.centerPull),
            orbLook: SIMD4(Self.coreLight, Self.coreSize, Self.haloLight, Self.haloReach),
            burst: SIMD4(Self.burstLight, Self.burstTravel, Self.burstWidth, Self.burstRays),
            lens: SIMD4(Self.lensPull, Self.lensReach, Self.lensTwist, Self.orbDrawnRadii),
            tone: SIMD4(room, Self.knee(headroom: room), scale, 0))
    }

    /// Puts each orb's center and radius on the target, in pixels from the top left.
    private func project(_ viewProjection: simd_float4x4, width: Float, height: Float) {
        for index in orbs.orbs.indices {
            let center = orbs.orbs[index].center
            let clip = viewProjection * SIMD4(center.x, center.y, center.z, 1)
            let depth = max(clip.w, 1e-3)
            orbs.orbs[index].screen = SIMD4(
                (clip.x / depth * 0.5 + 0.5) * width, (0.5 - clip.y / depth * 0.5) * height,
                center.w * viewProjection.columns.1.y * 0.5 * height / depth, 0)
        }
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
