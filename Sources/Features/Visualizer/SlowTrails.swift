import Choreography
import Metal

/// Whose turn it is of the slow trails' tiles at a fast display's rate, for a big flock: every
/// other tile, as a checkerboard, is faded and added to in one frame and the rest in the next, each
/// over both frames' seconds (ADR 0564). The first turn's frame lists every tile's segments, and the
/// next adds up the rest of them. The last pass fades a tile that rests by its step.
struct TrailTurns {
    /// The longest step that takes them, between those of a 60 and a 120 Hz display.
    static let longest: Float = 1.0 / 90
    /// 1 or 2 for the half whose turn it is, 0 for all at once.
    private(set) var turn: UInt32 = 0
    /// The seconds of the frame before, in which this turn's tiles rested; 0 after a frame that
    /// took them all.
    private(set) var earlier: Float = 0
    private var last: Float = 0

    /// Moves on by a step of `seconds`, which `takes` turns or doesn't.
    mutating func step(_ seconds: Float, takes: Bool) {
        guard seconds > 0 else { return }
        let before = turn
        turn = takes && seconds < Self.longest ? (before == 1 ? 2 : 1) : 0
        earlier = turn != 0 && before != 0 ? last : 0
        last = seconds
    }
}

/// The slow trails (ADR 0248, 99i3), drawn into their own picture or the rasterizer's planes
/// and faded there; and the ceiling on white, the tails' fade and the dark trails that keep
/// them from filling the frame (ADR 0252).
extension FlockRenderer {
    /// The planes the rasterizer adds the slow trails up in: the light's three and the dark
    /// trails' darkness.
    static let trailPlanes = 4
    /// What a light of 1 is held as in the slow trails' halves: a single count of `rasterScale`
    /// stays in their full precision, and a light of 8,000 is under the largest.
    static let trailHalf: Float = 8
    /// The darkness a dark trail lays on a pixel it crosses at full weight: one crossing at
    /// full weight takes all the light out of it.
    static let darkLight: Float = 1
    /// After a change of track the trails fade within `flushFade` seconds for `flushSeconds`,
    /// so the last track's light leaves before the new one's builds.
    static let flushSeconds: Float = 2
    static let flushFade: Float = 0.3
    /// The least share of their fade time the trails keep as they stop being drawn.
    static let stoppedFade: Float = 0.1

    /// The bytes of the slow trails' picture for a scene of this size: whole tiles, of four halves
    /// a pixel.
    static func trailLength(width: Int, height: Int) -> Int {
        LineTiles.tiles(width: width, height: height) * LineTiles.tileSide * LineTiles.tileSide * 8
    }

    /// Whether `buffer` is an accumulator for `scene`; the width tells two of one length apart.
    static func fits(_ buffer: MTLBuffer, _ scene: MTLTexture) -> Bool {
        buffer.length == trailLength(width: scene.width, height: scene.height)
            && buffer.label == "\(scene.width)"
    }

    /// `seconds`, a fade time, held to `flushFade` while a change of track flushes the trails.
    func flushed(_ seconds: Float) -> Float {
        trailFlush > 0 ? min(seconds, Self.flushFade) : seconds
    }

    /// How long the slow trails take to fade now: the ambience's time, shorter as the trails
    /// fill the frame and as their light goes, and short after a change of track.
    func fadeSeconds(_ ambience: Ambience.Frame) -> Float {
        let light = max(tuning.float(.slowTrailLight), 1e-3)
        let drawn = min(max(ambience.trail / light, Self.stoppedFade), 1)
        return flushed(ambience.trailSeconds * ceilingFrame.fade * drawn)
    }

    /// How long each channel of the trails takes to fade, as a share of the fade time
    /// (ADR 0258), the slowest's 1: the panel's Trails Cool in Color, toward embers for warm
    /// music and toward blue and violet for cool.
    var trailScales: SIMD3<Float> {
        trailScales(
            amount: DirectedTuning(base: tuning, direction: direction).float(.trailCooling),
            warmth: (direction?.color ?? colors).warmth)
    }

    /// The ceiling's values for this frame, from the last count of the frame's white.
    func encodeCeiling(_ uniforms: inout FlockUniforms, dt: Float) {
        trailFlush = max(trailFlush - dt, 0)
        let ambience = direction?.ambience ?? self.ambience
        ceilingFrame = lightCeiling.step(
            dt: dt, white: whiteCount.white, trails: whiteCount.trails,
            ceiling: tuning.float(.whiteCeiling),
            tailFade: tuning.float(.tailFade) * ambience.tailFadeScale)
        lightCeiling.room.step(
            dt: dt, share: whiteCount.bright, headroom: views.mostHeadroom ?? uniforms.tone.x)
        uniforms.ceiling.x = ceilingFrame.trails
        uniforms.ceiling.y = ceilingFrame.picture
        uniforms.ceiling.w = ambience.darkShare * ceilingFrame.fullness
    }

