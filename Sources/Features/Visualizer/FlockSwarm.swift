import Analysis
import Choreography
import Log
import Metal
import simd

private let logger = moduleLogger()

/// The swarm's grid channels (ADR 0259), made when first wanted and read by the steer pass only
/// while their weight is above 0. Each stays linear in the particle count: the waves and the
/// slime are per-cell kernels over the density the splat already made, and the species cost a
/// second splat of at most `FlockRenderer.largestSplat` particles into an atlas of their own.
final class SwarmGrid {
    private let device: MTLDevice
    private let wavePipeline: MTLComputePipelineState
    private let speciesFieldPipeline: MTLComputePipelineState
    private let speciesSplatPipeline: MTLRenderPipelineState
    private let speciesPass = MTLRenderPassDescriptor()
    /// Each cell's excitation, rest and slime, two of them so a step reads the last one's.
    private var states: [MTLTexture] = []
    private var latest = 0
    private var slimeSlope: MTLTexture?
    private var waveSlope: MTLTexture?
    private var speciesAtlas: MTLTexture?
    private var speciesForces: MTLTexture?
    /// The densest cell a strike found, as its rank and index, for the next step to light.
    private let densest: MTLBuffer
    /// Whether the waves' and slime's grids hold nothing a step may read: the first, and after
    /// the effects were off.
    private(set) var isClear = true

    init(device: MTLDevice, library: MTLLibrary) throws {
        self.device = device
        wavePipeline = try device.makeComputePipelineState(
            function: try FlockRenderer.function("swarmField", in: library))
        speciesFieldPipeline = try device.makeComputePipelineState(
            function: try FlockRenderer.function("speciesField", in: library))
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = try FlockRenderer.function("speciesSplatVertex", in: library)
        descriptor.fragmentFunction = try FlockRenderer.function(
            FlockRenderer.splatFragmentName, in: library)
        let color = descriptor.colorAttachments[0]!
        color.pixelFormat = FlockRenderer.pixelFormat
        color.isBlendingEnabled = true
        color.rgbBlendOperation = .add
        color.alphaBlendOperation = .add
        color.sourceRGBBlendFactor = .one
        color.sourceAlphaBlendFactor = .one
        color.destinationRGBBlendFactor = .one
        color.destinationAlphaBlendFactor = .one
        speciesSplatPipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        guard
            let densest = device.makeBuffer(
                length: MemoryLayout<UInt32>.size, options: .storageModeShared)
        else { throw VisualizerError(description: "The GPU couldn't hold the strike's seed.") }
        self.densest = densest
        speciesPass.colorAttachments[0].loadAction = .clear
        speciesPass.colorAttachments[0].clearColor = MTLClearColor(
            red: 0, green: 0, blue: 0, alpha: 0)
        speciesPass.colorAttachments[0].storeAction = .store
    }

    /// Whether the waves' and slime's textures are made, the textures the species need if
    /// `species`; false if the GPU couldn't make them.
    var holdsWaves: Bool { states.count == 2 }
    var holdsSpecies: Bool { speciesForces != nil }

