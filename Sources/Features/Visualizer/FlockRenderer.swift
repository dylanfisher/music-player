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
    /// The count at which a particle's light was tuned; more particles each give less.
    static let referenceParticles: Float = 1_000_000
    /// The most particles splatted into the grid; past it a stride picks a sample that stands
    /// for all (ADR 0247).
    static let largestSplat = 1_000_000

    /// Every how many particles one is splatted, for `count` drawn.
    static func splatStride(_ count: Int) -> Int { (count + largestSplat - 1) / largestSplat }

    /// How many particles the splat draws: those at whole strides under `count`.
    static func splatted(_ count: Int) -> Int {
        let stride = splatStride(count)
        return (count + stride - 1) / stride
    }

    /// The light per particle is set for a million on 2560 by 1440; fewer particles or more
    /// pixels make each brighter, so the light stays the same at any count.
    static let referencePixels: Float = 2560 * 1440
    /// How far, in orb radii, the last pass draws an orb, its lens and its burst: past it all
    /// of them are below a hundredth of the dimmest light a particle adds.
    static let orbDrawnRadii: Float = 16
    /// The camera's near plane, in world units from the eye.
    static let nearPlane: Float = 0.1
    /// How far from the center, in sphere radii, a particle can stray: the far plane's reach.
    static let particleReach: Float = 1.2

    /// With the director on, the most the kick's weight scales the low onset's shocks at the
    /// default Kick Hardness: harder shocks, with the looks' attraction, packed hard techno into
    /// a clump. The bound moves with the hardness, so turning it up still hardens the shocks,
    /// and the beat's light, the camera's punch and the thump go on with the weight whole.
    static let shockKickMost: Float = 0.75

    /// The low onset's shock scale for the kick's weight `kick` at Kick Hardness `hardness`:
    /// all of it with the director off, as the panel asks; with it on, bounded.
    static func shockScale(kick: Float, hardness: Float, directed: Bool) -> Float {
        guard directed else { return kick }
        return min(kick, shockKickMost * hardness / Float(Tune.kickHardness.defaultValue))
    }

    /// The sprites' radius: in Sprites mode they ease from `width` to the takeover's
    /// `takeoverWidth` by `takeover`, as the lines hand over to its sprites in the others.
    static func spriteRadius(
        width: Float, takeoverWidth: Float, takeover: Float, sprites: Bool
    ) -> Float {
        sprites ? width + (takeoverWidth - width) * takeover : takeoverWidth
    }

    /// The formations' axis for the shader, which takes it as unit length: `axis` normalized,
    /// or straight up for one too short to have a direction, which would make them NaN.
    static func formationAxis(_ axis: SIMD3<Float>) -> SIMD3<Float> {
        let length = simd_length(axis)
        return length > 1e-6 ? axis / length : SIMD3(0, 1, 0)
    }

    /// The kick's thump, `thump` times the `kick` weight and the low orb's `beat`, held to
    /// what keeps the farthest particle it pushes out in front of the near plane for a camera
    /// at `distance`, which an eye on its circle is never nearer than.
    static func thumpShare(thump: Float, kick: Float, beat: Float, distance: Float) -> Float {
        let room = (distance - nearPlane) / (particleReach * sphereRadius) - 1
        return min(thump * kick * beat, max(room, 0))
    }

    /// How often, in simulated seconds, the GPU counts the occupancy.
    static let occupancySeconds: Float = 0.5
    /// The grid's cells whose centers lie inside the sphere, as `countOccupied` finds them.
    static let sphereCellCount: Int = {
        let cells = gridCells
        var inside = 0
        for x in 0..<cells {
            for y in 0..<cells {
                for z in 0..<cells {
                    let cell = SIMD3(Float(x), Float(y), Float(z))
                    let center = ((cell + 0.5) / Float(cells) * 2 - 1) * gridHalfWidth
                    if simd_length(center) <= sphereRadius { inside += 1 }
                }
            }
        }
        return inside
    }()

    let device: MTLDevice
    /// The particles the buffers hold, and the first `particleCount` of them that are drawn.
    private(set) var capacity: Int
    private(set) var particleCount: Int
    private(set) var positions: MTLBuffer
    private(set) var velocities: MTLBuffer
    /// Each particle's position before the last step, which a joined streak or a sprite
    /// starts from.
    private(set) var previous: MTLBuffer
    /// Each particle's light after the last step, as half floats.
    private(set) var lights: MTLBuffer
    let queue: MTLCommandQueue
    private let splatPipeline: MTLRenderPipelineState
    private let gradientPipeline: MTLComputePipelineState
    private let steerPipeline: MTLComputePipelineState
    private let seedPipeline: MTLComputePipelineState
    private let drawPipeline: MTLRenderPipelineState
    private let spritePipeline: MTLRenderPipelineState
    private let fadePipeline: MTLRenderPipelineState
    private let trailPipeline: MTLRenderPipelineState
    private let tonePipeline: MTLRenderPipelineState
    private let countPipeline: MTLComputePipelineState
    private let occupancyCount: OccupancyCount
    /// When the GPU last counted the occupancy, in `seconds`.
    private var countedAt = -Float.infinity
    /// The uniforms of the last step, which `readOccupancy` counts with.
    private(set) var lastStep: FlockUniforms?
    private let atlas: MTLTexture
    /// The density gradient at each cell, laid out like `atlas`.
    private let field: MTLTexture
    /// The curl of the flock's mean velocity, laid out like the grid, for its self-stir.
    private let curl: MTLTexture
    private var scene: MTLTexture?
    /// The last target drawn into, whose shape a step that draws nothing keeps.
    private var drawnSize = (width: 1920, height: 1080)
    private let atlasPass = MTLRenderPassDescriptor()
    private let scenePass = MTLRenderPassDescriptor()
    private let tonePass = MTLRenderPassDescriptor()
    private(set) var orbs = Orbs()
    /// The shocks, bursts and comets hitting the flock; the window's keys and the director
    /// start them (ADR 0246).
    var events = FlockEvents()
    /// Moves the values around the panel's and starts events while `.director` is on
    /// (ADR 0246).
    private(set) var director = Director()
    private var wasDirected = false
    /// The track the director last heard of, and the seed it came with, nil before one.
    private var track: VisualizedTrack?
    private var trackSeed: UInt32?
    /// The song's map of the track, once the app hands it over, and the seconds into the track
    /// played now, which the director plans from (ADR 0249).
    private var songMap: SongMap?
    var songPosition: SongPosition?
    /// What the director gave the last frame, nil with it off.
    private(set) var direction: Direction?
    /// What the brightness is multiplied by for the occupancy, eased.
    private(set) var occupancyLight: Float = 1
    /// What the shaders read of `events`, kept so a frame doesn't allocate them.
    private var shocks = [Shock](repeating: .none, count: FlockEvents.shockCount)
    private var comets = [Comet](repeating: .none, count: FlockEvents.cometCount)
    /// The weight of the frames the scene's running average holds; 0 for a scene with none.
    private var trailWeight: Float = 0
    /// The slow trails' own picture (ADR 0248, 99i3), the size of the scene; whether it must
    /// start clear; and the seconds since a particle last left a trail in it, after which
    /// it's dark and is neither drawn nor added.
    private var slowTrails: MTLTexture?
    var slowTrailsTexture: MTLTexture? { slowTrails }
    private var slowTrailsClear = true
    private var sinceTrail = Float.infinity
    private let trailPass = MTLRenderPassDescriptor()
    /// Seconds simulated, which move the flow field.
    private(set) var seconds: Float = 0
    /// The orbs' clock, which runs at the path speed; the hue's phase in turns of its swing;
    /// the camera's angle. Each is kept apart so a change of its rate doesn't make it jump.
    private var orbSeconds: Float = 0
    /// The last step that moved the flock, which a velocity streak spans.
    private var streakSeconds: Float = 1.0 / 60
    private var huePhase: Float = 0
    private var cameraAngle: Float = 0
    /// The slow forces and trails, and the camera's cut, with the director off: none, unless a
    /// test sets them.
    var ambience = Ambience.Frame()
    var cut = CameraCuts.Frame()
    /// Replaces the camera's distance, so a test can put the eye where the tuning's range never
    /// does, past an orb.
    var eyeDistance: Float?
    /// The values the next frame uses (ADR 0245), and the director's base.
    var tuning = TuningValues()
    /// The occupancy of the ribbons at the defaults, over which the light rises.
    static let ribbonOccupancy: Float = 0.2
    /// The most the occupancy raises the light, and how long the light takes to follow it.
    static let mostOccupancyLight: Float = 5
    static let occupancyLightSeconds: Float = 0.4

    /// The device to draw with, or why there's none.
    static func systemDevice() throws -> MTLDevice {
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw VisualizerError(description: "This Mac has no Metal device.")
        }
        return device
    }

    /// The device tier's count (`ParticleTier`).
    static func particleCount(for device: MTLDevice) -> Int { ParticleTier.count(for: device) }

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
        guard let queue = device.makeCommandQueue() else {
            throw VisualizerError(description: "The GPU has no command queue.")
        }
        self.queue = queue
        (positions, velocities, previous, lights) = try Self.particleBuffers(device, particleCount)
        splatPipeline = try pipeline("splatVertex", "splatFragment", blend: .one)
        drawPipeline = try pipeline("drawVertex", "drawFragment", blend: .one)
        spritePipeline = try pipeline("spriteVertex", "spriteFragment", blend: .one)
        fadePipeline = try pipeline("screenVertex", "fadeFragment", blend: .blendColor)
        trailPipeline = try pipeline("trailVertex", "drawFragment", blend: .one)
        tonePipeline = try pipeline("screenVertex", "toneFragment", blend: nil)
        steerPipeline = try device.makeComputePipelineState(
            function: try function("steerParticles"))
        gradientPipeline = try device.makeComputePipelineState(
            function: try function("gradientField"))
        countPipeline = try device.makeComputePipelineState(
            function: try function("countOccupied"))
        occupancyCount = try OccupancyCount(device: device, sphereCells: Self.sphereCellCount)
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
        guard let curl = device.makeTexture(descriptor: atlasDescriptor) else {
            throw VisualizerError(description: "The GPU couldn't hold the flock's grid.")
        }
        self.atlas = atlas
        self.field = field
        self.curl = curl
        for pass in [atlasPass, scenePass] {
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            pass.colorAttachments[0].storeAction = .store
        }
        atlasPass.colorAttachments[0].texture = atlas
        tonePass.colorAttachments[0].loadAction = .dontCare
        tonePass.colorAttachments[0].storeAction = .store
        seedPipeline = try device.makeComputePipelineState(
            function: try function("seedParticles"))
        try seed()
    }

    private static func particleBuffers(_ device: MTLDevice, _ count: Int) throws -> (
        MTLBuffer, MTLBuffer, MTLBuffer, MTLBuffer
    ) {
        let length = count * MemoryLayout<SIMD4<Float>>.stride
        guard let positions = device.makeBuffer(length: length, options: .storageModePrivate),
            let velocities = device.makeBuffer(length: length, options: .storageModePrivate),
            let previous = device.makeBuffer(length: length, options: .storageModePrivate),
            let lights = device.makeBuffer(
                length: count * 4 * MemoryLayout<UInt16>.size, options: .storageModePrivate)
        else { throw VisualizerError(description: "The GPU couldn't hold the particles.") }
        return (positions, velocities, previous, lights)
    }

    private func seed() throws {
        guard let commands = queue.makeCommandBuffer(),
            let encoder = commands.makeComputeCommandEncoder()
        else { throw VisualizerError(description: "The GPU couldn't seed the particles.") }
        var count = UInt32(capacity)
        encoder.setComputePipelineState(seedPipeline)
        encoder.setBuffer(positions, offset: 0, index: 0)
        encoder.setBuffer(velocities, offset: 0, index: 1)
        encoder.setBytes(&count, length: MemoryLayout<UInt32>.size, index: 2)
        encoder.setBuffer(previous, offset: 0, index: 3)
        encoder.setBuffer(lights, offset: 0, index: 4)
        dispatch(encoder, seedPipeline)
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        try Self.check(commands.status, commands.error, doing: "seed the particles")
    }

    /// Throws when a command buffer the GPU finished failed: a GPU can make the buffers and
    /// still fail the work on them, which would leave the particles unseeded.
    static func check(_ status: MTLCommandBufferStatus, _ error: Error?, doing work: String) throws
    {
        guard status == .error || error != nil else { return }
        throw VisualizerError(
            description: "The GPU couldn't \(work): " + (error.map { "\($0)" } ?? "it failed"))
    }

    /// Makes the buffers again for `count` particles, seeded afresh, with no trail: for a
    /// change of the Particles parameter.
    func rebuild(capacity count: Int) throws {
        precondition(count > 0, "\(count) particles")
        let kept = (positions, velocities, previous, lights, capacity, particleCount, trailWeight)
        do {
            (positions, velocities, previous, lights) = try Self.particleBuffers(device, count)
            capacity = count
            particleCount = count
            trailWeight = 0
            try seed()
            // The slow trails' lines were the old particles'.
            slowTrailsClear = true
            sinceTrail = .infinity
        } catch {
            // A failed rebuild leaves the particles it had, so the caller's count still fits.
            (positions, velocities, previous, lights, capacity, particleCount, trailWeight) = kept
            throw error
        }
    }

    func makeCommandBuffer() -> MTLCommandBuffer? { queue.makeCommandBuffer() }

    /// Draws only the first `count` particles from now on, at most `capacity`; the rest stay
    /// where they are.
    /// Draws `count` of the particles made: fewer while frames run late, all of them again
    /// once halving is off.
    func draw(count: Int) {
        precondition(count > 0 && count <= capacity, "\(count) particles of \(capacity)")
        let cut = count < particleCount
        particleCount = count
        director.note(
            cut
                ? "particles cut to \(count.formatted()) for late frames"
                : "particles back to \(count.formatted())")
    }

    /// An event fired from the window's keys, noted in the director's log.
    enum HandEvent: String {
        case shock, burst, comet
    }

    func fire(_ event: HandEvent) {
        switch event {
        case .shock: events.startShock(at: orbs.orbs[0].position, size: 1)
        case .burst: events.startBurst(size: 1)
        case .comet: events.startComet(size: 1)
        }
        director.note("by hand: \(event.rawValue)")
    }

    /// Tells the director about the track playing, when it changes, and seeds its picks with
    /// `seed`, which the caller makes from the track and the time, so a track looks different
    /// each time it plays and a test repeats.
    func follow(track: VisualizedTrack?, seed: @autoclosure () -> UInt32) {
        guard track != self.track else { return }
        self.track = track
        let seed = seed()
        trackSeed = seed
        songMap = nil
        director.startTrack(track, seed: seed)
    }

    /// The track playing started again, as another item: the director starts the track over
    /// with the map it has.
    func restartTrack() {
        guard let trackSeed else { return }
        director.startTrack(track, seed: trackSeed)
        if let songMap { director.useMap(songMap) }
    }

    /// Writes `text` to the director's log.
    func note(_ text: String) {
        director.note(text)
    }

    /// The song's map of the track playing.
    func useMap(_ map: SongMap) {
        songMap = map
        director.useMap(map)
    }

    /// N in the window: the director's next look.
    func nextLook() {
        director.nextLook(base: tuning)
    }

    /// Steps the flock by `dt` seconds, already clamped by the caller, and draws it into
    /// `target`, an `rgba16Float` texture, mapped to `headroom`, the brightest value the
    /// screen shows now (1 on an SDR screen).
    func encodeFrame(
        into target: MTLTexture, features: LiveFeatures, dt: Float, headroom: Float,
        on commands: MTLCommandBuffer
    ) {
        drawnSize = (target.width, target.height)
        var uniforms = makeUniforms(
            features, dt: dt, headroom: headroom, width: target.width, height: target.height)
        encodeStep(&uniforms, on: commands)
        let scale = sceneScale(width: target.width, height: target.height)
        guard
            let scene = sceneTexture(
                width: max(Int((Float(target.width) * scale).rounded()), 1),
                height: max(Int((Float(target.height) * scale).rounded()), 1))
        else { return }
        // The scene is a running average of the frames, so a particle leaves a trail that
        // fades over `trailSeconds`: what it holds is scaled down and the new frame added at
        // the weight that keeps the average's light the same, all of it for the first frame.
        // A step of zero draws the same flock again, and adding it to the average would only
        // grow the average's weight, so it starts the average over with this one frame.
        encodeSlowTrails(&uniforms, dt: dt, on: commands)
        let keep = tuning.isOn(.trails) && dt > 0 ? exp(-dt / tuning.float(.trailSeconds)) : 0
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
            encoder.setVertexBuffer(positions, offset: 0, index: 0)
            encoder.setVertexBuffer(velocities, offset: 0, index: 1)
            encoder.setVertexBuffer(previous, offset: 0, index: 4)
            encoder.setVertexBuffer(lights, offset: 0, index: 5)
            // The takeover's larger sprites cross-fade with the lines, the light shared out
            // between them, so the drawn size eases (ADR 0248).
            let takeover = uniforms.axis.w
            let sprites = tuning.choice(.streaks, as: StreakMode.self) == .sprites
            if sprites || takeover > 0 {
                var spriteUniforms = uniforms
                if !sprites { spriteUniforms.look.x *= takeover }
                spriteUniforms.draw.y = Self.spriteRadius(
                    width: uniforms.draw.y, takeoverWidth: tuning.float(.takeoverSprites),
                    takeover: takeover, sprites: sprites)
                encoder.setRenderPipelineState(spritePipeline)
                encoder.setVertexBytes(
                    &spriteUniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
                encoder.setFragmentBytes(
                    &spriteUniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
                encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: particleCount)
            }
            if !sprites && takeover < 1 {
                var lineUniforms = uniforms
                lineUniforms.look.x *= 1 - takeover
                encoder.setRenderPipelineState(drawPipeline)
                encoder.setVertexBytes(
                    &lineUniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
                encoder.drawPrimitives(
                    type: .line, vertexStart: 0, vertexCount: 2 * particleCount)
            }
            encoder.endEncoding()
        }
        tonePass.colorAttachments[0].texture = target
        if let encoder = commands.makeRenderCommandEncoder(descriptor: tonePass) {
            encoder.setRenderPipelineState(tonePipeline)
            encoder.setFragmentTexture(scene, index: 0)
            encoder.setFragmentTexture(slowTrails ?? scene, index: 1)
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
        // The last target's size, so the camera, and the lit share it sees, keep its shape.
        var uniforms = makeUniforms(
            features, dt: dt, headroom: 1, width: drawnSize.width, height: drawnSize.height)
        encodeStep(&uniforms, on: commands)
        trailWeight = 0
        slowTrailsClear = true
    }

    /// Fades the slow trails and draws the trailing share's new segments into them, while
    /// the director asks for trails or what they hold hasn't faded; `uniforms.trail.w` says
    /// whether the last pass adds them.
    private func encodeSlowTrails(
        _ uniforms: inout FlockUniforms, dt: Float, on commands: MTLCommandBuffer
    ) {
        let ambience = direction?.ambience ?? self.ambience
        let trailing = Int(ambience.trailShare * Float(particleCount))
        let draws = ambience.trail > 0 && trailing > 0
        if dt > 0 { sinceTrail = draws ? 0 : sinceTrail + dt }
        // Past ten fade times a trail holds under a twenty-thousandth of its light.
        let lit = sinceTrail < 10 * ambience.trailSeconds
        uniforms.trail.w = lit && !slowTrailsClear || draws ? 1 : 0
        guard uniforms.trail.w > 0, let scene else {
            slowTrailsClear = true
            return
        }
        if slowTrails?.width != scene.width || slowTrails?.height != scene.height {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: Self.pixelFormat, width: scene.width, height: scene.height,
                mipmapped: false)
            descriptor.storageMode = .private
            descriptor.usage = [.renderTarget, .shaderRead]
            slowTrails = device.makeTexture(descriptor: descriptor)
            slowTrailsClear = true
        }
        guard let slowTrails else { return }
        trailPass.colorAttachments[0].texture = slowTrails
        trailPass.colorAttachments[0].loadAction = slowTrailsClear ? .clear : .load
        trailPass.colorAttachments[0].clearColor = MTLClearColor(
            red: 0, green: 0, blue: 0, alpha: 0)
        trailPass.colorAttachments[0].storeAction = .store
        slowTrailsClear = false
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: trailPass) else { return }
        if dt > 0 {
            let keep = exp(-dt / ambience.trailSeconds)
            encoder.setRenderPipelineState(fadePipeline)
            encoder.setBlendColor(red: keep, green: keep, blue: keep, alpha: keep)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        if draws && dt > 0 {
            encoder.setRenderPipelineState(trailPipeline)
            encoder.setVertexBuffer(positions, offset: 0, index: 0)
            encoder.setVertexBuffer(velocities, offset: 0, index: 1)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            encoder.setVertexBuffer(previous, offset: 0, index: 4)
            encoder.setVertexBuffer(lights, offset: 0, index: 5)
            // The trailing share is a run of the particles from a start that slides, so which
            // ones trail changes over minutes; their order is the seed's, which is random.
            let count = min(trailing, particleCount)
            let start = min(Int(ambience.trailStart * Float(particleCount)), particleCount - 1)
            let first = min(count, particleCount - start)
            encoder.drawPrimitives(type: .line, vertexStart: 2 * start, vertexCount: 2 * first)
            if count > first {
                encoder.drawPrimitives(
                    type: .line, vertexStart: 0, vertexCount: 2 * (count - first))
            }
        }
        encoder.endEncoding()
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
            encoder.drawPrimitives(
                type: .point, vertexStart: 0, vertexCount: Self.splatted(particleCount))
            encoder.endEncoding()
        }
        if let encoder = commands.makeComputeCommandEncoder() {
            encoder.setComputePipelineState(gradientPipeline)
            encoder.setTexture(atlas, index: 0)
            encoder.setTexture(field, index: 1)
            encoder.setTexture(curl, index: 2)
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            dispatchOverAtlas(encoder)
            // The occupancy about twice a second, read when the GPU is done, never waited on.
            if seconds - countedAt >= Self.occupancySeconds, occupancyCount.begin(on: commands) {
                countedAt = seconds
                encodeCount(encoder, uniforms: &uniforms, into: occupancyCount)
                commands.addCompletedHandler { [occupancyCount] _ in occupancyCount.finish() }
            }
            events.write(shocks: &shocks, comets: &comets)
            encoder.setComputePipelineState(steerPipeline)
            encoder.setBuffer(positions, offset: 0, index: 0)
            encoder.setBuffer(velocities, offset: 0, index: 1)
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            setOrbs(encoder.setBytes, index: 3)
            encoder.setBuffer(previous, offset: 0, index: 4)
            encoder.setBuffer(lights, offset: 0, index: 5)
            shocks.withUnsafeBytes { encoder.setBytes($0.baseAddress!, length: $0.count, index: 6) }
            comets.withUnsafeBytes { encoder.setBytes($0.baseAddress!, length: $0.count, index: 7) }
            dispatch(encoder, steerPipeline)
            encoder.endEncoding()
        }
        seconds += uniforms.motion.x
        lastStep = uniforms
    }

    /// One thread an atlas pixel: 512 a side, a whole number of 16 by 16 groups.
    private func dispatchOverAtlas(_ encoder: MTLComputeCommandEncoder) {
        let group = MTLSize(width: 16, height: 16, depth: 1)
        encoder.dispatchThreadgroups(
            MTLSize(
                width: atlas.width / group.width, height: atlas.height / group.height, depth: 1),
            threadsPerThreadgroup: group)
    }

    /// Counts the occupied cells of the atlas the last splat filled, and the frame's cells they
    /// fall in, into `count`'s buffers, zeroed.
    private func encodeCount(
        _ encoder: MTLComputeCommandEncoder, uniforms: inout FlockUniforms,
        into count: OccupancyCount
    ) {
        encoder.setComputePipelineState(countPipeline)
        encoder.setTexture(atlas, index: 0)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
        encoder.setBuffer(count.buffer, offset: 0, index: 1)
        encoder.setBuffer(count.screen, offset: 0, index: 2)
        dispatchOverAtlas(encoder)
    }

    /// The share of the grid's cells inside the sphere that held particles at the last count,
    /// about twice a second; nil before the first.
    var occupancy: Float? { occupancyCount.share }

    /// The share of the frame's cells an occupied cell fell in at the last count; nil before
    /// the first.
    var litShare: Float? { occupancyCount.litShare }
    /// The last contrast of the frame counted, nil before the first count.
    var contrast: Float? { occupancyCount.contrast }

    /// The occupancy of the grid the last step filled, counted now and waited for; for the
    /// tests.
    func readOccupancy() throws -> Float { try readCounts().occupancy }

    /// The occupancy and the lit share of the grid the last step filled, counted now and
    /// waited for; for the tests.
    func readCounts() throws -> (occupancy: Float, lit: Float) {
        let count = try OccupancyCount(device: device, sphereCells: Self.sphereCellCount)
        guard let commands = queue.makeCommandBuffer(), count.begin(on: commands),
            let encoder = commands.makeComputeCommandEncoder()
        else { throw VisualizerError(description: "The GPU couldn't count the occupancy.") }
        guard var uniforms = lastStep else {
            throw VisualizerError(description: "No step has filled the grid to count.")
        }
        encodeCount(encoder, uniforms: &uniforms, into: count)
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        count.finish()
        guard let share = count.share, let lit = count.litShare else {
            throw VisualizerError(description: "The occupancy count didn't finish.")
        }
        return (share, lit)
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
    func sceneScale(width: Int, height: Int) -> Float {
        guard tuning.isOn(.sceneCap) else { return 1 }
        let largest = tuning.float(.sceneMegapixels) * 1_000_000
        return min(1, (largest / Float(max(width * height, 1))).squareRoot())
    }

    /// The scene's size in pixels, once a frame has been drawn.
    var sceneSize: (width: Int, height: Int)? { scene.map { ($0.width, $0.height) } }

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

    /// The light below which the last pass changes nothing: `share` of the headroom, and
    /// never past SDR white, so everything up to white looks as it would without EDR.
    static func knee(headroom: Float, share: Float) -> Float {
        min(share * headroom, 1)
    }

    /// The orbs and the uniforms for a step of `dt` drawn into a `width` by `height` target.
    private func makeUniforms(
        _ heard: LiveFeatures, dt: Float, headroom: Float, width: Int, height: Int
    ) -> FlockUniforms {
        let base = tuning
        if base.isOn(.director) {
            // Switched on, it starts over: what it kept from before would resume a stale clock,
            // cues and onsets, and its values would jump.
            // It hears of the track again, or the genre's prior and the seed would be lost
            // until the next one.
            if !wasDirected {
                director = Director(log: director.log)
                if let trackSeed { director.startTrack(track, seed: trackSeed) }
                if let songMap { director.useMap(songMap) }
            }
            direction = director.step(
                features: heard, occupancy: occupancy, lit: litShare, dt: dt, base: base,
                position: songPosition?.seconds, seeks: songPosition?.seeks ?? 0)
        } else {
            direction = nil
        }
        wasDirected = base.isOn(.director)
        // Locked on a kick, the low onset is the director's, on the beat (ADR 0248).
        var features = heard
        if let kick = direction?.lowOnset { features.onsets[0] = kick }
        let t = DirectedTuning(base: base, direction: direction)
        if dt > 0 {
            // A burst throws much of the flock out of the sphere, where the count doesn't
            // look, so its scatter counts as filling the sphere, and so it does before the
            // first count.
            let scattered =
                Self.ribbonOccupancy + (1 - Self.ribbonOccupancy) * events.scatter
            let target = Self.occupancyLight(
                max(occupancy ?? 0, scattered), power: t.float(.spreadLight))
            occupancyLight +=
                (target - occupancyLight) * (1 - exp(-dt / Self.occupancyLightSeconds))
        }
        let cells = Float(Self.gridCells)
        let cellWidth = 2 * Self.gridHalfWidth / cells
        let sphereCells =
            4 / 3 * Float.pi * Self.sphereRadius * Self.sphereRadius * Self.sphereRadius
            / (cellWidth * cellWidth * cellWidth)
        let count = Float(particleCount)
        let room = max(headroom, 1)
        // A velocity streak spans the last step that moved, so a still flock keeps it.
        if dt > 0 { streakSeconds = dt }
        orbSeconds += dt * t.float(.pathSpeed)
        huePhase += dt / t.float(.hueDriftSeconds)
        if base.isOn(.cameraOrbit) { cameraAngle += dt * t.float(.orbitSpeed) }
        let look = direction?.look ?? LookFrame.undirected(base)
        orbs.update(
            features, seconds: orbSeconds, huePhase: huePhase, dt: dt, tuning: t,
            count: direction.map { Int($0.orbCount.rounded()) }, arrangement: look.arrangement,
            pairing: look.pairing, atOnce: look.orbsAtOnce)
        events.advance(dt: dt, tuning: base)
        // The kick's hardness, from the panel and, with the director on, the intensity.
        let kick = base.float(.kickHardness) * (direction?.kick ?? 1)
        let minor = direction?.shockScale ?? 1
        events.follow(
            onsets: features.onsets, isTapped: features.isTapped, orbs: orbs, dt: dt,
            scales: SIMD3(
                Self.shockScale(
                    kick: kick, hardness: base.float(.kickHardness), directed: direction != nil),
                minor, minor))
        if let direction {
            events.startBurst(size: direction.burst)
            events.startComet(size: direction.comet)
            events.startShock(at: orbs.orbs[0].position, size: direction.shock)
        }
        // The low orb's onset, eased over the attack, brightens the picture and narrows the
        // field of view a little.
        let beat = orbs.orbs[0].screen.w
        let shape = look.shape
        // The takeover zooms into the field, the inside move goes into the flock, and the
        // push closes in on it (ADR 0248).
        let takeover = shape.takeover
        let lookDistance =
            t.float(.cameraDistance) * (1 + (t.float(.takeoverZoom) - 1) * takeover)
            * (1 - 0.6 * shape.inside) * (1 - 0.35 * shape.push)
        // A cut moves the camera in one frame (ADR 0250); the scene's trails, drawn from the
        // last camera, start over.
        let cut = direction?.camera ?? self.cut
        if cut.cut { (trailWeight, slowTrailsClear) = (0, true) }
        let distance = eyeDistance ?? lookDistance * cut.distance
        let viewProjection = Self.camera(
            angle: cameraAngle + cut.angle, distance: distance,
            fieldOfView: t.float(.fieldOfView) * (1 - t.float(.cameraPunch) * kick * beat),
            aspect: Float(width) / Float(max(height, 1)),
            above: shape.above + (1 - shape.above) * cut.above)
        project(viewProjection, width: Float(width), height: Float(height))
        let level = features.isTapped ? min(max(features.level, 0), 1) : 0
        // Spread loosens the flock into a field; a burst's scatter spreads it as far while
        // it lasts and raises the top speed, so what the burst threw fills the sphere
        // instead of gathering again (ADR 0246).
        let scatter = events.scatter
        let spread = max(t.float(.spread), scatter, takeover)
        let loose = 1 - spread
        func toward(_ full: Tune) -> Float { 1 + (t.float(full) - 1) * spread }
        // Light per particle for the same total light at any count and size. Only the light
        // follows the count: a particle's drawn size comes from the panel's size values alone,
        // so a different count doesn't make the particles look bigger or softer (ADR 0247).
        let scale = sceneScale(width: width, height: height)
        let sceneWidth = Float(width) * scale
        let sceneHeight = Float(height) * scale
        let share =
            sceneWidth * sceneHeight / Self.referencePixels * Self.referenceParticles
            / count
        let streak = min(t.float(.streakFrames), t.float(.longestStreak))
        let topSpeed =
            t.float(.topSpeed) * (1 + t.float(.levelPace) * level)
            * (1 + (t.float(.burstSpeed) - 1) * scatter)
        let forces =
            base.isOn(.orbForces)
            ? SIMD4(
                t.float(.orbAttraction) * loose, t.float(.orbRepulsion),
                t.float(.orbSpin) * loose * (direction?.spin ?? 1), t.float(.onsetKick)) : .zero
        let ambience = direction?.ambience ?? self.ambience
        // A calm haze settles denser and parts less, so its banks hold.
        let settle =
            (t.float(.crowdDensity) + (t.float(.spreadDensity) - t.float(.crowdDensity)) * spread)
            * ambience.settle
        let drawsOrbs: Float = base.isOn(.orbDrawing) ? 1 : 0
        let lens: Float = base.isOn(.lens) ? 1 : 0
        let geometry = look.geometry
        // Rings pull hardest of the shapes; near the clump line their pull gives, so the flock
        // spreads back before the director has to unclump it.
        let pull =
            t.float(.formationPull) * ambience.formationPull
            * Self.ringsGive(
                occupancy: occupancy, clumped: base.float(.clumpOccupancy), rings: shape.rings)
        return FlockUniforms(
            grid: SIMD4(cells, Float(Self.atlasColumns), Self.gridHalfWidth, count),
            steer: SIMD4(
                t.float(.alignment) * loose, t.float(.cohesion) * loose, settle,
                t.float(.flowStrength)),
            motion: SIMD4(
                dt, topSpeed, min(t.float(.lowestSpeed) * loose, topSpeed), seconds + dt),
            bounds: SIMD4(
                Self.sphereRadius, t.float(.boundPull),
                sphereCells / Float(Self.splatted(particleCount)),
                t.float(.flowSpeed) * toward(.spreadFlowSpeed) * (direction?.flow ?? 1)),
            viewProjection: viewProjection,
            look: SIMD4(
                t.float(.brightness) * share
                    * (1 + t.float(.beatPulse) * kick * beat * look.strobe)
                    * (direction?.light ?? 1) * occupancyLight, streak,
                t.float(.heat), t.float(.coreWhite)),
            view: SIMD4(
                sceneWidth, sceneHeight, lookDistance * cut.distance - Self.sphereRadius,
                lookDistance * cut.distance + 1.2 * Self.sphereRadius),
            orbForce: forces,
            orbShape: SIMD4(
                t.float(.orbShell), t.float(.orbReach), Float(orbs.orbs.count),
                t.float(.centerPull) * loose),
            orbLook: SIMD4(
                t.float(.coreLight) * drawsOrbs, t.float(.coreSize),
                t.float(.haloLight) * drawsOrbs, t.float(.haloReach)),
            burst: SIMD4(
                t.float(.ringLight) * drawsOrbs, t.float(.ringTravel), t.float(.ringWidth),
                t.float(.ringRays)),
            lens: SIMD4(
                t.float(.lensStrength) * lens, t.float(.lensReach), t.float(.lensTwist) * lens,
                Self.orbDrawnRadii),
            tone: SIMD4(
                room, Self.knee(headroom: room, share: t.float(.knee)), scale,
                Float(Self.splatStride(particleCount))),
            flock: SIMD4(
                t.float(.separation) * toward(.spreadSeparation) * ambience.separation,
                t.float(.flowScale) * toward(.spreadFlowScale), t.float(.whiteHot),
                t.float(.hitWhite)),
            draw: SIMD4(
                base.choice(.streaks, as: StreakMode.self).index, t.float(.spriteWidth),
                base.choice(.upscale, as: UpscaleFilter.self) == .nearest ? 1 : 0,
                Self.thumpShare(
                    thump: t.float(.thump), kick: kick, beat: beat,
                    distance: distance)),
            limits: SIMD4(
                t.float(.speedDrag), base.isOn(.softLimits) ? 1 : 0, streakSeconds,
                direction?.whiteness ?? 0),
            hits: SIMD4(
                exp(-dt / t.float(.hitSeconds)), t.float(.hitSpeed) - 1, t.float(.hitLight),
                t.float(.occupiedDensity)),
            form: SIMD4(shape.sheets, shape.lattice, shape.rings, shape.columns) * pull,
            fold: SIMD4(
                shape.mirror, Float(geometry.planes), Float(geometry.turns), geometry.spacing),
            axis: SIMD4(Self.formationAxis(geometry.axis), takeover),
            stir: SIMD4(
                look.selfStir,
                min(
                    t.float(.monoAccents) * ambience.tracerShare,
                    Float(Tune.monoAccents.range.upperBound)),
                t.float(.baseHue) + t.float(.hueBand) * sin(2 * .pi * huePhase),
                t.float(.saturation)),
            palette: SIMD4(
                look.fromPalette.index, look.palette.index, look.paletteShare, shape.exponent),
            wind: SIMD4(ambience.windAxis * ambience.windSpeed, ambience.steer),
            // The layers' count across the sphere's width: one per half wave.
            layers: SIMD4(ambience.layerAxis, .pi * ambience.layers / (2 * Self.sphereRadius)),
            haze: SIMD4(
                ambience.layerPhase.x, ambience.layerPhase.y, ambience.cloud,
                ambience.cloudScale),
            reach: SIMD4(
                Self.sphereRadius * ambience.reach, ambience.cloudSeconds, ambience.tracerLength,
                ambience.tracerReach),
            trail: SIMD4(ambience.trail, t.float(.trailSpeed), ambience.trailSpread, 0),
            tracer: SIMD4(
                Self.tracerShare(look), ambience.white, Ambience.colored,
                direction?.melodyHue ?? 0),
            bank: SIMD4(ambience.bank, ambience.bankScale, ambience.bankLevel, ambience.veils),
            bankPhase: ambience.bankPhase)
    }

    /// How much of the picture's palette is mono or tracer, whose saturated streaks are the
    /// tracers a longer streak is drawn for.
    static func tracerShare(_ look: LookFrame) -> Float {
        func traces(_ palette: Palette) -> Float {
            [.mono, .tracer, .melody].contains(palette) ? 1 : 0
        }
        return traces(look.fromPalette) * (1 - look.paletteShare)
            + traces(look.palette) * look.paletteShare
    }

    /// What the formation's pull is multiplied by: 1 away from the clump line, falling to
    /// `ringsLeast` as the occupancy falls to it, by the share of rings in the shape.
    static func ringsGive(occupancy: Float?, clumped: Float, rings: Float) -> Float {
        guard let occupancy, clumped > 0 else { return 1 }
        let room = min(max((occupancy - clumped) / (Self.ringsRoom * clumped), 0), 1)
        return 1 - rings * (1 - room) * (1 - Self.ringsLeast)
    }
    /// How far above the clump line, as a share of it, the rings start to give, and the least
    /// of their pull they keep.
    static let ringsRoom: Float = 0.5
    static let ringsLeast: Float = 0.3

    /// What the brightness is multiplied by at `occupancy`: the same light spread over more
    /// of the picture dims it, so it rises with the occupancy over the ribbons' to `power`,
    /// and never falls below 1, since a clump is already bright.
    static func occupancyLight(_ occupancy: Float, power: Float) -> Float {
        min(max(pow(occupancy / ribbonOccupancy, power), 1), mostOccupancyLight)
    }

    /// Puts each orb's center and radius on the target, in pixels from the top left.
    private func project(_ viewProjection: simd_float4x4, width: Float, height: Float) {
        for index in orbs.orbs.indices {
            let place = Self.place(
                of: orbs.orbs[index].center, viewProjection, width: width, height: height)
            orbs.setScreen(index, place)
        }
    }

    /// A sphere's center on a `width` by `height` target, in pixels from the top left, and its
    /// radius in pixels; a radius of 0, which the last pass skips, for one closer than the near
    /// plane, where dividing by its depth would give it a huge radius or flip it.
    static func place(
        of center: SIMD4<Float>, _ viewProjection: simd_float4x4, width: Float, height: Float
    ) -> SIMD3<Float> {
        let clip = viewProjection * SIMD4(center.x, center.y, center.z, 1)
        guard clip.w > nearPlane else { return .zero }
        return SIMD3(
            (clip.x / clip.w * 0.5 + 0.5) * width, (0.5 - clip.y / clip.w * 0.5) * height,
            center.w * viewProjection.columns.1.y * 0.5 * height / clip.w)
    }

}
