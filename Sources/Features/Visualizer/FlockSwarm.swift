import Analysis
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
        _ side: Int, rows: Int = 1, usage: MTLTextureUsage
    ) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: FlockRenderer.pixelFormat, width: side, height: side * rows,
            mipmapped: false)
        descriptor.storageMode = .private
        descriptor.usage = usage
        return device.makeTexture(descriptor: descriptor)
    }

    /// Makes the textures of the waves and slime: 4 atlases of half floats.
    func makeWaves(side: Int) -> Bool {
        guard !holdsWaves else { return true }
        let usage: MTLTextureUsage = [.shaderRead, .shaderWrite]
        guard let first = texture(side, usage: usage), let second = texture(side, usage: usage),
            let slime = texture(side, usage: usage), let wave = texture(side, usage: usage)
        else { return false }
        states = [first, second]
        slimeSlope = slime
        waveSlope = wave
        isClear = true
        return true
    }

    /// Makes the species' atlas and their forces' three stacked ones.
    func makeSpecies(side: Int) -> Bool {
        guard !holdsSpecies else { return true }
        guard let atlas = texture(side, usage: [.renderTarget, .shaderRead]),
            let forces = texture(side, rows: 3, usage: [.shaderRead, .shaderWrite])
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
        encoder.setComputePipelineState(wavePipeline)
        encoder.setTexture(atlas, index: 0)
        encoder.setTexture(states[latest], index: 1)
        encoder.setTexture(states[1 - latest], index: 2)
        encoder.setTexture(slimeSlope, index: 3)
        encoder.setTexture(waveSlope, index: 4)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
        setOrbs(encoder.setBytes, 1)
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

    /// Binds what the steer pass reads as textures 3 to 6; `fallback` stands in for what isn't
    /// made, which the shader doesn't read at weight 0.
    func bind(to encoder: MTLComputeCommandEncoder, fallback: MTLTexture) {
        encoder.setTexture(holdsWaves ? states[latest] : fallback, index: 3)
        encoder.setTexture(slimeSlope ?? fallback, index: 4)
        encoder.setTexture(waveSlope ?? fallback, index: 5)
        encoder.setTexture(speciesForces ?? fallback, index: 6)
    }

    /// The last step's excitation, rest and slime texture, for the tests.
    var state: MTLTexture? { holdsWaves ? states[latest] : nil }
}

extension FlockRenderer {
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
        let ambience = direction?.ambience ?? self.ambience
        let directed = direction != nil
        let waveWeight = directed ? swarm.wave : 1
        // Species life runs only on Apple GPUs when the director drives it, until the Intel
        // hardware checkpoint; with the director off, an explicit panel value still runs.
        let speciesWeight = directed ? (device.supportsFamily(.apple1) ? swarm.species : 0) : 1
        let calmGive = directed ? max(1 - ambience.fill, 0) : 1
        let calmSlime =
            directed ? calmGive * min(ambience.formationPull, 1) * max(1 - ambience.sparse, 0) : 1
        let jitter = tuning.float(.swarmJitter)
        uniforms.order = SIMD4(
            jitter * swarm.noise, jitter * (swarm.alignment - 1), t.float(.kickRipples),
            t.float(.rippleSpeed))
        let cellWidth = 2 * Self.gridHalfWidth / Float(Self.gridCells)
        let slimeSeconds = max(swarm.slimeSeconds, 0.05)
        uniforms.wave = SIMD4(
            tuning.float(.excitationWaves) * waveWeight, t.float(.rippleSpeed) / cellWidth,
            tuning.float(.slimeTrails) * swarm.slime * calmSlime,
            dt > 0 ? exp(-dt / slimeSeconds) : 1)
        uniforms.waveGrid = SIMD4(Self.restSeconds, 0, 1 / slimeSeconds, 0)
        uniforms.cells = SIMD4(
            tuning.float(.cellEscape) * swarm.cells, t.float(.cellBranch),
            tuning.float(.cellExplode) * swarm.cells, Self.escapeDensity)
        uniforms.orbit = SIMD4(
            tuning.float(.planetGravity) * swarm.gravity * calmGive, Self.ringSpacing,
            Self.planetFlatten, Self.ringPull)
        uniforms.species = SIMD4(
            tuning.float(.speciesLife) * Self.speciesScale * speciesWeight, Self.speciesCount,
            Self.speciesChase, Self.speciesSelf)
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
        uniforms.macroAt = SIMD4(macro.daughters, t.float(.speedSpread), 0, 0)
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