    private func texture(
        _ side: Int, usage: MTLTextureUsage
    ) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: FlockRenderer.pixelFormat, width: side, height: side,
            mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = usage
        return device.makeTexture(descriptor: descriptor)
    }

    /// Makes the textures of the waves and slime: 2 atlases of half floats for their state,
    /// and their slopes as 3D grids.
    func makeWaves(side: Int) -> Bool {
        guard !holdsWaves else { return true }
        let usage: MTLTextureUsage = [.shaderRead, .shaderWrite]
        guard let first = texture(side, usage: usage), let second = texture(side, usage: usage),
            let slime = FlockRenderer.gridTexture(device),
            let wave = FlockRenderer.gridTexture(device)
        else { return false }
        states = [first, second]
        slimeSlope = slime
        waveSlope = wave
        isClear = true
        return true
    }

    /// Makes the species' atlas and their forces' grid, a band of slices for each.
    func makeSpecies(side: Int) -> Bool {
        guard !holdsSpecies else { return true }
        guard let atlas = texture(side, usage: [.renderTarget, .shaderRead]),
            let forces = FlockRenderer.gridTexture(device, bands: Int(FlockRenderer.speciesCount))
        else { return false }
        speciesAtlas = atlas
        speciesForces = forces
        speciesPass.colorAttachments[0].texture = atlas
        return true
    }

    /// Notes that the effects were off this step: the next one starts from nothing.
    func rest() { isClear = true }

    /// One step of the waves and slime, over `atlas`'s density with the orbs as `setOrbs`
    /// puts them.
    func encodeWaves(
        _ encoder: MTLComputeCommandEncoder, uniforms: inout FlockUniforms, atlas: MTLTexture,
        setOrbs: (_ set: (UnsafeRawPointer, Int, Int) -> Void, _ index: Int) -> Void,
        dispatch: (MTLComputeCommandEncoder) -> Void
    ) {
        uniforms.waveGrid.y = isClear ? 1 : 0
        // A strike's first step finds its densest cell from nothing; nothing reads it until
        // then, the step after the last strike's.
        if uniforms.lightning.w > 0 { densest.contents().storeBytes(of: 0, as: UInt32.self) }
        encoder.setComputePipelineState(wavePipeline)
        encoder.setTexture(atlas, index: 0)
        encoder.setTexture(states[latest], index: 1)
        encoder.setTexture(states[1 - latest], index: 2)
        encoder.setTexture(slimeSlope, index: 3)
        encoder.setTexture(waveSlope, index: 4)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
        setOrbs(encoder.setBytes, 1)
        encoder.setBuffer(densest, offset: 0, index: 2)
        dispatch(encoder)
        latest = 1 - latest
        isClear = false
    }

    /// The species' splat into their atlas, on `commands`.
    func encodeSpeciesSplat(
        _ commands: MTLCommandBuffer, uniforms: inout FlockUniforms, positions: MTLBuffer,
        count: Int
    ) {
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: speciesPass) else {
            return
        }
        encoder.setRenderPipelineState(speciesSplatPipeline)
        encoder.setVertexBuffer(positions, offset: 0, index: 0)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
        encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: count)
        encoder.endEncoding()
    }

    /// The species' forces from their atlas.
    func encodeSpeciesField(
        _ encoder: MTLComputeCommandEncoder, uniforms: inout FlockUniforms,
        dispatch: (MTLComputeCommandEncoder) -> Void
    ) {
        encoder.setComputePipelineState(speciesFieldPipeline)
        encoder.setTexture(speciesAtlas, index: 0)
        encoder.setTexture(speciesForces, index: 1)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
        dispatch(encoder)
    }

    /// Binds what the steer pass reads as textures 4 to 6; `fallback` stands in for what isn't
    /// made, which the shader doesn't read at weight 0.
    func bind(to encoder: MTLComputeCommandEncoder, fallback: MTLTexture) {
        encoder.setTexture(slimeSlope ?? fallback, index: 4)
        encoder.setTexture(waveSlope ?? fallback, index: 5)
        encoder.setTexture(speciesForces ?? fallback, index: 6)
    }

    /// The last step's excitation, rest and slime texture, for the tests.
    var state: MTLTexture? { holdsWaves ? states[latest] : nil }
}

extension FlockRenderer {
    /// The swarm's noise at Swarm Jitter 1 and a part's noise of 1, in top speeds a second.
    /// At this share the panel's default and a main part sit at the knee of the flock's order,
    /// its polarisation half way between ordered and not (ADR 0259); 0.8, as first built,
    /// moved it by nothing a measure could see.
    static let noiseShare: Float = 14
    /// The seconds over which a particle's noise turns from one heading to the next.
    static let noiseSeconds: Float = 0.5
    /// How fast a circling noise turns, in radians a second (four turns), and how much
    /// stronger it is than the wandering one (ADR 0259). A particle's circle is its speed over
    /// the turn across, so the faster the turn, the tighter the flock stays for one disorder:
    /// at three turns and twice the noise the hard soak's rings filled 31% of the sphere.
    static let circleTurn: Float = 8 * .pi
    static let circleGain: Float = 2.4
    /// How far a front crosses a cell's width in the time a ripple does, and the rest after it.
    static let restSeconds: Float = 1.2
    /// The density past which a cell escapes, in the settling density.
    static let escapeDensity: Float = 1.4
    /// The orbs' ring spacing in orb radii, how hard the planets flatten and pull their rings.
    static let ringSpacing: Float = 1.5
    static let planetFlatten: Float = 6
    static let ringPull: Float = 12
    /// What the species' weight is multiplied by, their count, and how hard one chases.
    static let speciesScale: Float = 0.3
    static let speciesCount: Float = 3
    static let speciesChase: Float = 1
    static let speciesSelf: Float = 0.6