    /// Fades the slow trails and draws the trailing share's new segments into them, while
    /// the director asks for trails or what they hold hasn't faded; `uniforms.trail.w` says
    /// whether the last pass adds them.
    func encodeSlowTrails(
        _ uniforms: inout FlockUniforms, dt: Float, on commands: MTLCommandBuffer
    ) {
        let ambience = direction?.ambience ?? self.ambience
        let share = FlockTracerShaders.slowTrailShare(
            ambience.trailShare, tracers: uniforms.tracers.x)
        let trailing = Int(share * Float(particleCount))
        let draws = ambience.trail > 0 && trailing > 0
        if dt > 0 { sinceTrail = draws ? 0 : sinceTrail + dt }
        // Past ten fade times, of the channel that fades last, a trail holds under a
        // twenty-thousandth of its light.
        let lit = sinceTrail < 10 * fadeSeconds(ambience) * trailScales.max()
        uniforms.trail.w = lit && !slowTrailsClear || draws ? 1 : 0
        guard uniforms.trail.w > 0, let scene else {
            slowTrailsClear = true
            makeTrailRoom(uniforms)
            return
        }
        if canRaster(uniforms) {
            if encodeTrailRaster(
                &uniforms, scene: scene, ambience: ambience, dt: dt, draws: draws,
                trailing: trailing, on: commands)
            {
                return
            }
        }
        trailRaster = nil
        settleCarried(on: commands)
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
        pass("slow trails", commands) { commands in
            encodeSlowTrails(
                on: commands, ambience: ambience, uniforms: &uniforms, dt: dt, draws: draws,
                trailing: trailing)
        }
    }

    /// Makes the trails' accumulator before a song asks for it, once the scene has kept its size
    /// for `trailRoomFrames`: made on a trail's first frame, 60 MB at 3456 by 2234, it took that
    /// frame from 6 to 16 ms on an M1 Max (ADR 0623).
    private func makeTrailRoom(_ uniforms: FlockUniforms) {
        sinceScene = min(sinceScene + 1, Self.trailRoomFrames + 1)
        guard sinceScene == Self.trailRoomFrames, let scene, canRaster(uniforms) else { return }
        if let trailRaster, Self.fits(trailRaster, scene) { return }
        trailRaster = zeroed(Self.trailLength(width: scene.width, height: scene.height))
    }
    private static let trailRoomFrames = 30

    /// The slow trails drawn by the rasterizer into their own accumulator, which the last
    /// pass fades by `uniforms.fadeKeep` (ADR 0251, ADR 0258). False when the GPU couldn't make
    /// what it needs, when the trails are drawn as lines instead.
    private func encodeTrailRaster(
        _ uniforms: inout FlockUniforms, scene: MTLTexture, ambience: Ambience.Frame, dt: Float,
        draws: Bool, trailing: Int, on commands: MTLCommandBuffer
    ) -> Bool {
        slowTrails = nil
        if let trailRaster, Self.fits(trailRaster, scene) {
            if slowTrailsClear { clear(trailRaster) }
        } else {
            trailRaster = zeroed(Self.trailLength(width: scene.width, height: scene.height))
        }
        slowTrailsClear = false
        guard let trailRaster, let trailTiles else { return false }
        // A step of zero neither fades the trails nor adds to them.
        guard dt > 0 else {
            uniforms.raster.w = 1
            return true
        }
        let count = draws ? min(trailing, particleCount) : 0
        let range = SIMD2<UInt32>(
            UInt32(min(Int(ambience.trailStart * Float(particleCount)), particleCount - 1)),
            UInt32(count))
        let turn = trailTiles.skipsBare ? trailTurns.turn : 0
        let earlier = turn != 0 ? trailTurns.earlier : 0
        uniforms.fadeKeep = TrailCooling.keeps(
            dt: dt, seconds: fadeSeconds(ambience), scales: trailScales)
        var trailUniforms = uniforms
        trailUniforms.fadeKeep = TrailCooling.keeps(
            dt: dt + earlier, seconds: fadeSeconds(ambience), scales: trailScales)
        (trailUniforms.motion.x, trailUniforms.dense.z) = (dt + earlier, earlier)
        let encoded = trailTiles.encode(
            on: commands, uniforms: &trailUniforms,
            particles: (positions, velocities, previous, lights), slots: slots,
            identities: identities,
            count: count > 0 ? particleCount : 0, width: scene.width, height: scene.height,
            range: range, trails: trailRaster, turn: turn, carry: carried.drawn(),
            stages: tileStages("slow trails", commands))
        // A trail the tiles couldn't add to would freeze, stale, in the last pass.
        if encoded { uniforms.raster.w = trailTiles.skipsBare ? 2 + Float(turn) : 1 }
        return encoded
    }

    private func encodeSlowTrails(
        on commands: MTLCommandBuffer, ambience: Ambience.Frame, uniforms: inout FlockUniforms,
        dt: Float, draws: Bool, trailing: Int
    ) {
        if draws && dt > 0 { encodeSlots(on: commands) }
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: trailPass) else { return }
        if dt > 0 {
            let keep = TrailCooling.keeps(
                dt: dt, seconds: fadeSeconds(ambience), scales: trailScales)
            encoder.setRenderPipelineState(fadePipeline)
            encoder.setBlendColor(red: keep.x, green: keep.y, blue: keep.z, alpha: keep.w)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        }
        if draws && dt > 0 {
            encoder.setRenderPipelineState(trailPipeline)
            encoder.setVertexBuffer(positions, offset: 0, index: 0)
            encoder.setVertexBuffer(velocities, offset: 0, index: 1)
            encoder.setVertexBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            encoder.setVertexBuffer(previous, offset: 0, index: 4)
            encoder.setVertexBuffer(lights, offset: 0, index: 5)
            encoder.setVertexBuffer(slots, offset: 0, index: ParticleSort.slotsIndex)
            // The trailing share is a run of the particles from a start that slides, so which
            // ones trail changes over minutes; their identities' order is the seed's, which is random.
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
}