    /// Fills in the swarm's uniforms for a step of `dt` seconds: the panel's values times the
    /// director's frame of the part's kind, and the macro-event's shape.
    func encodeSwarm(
        _ uniforms: inout FlockUniforms, t: DirectedTuning, features: LiveFeatures, dt: Float
    ) {
        let swarm = direction?.swarm ?? self.swarm
        let macro = direction?.macro ?? macroFrame
        // The director's values, which its markers show, or with it off the panel's times the
        // swarm's frame (ADR 0259).
        func directed(_ tune: Tune, _ share: Float) -> Float {
            direction != nil ? t.float(tune) : tuning.float(tune) * share
        }
        uniforms.order = SIMD4(
            directed(.swarmJitter, swarm.noise), swarm.alignment - 1, t.float(.kickRipples),
            t.float(.rippleSpeed))
        let cellWidth = 2 * FlockSpace.gridHalfWidth / Float(Self.gridCells)
        let slimeSeconds = max(swarm.slimeSeconds, 0.05)
        uniforms.wave = SIMD4(
            directed(.excitationWaves, 1), t.float(.rippleSpeed) / cellWidth,
            directed(.slimeTrails, swarm.slime), dt > 0 ? exp(-dt / slimeSeconds) : 1)
        uniforms.waveGrid = SIMD4(Self.restSeconds, 0, 1 / slimeSeconds, 0)
        uniforms.cells = SIMD4(
            directed(.cellEscape, swarm.cells), t.float(.cellBranch),
            directed(.cellExplode, swarm.cells), Self.escapeDensity)
        // The planets keep their pull and orbit in a calm haze, but flatten it into disks and
        // rings only as far as the frame needs no filling, so they never crush it onto the orbs.
        let flat = direction.map { max(1 - $0.ambience.fill, 0) } ?? 1
        uniforms.orbit = SIMD4(
            directed(.planetGravity, swarm.gravity), Self.ringSpacing, Self.planetFlatten * flat,
            Self.ringPull * flat)
        uniforms.species = SIMD4(
            directed(.speciesLife, 1) * Self.speciesScale, Self.speciesCount, Self.speciesChase,
            Self.speciesSelf)
        // Each species follows a band group: the lows, the mids, the highs.
        var band = SIMD4<Float>.zero
        for (index, group) in Orbs.groups.enumerated() {
            var sum: Float = 0
            for bandIndex in group { sum += features.bands[bandIndex] }
            band[index] = 1 + t.float(.speciesBands) * min(max(sum / Float(group.count), 0), 1)
        }
        uniforms.speciesBand = band
        uniforms.macro = SIMD4(
            macro.weight, Float(macro.kind.rawValue), macro.divide, macro.radius)
        uniforms.macroAt = SIMD4(macro.daughters, t.float(.speedSpread), swarm.circling, 0)
    }

    /// Steps the waves and slime and makes the species' forces, after the grid's gradient, for
    /// the effects whose weight is above 0; a failure to make a texture is logged and the
    /// effect is off for the step.
    func encodeSwarmGrids(_ uniforms: inout FlockUniforms, on commands: MTLCommandBuffer) {
        let side = Self.gridCells * Self.atlasColumns
        if uniforms.wave.x > 0 || uniforms.wave.z > 0 || uniforms.lightning.x > 0 {
            if swarmGrid.makeWaves(side: side) {
                pass("swarm", commands) { commands in
                    guard let encoder = commands.makeComputeCommandEncoder() else { return }
                    swarmGrid.encodeWaves(
                        encoder, uniforms: &uniforms, atlas: atlas,
                        setOrbs: { set, index in setOrbs(set, index: index) },
                        dispatch: { dispatchOverAtlas($0) })
                    encoder.endEncoding()
                }
            } else {
                logger.error("the GPU couldn't hold the swarm's waves and slime")
                director.note("swarm waves and slime off: the GPU couldn't hold them")
                uniforms.wave.x = 0
                uniforms.wave.z = 0
            }
        } else {
            swarmGrid.rest()
        }
        if uniforms.species.x > 0 {
            if swarmGrid.makeSpecies(side: side) {
                pass("species", commands) { commands in
                    swarmGrid.encodeSpeciesSplat(
                        commands, uniforms: &uniforms, positions: positions,
                        count: Self.splatted(particleCount, thinning: splatThinning))
                    guard let encoder = commands.makeComputeCommandEncoder() else { return }
                    swarmGrid.encodeSpeciesField(
                        encoder, uniforms: &uniforms, dispatch: { dispatchOverAtlas($0) })
                    encoder.endEncoding()
                }
            } else {
                logger.error("the GPU couldn't hold the species' forces")
                director.note("species off: the GPU couldn't hold their forces")
                uniforms.species.x = 0
            }
        }
    }
}
