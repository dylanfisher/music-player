import Accelerate
import Analysis
import Choreography
import Log
import Metal
import simd

private let logger = moduleLogger()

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
    static let sphereRadius = FlockSpace.sphereRadius
    static let pixelFormat = MTLPixelFormat.rgba16Float
    /// The count at which a particle's light was tuned; more particles each give less.
    static let referenceParticles: Float = 1_000_000
    /// The most particles splatted into the grid; past it a stride picks a sample that stands
    /// for all (ADR 0247). A million drew the same picture for 0.46 ms more a frame (ADR 0610).
    static let largestSplat = 250_000

    /// Every how many particles one is splatted, for `count` drawn, the sample thinned
    /// `thinning` times more for the frames' time (ADR 0252).
    static func splatStride(_ count: Int, thinning: Int = 1) -> Int {
        (count + largestSplat - 1) / largestSplat * max(thinning, 1)
    }

    /// How many particles the splat draws: those at whole strides under `count`.
    static func splatted(_ count: Int, thinning: Int = 1) -> Int {
        let stride = splatStride(count, thinning: thinning)
        return (count + stride - 1) / stride
    }

    /// The light per particle is set for a million on 2560 by 1440; fewer particles or more
    /// pixels make each brighter, so the light stays the same at any count.
    static let referencePixels: Float = 2560 * 1440
    /// How far, in orb radii, the last pass draws an orb and its burst: past it all
    /// of them are below a hundredth of the dimmest light a particle adds.
    static let orbDrawnRadii: Float = 16

    /// The sprites' radius: in Sprites mode they ease from `width` to the takeover's
    /// `takeoverWidth` by `takeover`, as the lines hand over to its sprites in the others.
    static func spriteRadius(
        width: Float, takeoverWidth: Float, takeover: Float, sprites: Bool
    ) -> Float {
        sprites ? width + (takeoverWidth - width) * takeover : takeoverWidth
    }

    /// The grid's cells whose centers lie inside the sphere, as `countOccupied` finds them.
    static let sphereCellCount: Int = {
        let cells = gridCells
        var inside = 0
        for x in 0..<cells {
            for y in 0..<cells {
                for z in 0..<cells {
                    let cell = SIMD3(Float(x), Float(y), Float(z))
                    let center = ((cell + 0.5) / Float(cells) * 2 - 1) * FlockSpace.gridHalfWidth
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
    /// The particles' sort by cell (ADR 0251), and where each identity lies, for the draws.
    private(set) var sorter: ParticleSort
    var slots: MTLBuffer { sorter.slots }
    /// Encodes `slots` written again if the splat gathered since, before a draw reads them.
    func encodeSlots(on commands: MTLCommandBuffer) { sorter.encodeSlots(on: commands) }
    var identities: MTLBuffer { sorter.identities }
    /// Whether the particles lie out of identity order, for a test.
    var particlesSorted: Bool { sorter.sorted }
    /// Every how many steps the particles are sorted (`sortEvery`); 0 for never, for a test.
    var sortSteps = ParticleSort.steps
    /// Sorts a big flock all at once too, for the tests and the perf lane to hold the two apart.
    var sortsWhole = false
    var sinceSort = 0
    /// The density grid's shift in cells (`FlockUniforms.gridShift`); a redraw keeps it.
    private(set) var gridShift = SIMD4<Float>.zero
    /// Set when the count drawn changed while sorted, to put the drawn ones first again.
    private(set) var sortDue = false
    /// Set when this step's splat moves the particles to the places the step before ranked,
    /// with whether their previous positions move too.
    private var scattersInSplat: Bool?
    let queue: MTLCommandQueue
    /// The splat of the particles into the atlas, in compute.
    let splat: GridSplat
    private var gradientPipeline: MTLComputePipelineState { pipelines.gradientPipeline }
    private(set) var pipelines: FlockPipelines
    var canvas = CanvasState()
    private let seedPipeline: MTLComputePipelineState
    private let drawPipeline: MTLRenderPipelineState
    private let spritePipeline: MTLRenderPipelineState
    let fadePipeline: MTLRenderPipelineState
    let trailPipeline: MTLRenderPipelineState
    let tonePipeline: MTLRenderPipelineState
    var countPipeline: MTLComputePipelineState { pipelines.countPipeline }
    /// The lines drawn tile by tile in compute (ADR 0251).
    private(set) var lineTiles: LineTiles?
    private(set) var trailTiles: LineTiles?
    /// Whether the lines may be drawn in compute: on an Apple GPU whose tiles could be made,
    /// or the tests' say.
    var rasterizes: Bool
    /// Why the tiles weren't made or were given up, nil while they're in use or the GPU isn't
    /// an Apple one.
    private(set) var tileProblem: String?
    /// Why the lines are drawn as lines on a GPU that draws tiles, for the stats line.
    var tileNote: String? { tileProblem ?? lineTiles?.problem ?? trailTiles?.problem }
    /// The slow trails' accumulator while the rasterizer draws them, in place of `slowTrails`.
    var trailRaster: MTLBuffer? {
        didSet { trailRaster?.label = scene.map { "\($0.width)" } }
    }
    let occupancyCount: OccupancyCount
    /// The frame's share near white and lit by the slow trails, and the ceiling it sets
    /// (ADR 0252).
    let whiteCount: WhiteCount
    var lightCeiling = LightCeiling()
    var ceilingFrame = LightCeiling.Frame()
    var trailTurns = TrailTurns()
    var lineTurns = LineTurns()
    /// Seconds left of the quick fade a change of track gives the trails.
    var trailFlush: Float = 0
    /// When the GPU last counted the occupancy, in `seconds`.
    private var countedAt = -Float.infinity
    /// When it last counted the drawn light, which no figure needs at a fast display's rate.
    private var whitesAt = -Float.infinity
    /// The uniforms of the last step, which `readOccupancy` counts with.
    private(set) var lastStep: FlockUniforms? { didSet { splat.finite.steps.keep(self) } }
    let atlas: MTLTexture
    /// The swarm's waves, slime and species (ADR 0259), made when first wanted.
    let swarmGrid: SwarmGrid
    let largerWorld: LargerWorldGrid  // Past the old edge (ADR 0573).
    private(set) var packed: MTLBuffer  // `PackedFlock`'s list
    var carried = CarriedFlock()
    var directorSeconds = 0.0  // The last frame's director's CPU time, for the journal.
    /// `atlas` as a 3D texture, which the steer pass reads with a cell's slices close in
    /// memory, where the atlas lays them a tile apart.
    let grid: MTLTexture
    /// The density gradient at each cell, a 3D texture as `grid` is.
    let field: MTLTexture
    /// The curl of the flock's mean velocity, a 3D texture as `grid` is, for its self-stir.
    private let curl: MTLTexture
    let cellForces: CellForces
    var scene: MTLTexture?
    /// The last target drawn into, whose shape a step that draws nothing keeps.
    var drawnSize = (width: 1920, height: 1080)
    var views = Views()
    private let scenePass = MTLRenderPassDescriptor()
    let tonePass = MTLRenderPassDescriptor()
    var orbs = Orbs()
    /// Particle lightning propagating through the grid on a drop or big accent (ADR 0266).
    var lightning = ChainLightning(seed: 1)
    var lastLightningSeeks = 0
    var schemeShow = ColorSchemeShow()
    /// The shocks, bursts and comets hitting the flock; the window's keys and the director
    /// start them (ADR 0246).
    var events = FlockEvents()
    /// Moves the values around the panel's and starts events while `.director` is on
    /// (ADR 0246).
    var director = Director()
    /// The shape library's turning for the panel's fixed formation, with the director off.
    var restingShapes = ShapeDrive()
    /// The last frame's camera side of the formations' axis, for the tunnel's scroll.
    var cameraAlong: Float = 1
    /// The last frame's camera's right, which the orbs lean along toward the pan (ADR 0320).
    var cameraRight = SIMD3<Float>(1, 0, 0)
    var wasDirected = false
    /// The track the director last heard of, and the seed it came with, nil before one.
    var track: VisualizedTrack?
    var trackSeed: UInt32?
    /// The song's map of the track, once the app hands it over, and the seconds into the track
    /// played now, which the director plans from (ADR 0249).
    var songMap: SongMap?
    var songPosition: SongPosition?
    /// What the director gave the last frame, nil with it off.
    var direction: Direction?
    /// The camera the last frame was drawn from, for a snapshot (ADR 0377).
    var pose: CameraRig.Pose?
    /// A second target the frame's tone pass also draws into, at another headroom: a clip's
    /// HDR picture of the frame its SDR one shows (ADR 0273). Nil for none.
    var secondTone: (target: MTLTexture, headroom: Float)?
    /// What the brightness is multiplied by for the occupancy, eased.
    var occupancyLight: Float = 1
    /// What the shaders read of `events`, kept so a frame doesn't allocate them.
    private(set) var shocks = [Shock](repeating: .none, count: FlockEvents.shockCount)
    private(set) var comets = [Comet](repeating: .none, count: FlockEvents.cometCount)
    /// The weight of the frames the scene's running average holds; 0 for a scene with none.
    var trailWeight: Float = 0
    /// Whether the last frame drew the HDR accents (`FlockAccentPipelines.Built.fade`).
    var drewAccents = false
    /// The slow trails' own picture (ADR 0248, 99i3), the size of the scene; whether it must
    /// start clear; and the seconds since a particle last left a trail in it, after which
    /// it's dark and is neither drawn nor added.
    var slowTrails: MTLTexture?
    var slowTrailsTexture: MTLTexture? { slowTrails }
    /// The slow trails' accumulator while the rasterizer draws them, for the tests.
    var slowTrailsRaster: MTLBuffer? { trailRaster }
    /// The fixed point the rasterizer adds light in (ADR 0251): 1/65536 of a unit, so the
    /// faintest particle at 5 million on a small window keeps two significant digits, and a
    /// pixel holds 65,536, past the last pass's clamp.
    static let rasterScale: Float = 65536
    /// The speed, in pixels a second, under which a streak is drawn as a particle at rest is:
    /// one pixel at its whole light; a pixel and a half a frame at 60 fps, as the slowest
    /// particles move on a 5K or 6K screen. It eases to the line over as much again
    /// (ADR 0251). It is a speed, not a length, so the frame rate doesn't move it.
    static let stillSpeed: Float = 90
    /// The speed past which a slow trail lies thinner, in frame heights a second: a pixel a
    /// frame at 60 frames a second on 1080 rows (ADR 0251).
    static let trailReach: Float = 60.0 / 1080
    var slowTrailsClear = true
    var sinceTrail = Float.infinity
    let trailPass = MTLRenderPassDescriptor()
    /// Seconds simulated, which move the flow field.
    private(set) var seconds: Float = 0
    /// The orbs' clock, which runs at the path speed; the hue's phase in turns of its swing;
    /// the camera's angle. Each is kept apart so a change of its rate doesn't make it jump.
    var orbSeconds: Float = 0
    /// The last step that moved the flock, which a velocity streak spans.
    var streakSeconds: Float = 1.0 / 60
    var kickPush = KickPush()
    var thrownBody = ThrownBody()
    var snareThrow = SnareThrow()
    /// The body's surfaces the focal shell's band is drawn on, eased (ADR 0417).
    var focalBody: SIMD3<Float>?
    var pulseBreath = PulseBreath()
    var hatSparkle = HatSparkle()
    var swimShoot = SwimShoot()
    /// The drops' releases started, and whether one runs (ADR 0387).
    var releases: (count: UInt32, running: Bool) = (0, false)
    var huePhase: Float = 0
    /// The camera's one rig, which owns the orbit (ADR 0315).
    var rig = CameraRig()
    var formEased = FormationMeasures.Eased()
    var formVariety = FormVariety()
    var afterSteer = AfterSteer.Pick(), localTime = LocalTime(), freezeGrid = FreezeGrid()
    var speedTrails = SpeedTrailMemory()
    var dropActView = DropActView(), leadPartView = LeadPartView(), slamView = SlamView(),
        stagedView = StagedView(), cutView = CutView()
    /// Whether a step steers a part of the flock (`HalfSteer`), and which.
    var halfSteer = HalfSteer()
    /// The slow forces and trails, and the camera's cut, with the director off: none, unless a
    /// test sets them.
    var ambience = Ambience.Frame()
    /// The key, timbre and layers' color with the director off (ADR 0258): none, unless a test
    /// sets it.
    var colors = Colorist.Frame.neutral
    /// The intensity's whiteness with the director off: none, unless a test sets it.
    var whiteness: Float = 0
    /// The swarm's physics by the part's kind and a macro-event's shape with the director off
    /// (ADR 0259): the transition's, and none, unless a test sets them.
    var swarm = SwarmPhysics.Frame.neutral
    var macroFrame = MacroEvents.Frame.none
    var cut = CameraCuts.Frame()
    /// Replaces the camera's distance, so a test can put the eye where the tuning's range never
    /// does, past an orb.
    var eyeDistance: Float?
    /// A pose the camera is held at in place of the rig's, so a corpus render of a snapshot
    /// draws the owner's framing (ADR 0408); nil, the rig's. Its matrix is made again at the
    /// frame's aspect, and a frame whose held camera differs from the last frame's cuts.
    var pinnedPose: CameraRig.Pose?
    /// Changes what the director directed each step, so a snapshot's render can hold some of
    /// its values at the owner's (ADR 0410); nil, as in the app, changes nothing.
    var directing: ((inout Direction) -> Void)?
    /// The nearest the camera comes to the flock, by its reach as last counted.
    var cameraFloor = CameraFloor()
    /// The form's body as drawn, eased to the director's (`FormBody.Follow`).
    var body = FormBody.Follow()
    /// The values the next frame uses (ADR 0245), and the director's base.
    var tuning = TuningValues() { didSet { pipelines.optional.holdOff(&tuning) } }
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

    /// Takes `pipelines`, as the window does, or `FlockPipelines.forDevice`'s (tests and tools),
    /// and seeds `particleCount` particles, the same ones every time.
    init(device: MTLDevice, particleCount: Int, pipelines: FlockPipelines? = nil) throws {
        self.device = device
        capacity = particleCount
        self.particleCount = particleCount
        let pipelines = try pipelines ?? FlockPipelines.forDevice(device)
        tileProblem = pipelines.tileProblem
        guard let queue = device.makeCommandQueue() else {
            throw VisualizerError(description: "The GPU has no command queue.")
        }
        self.queue = queue
        (positions, velocities, previous, lights) = try Self.particleBuffers(device, particleCount)
        sorter = try ParticleSort(
            device: device, pipelines: pipelines.sort, capacity: particleCount)
        splat = try GridSplat(device: device, pipelines: pipelines.splat)
        drawPipeline = pipelines.drawPipeline
        spritePipeline = pipelines.spritePipeline
        fadePipeline = pipelines.fadePipeline
        trailPipeline = pipelines.trailPipeline
        tonePipeline = pipelines.tonePipeline
        self.pipelines = pipelines
        rasterizes = false
        if let particleTiles = pipelines.particleTiles, let trailTiles = pipelines.trailTiles {
            do {
                lineTiles = try LineTiles(
                    device: device, pipelines: particleTiles, particles: particleCount,
                    kind: .particles)
                self.trailTiles = try LineTiles(
                    device: device, pipelines: trailTiles, particles: particleCount, kind: .trails)
                rasterizes = true
            } catch {
                lineTiles = nil
                self.trailTiles = nil
                tileProblem = FlockPipelines.logTileFailure(error)
            }
        }
        occupancyCount = try OccupancyCount(device: device, sphereCells: Self.sphereCellCount)
        whiteCount = try WhiteCount(device: device)
        swarmGrid = try SwarmGrid(device: device, pipelines: pipelines.optional)
        largerWorld = LargerWorldGrid(device: device)
        packed = try PackedFlock.buffer(device, capacity: particleCount)
        let side = Self.gridCells * Self.atlasColumns
        let atlasDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.pixelFormat, width: side, height: side, mipmapped: false)
        atlasDescriptor.storageMode = .private
        atlasDescriptor.usage = [.shaderRead, .shaderWrite]
        guard let atlas = device.makeTexture(descriptor: atlasDescriptor) else {
            throw VisualizerError(description: "The GPU couldn't hold the flock's grid.")
        }
        guard let grid = Self.gridTexture(device), let field = Self.gridTexture(device),
            let curl = Self.gridTexture(device)
        else {
            throw VisualizerError(description: "The GPU couldn't hold the flock's grid.")
        }
        self.atlas = atlas
        self.grid = grid
        self.field = field
        self.curl = curl
        cellForces = try CellForces(device)
        scenePass.colorAttachments[0].loadAction = .clear
        scenePass.colorAttachments[0].clearColor = MTLClearColor(
            red: 0, green: 0, blue: 0, alpha: 0)
        scenePass.colorAttachments[0].storeAction = .store
        tonePass.colorAttachments[0].clearColor = MTLClearColor(
            red: 0, green: 0, blue: 0, alpha: 1)
        tonePass.colorAttachments[0].storeAction = .store
        seedPipeline = pipelines.seedPipeline
        pipelines.optional.holdOff(&tuning)
        try seed()
    }

    /// The shaders' function `name`, or why there's none.
    static func function(_ name: String, in library: MTLLibrary) throws -> MTLFunction {
        guard let made = library.makeFunction(name: name) else {
            throw VisualizerError(description: "The visualizer's shaders have no \(name).")
        }
        return made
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
        encoder.setBuffer(slots, offset: 0, index: ParticleSort.slotsIndex)
        encoder.setBuffer(identities, offset: 0, index: ParticleSort.identitiesIndex)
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
        let kept = (
            positions, velocities, previous, lights, capacity, particleCount, trailWeight, sorter,
            packed
        )
        do {
            (positions, velocities, previous, lights) = try Self.particleBuffers(device, count)
            sorter = try sorter.remade(capacity: count)
            packed = try PackedFlock.buffer(device, capacity: count)
            (sinceSort, sortDue, carried) = (0, false, CarriedFlock(isOff: carried.isOff))
            (capacity, particleCount) = (count, count)
            trailWeight = 0
            try seed()
            try lineTiles?.rebuild(particles: count)
            try trailTiles?.rebuild(particles: count)
            // The slow trails' lines were the old particles'.
            slowTrailsClear = true
            sinceTrail = .infinity
            swarmGrid.rest()
            largerWorld.rest()
        } catch {
            // A failed rebuild leaves the particles it had, so the caller's count still fits.
            (
                positions, velocities, previous, lights, capacity, particleCount, trailWeight,
                sorter, packed
            ) = kept
            do {
                try lineTiles?.rebuild(particles: capacity)
                try trailTiles?.rebuild(particles: capacity)
            } catch {
                giveUpTiles("the line tiles couldn't hold \(capacity) particles: \(error)")
            }
            throw error
        }
    }

    func makeCommandBuffer() -> MTLCommandBuffer? { queue.makeCommandBuffer() }

    /// Steps with `pipelines`' kernels from now on; the draws keep the ones they were made with.
    func use(_ pipelines: FlockPipelines) {
        self.pipelines = pipelines
        swarmGrid.use(pipelines.optional)
        splat.use(pipelines.splat)
        afterSteer = AfterSteer.Pick(isOff: afterSteer.isOff)
    }

    /// Draws the lines as lines from now on, logs `why`, and says so in the stats line.
    func giveUpTiles(_ why: String) {
        logger.error("\(why, privacy: .public)")
        rasterizes = false
        lineTiles = nil
        trailTiles = nil
        tileProblem = "line tiles given up: lines drawn singly"
    }

    /// Gives the particles' tile list room for `entries` only, to try a frame that overflows it.
    func limitTileList(entries: Int) throws {
        try lineTiles?.resizeList(entries: entries)
    }

    /// Makes the particles' tile list's growth fail, for a test.
    var tileListFailsToGrow: Bool {
        get { lineTiles?.failsToGrow ?? false }
        set { lineTiles?.failsToGrow = newValue }
    }

    /// The entries the particles' tile list holds, and how many the last finished frame wanted.
    var tileListEntries: Int { lineTiles?.capacity ?? 0 }
    var tileListListed: Int { lineTiles?.lastListed ?? 0 }

    /// Draws only the first `count` particles from now on, at most `capacity`: fewer while frames
    /// run late, all of them again once halving is off. The rest stay where they are.
    func draw(count: Int) {
        precondition(count > 0 && count <= capacity, "\(count) particles of \(capacity)")
        let cut = count < particleCount
        if count != particleCount && sorter.sorted { sortDue = true }
        particleCount = count
        director.note(
            cut
                ? "particles cut to \(count.formatted()) for late frames"
                : "particles back to \(count.formatted())")
    }

    /// An event fired from the window's keys, noted in the director's log.
    enum HandEvent: String {
        case shock, burst, comet, detonation, slam, collision, snap, flyby
    }

    func fire(_ event: HandEvent) {
        switch event {
        case .shock: events.startShock(at: orbs.orbs[0].position, size: 1)
        case .burst: events.startBurst(size: 1)
        case .comet: events.startComet(size: 1)
        case .detonation: director.detonation.fire()
        case .slam: director.impacts.fire()
        case .collision: director.impacts.fire(.collision)
        case .snap: director.impacts.fire(.snap)
        case .flyby: director.impacts.fire(.flyby)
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
        restingShapes.startTrack(seed: seed)
        songMap = nil
        trailFlush = Self.flushSeconds
        lightning = ChainLightning(seed: seed)
        swarmGrid.rest()
        orbs.resetRipples()
        director.startTrack(track, seed: seed)
    }

    /// The track playing started again, as another item: the director starts the track over
    /// with the map it has.
    func restartTrack() {
        guard let trackSeed else { return }
        lightning = ChainLightning(seed: trackSeed)
        swarmGrid.rest()
        orbs.resetRipples()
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

    /// The song's map of the track playing, once it has its sound layers.
    func useLayers(_ map: SongMap) {
        songMap = map
        director.useLayers(map)
    }

    /// N in the window: the director's next look.
    func nextLook() {
        director.nextLook(base: tuning)
    }

    /// Draws the flock as it stands with `uniforms`, for a `width` by `height` target, all but the
    /// last pass, from the `stepped` ones; `counts` whether its light is counted (`WhiteCount`).
    func encodePicture(
        _ uniforms: FlockUniforms, stepped: FlockUniforms, width: Int, height: Int, dt: Float,
        counts: Bool, on commands: MTLCommandBuffer
    ) -> Tone? {
        var uniforms = uniforms
        let scale = sceneScale(width: width, height: height)
        guard
            let scene = sceneTexture(
                width: max(Int((Float(width) * scale).rounded()), 1),
                height: max(Int((Float(height) * scale).rounded()), 1))
        else { return nil }
        // The scene is a running average of the frames, so a particle leaves a trail that
        // fades over `trailSeconds`: what it holds is scaled down and the new frame added at
        // the weight that keeps the average's light the same, all of it for the first frame.
        // A step of zero draws the same flock again, and adding it to the average would only
        // grow the average's weight, so it starts the average over with this one frame.
        let carry = carryInTiles(uniforms, on: commands)
        let keep =
            tuning.isOn(.trails) && dt > 0
            ? exp(-dt / flushed(tuning.float(.trailSeconds))) : 0
        let held = trailWeight * keep
        trailWeight = held + 1
        uniforms.look.x /= trailWeight
        let takeover = uniforms.axis.w
        let sprites = tuning.choice(.streaks, as: StreakMode.self) == .sprites
        // Partition the particles, by their randomly ordered identities, between sprites and
        // lines during a takeover morph so the frame draws `particleCount` primitives total
        // instead of twice that. The tiles take every particle and skip the sprites'.
        let spriteCount =
            sprites
            ? particleCount : Int((min(max(takeover, 0), 1) * Float(particleCount)).rounded())
        let lineCount = particleCount - spriteCount
        let lines = lineCount > 0
        let spriteRadius = Self.spriteRadius(
            width: uniforms.draw.y, takeoverWidth: tuning.float(.takeoverSprites),
            takeover: takeover, sprites: sprites)
        // The tiles draw the sprites too, as capsules: drawn in the identities' order, which
        // the sort scatters over the screen, 2M of them took the hardware 13 to 15 ms a frame
        // (ADR 0251).
        var tiled: MTLTexture?
        let accented = accentPipelines(uniforms)
        let fadePass = accented.flatMap { drewAccents ? nil : $0.fade } ?? fadePipeline
        drewAccents = accented != nil
        if lines || spriteCount > 0, let lineTiles, canRaster(uniforms), !tuning.isOn(.trails) {
            tiled = encodeLines(
                uniforms, into: lineTiles, scene: scene,
                range: SIMD2(UInt32(spriteCount), spriteRadius.bitPattern),
                accented: accented?.tiles, carry: carry, half: dt > 0 ? lineTurns.turn : 0,
                on: commands)
        }
        if tiled == nil { settleCarried(on: commands) }
        encodeSlowTrails(&uniforms, dt: dt, on: commands)
        let drawsScene = held > 0 || tiled == nil && (spriteCount > 0 || lines)
        uniforms.raster.x = tiled == nil ? 0 : lineTiles?.isHalf == true ? 2 : 1
        uniforms.raster.y = drawsScene ? 1 : 0
        scenePass.colorAttachments[0].texture = scene
        scenePass.colorAttachments[0].loadAction = held > 0 ? .load : .clear
        if drawsScene {
            pass("sprites", commands) { commands in
                encodeSlots(on: commands)
                guard let encoder = commands.makeRenderCommandEncoder(descriptor: scenePass) else {
                    return
                }
                if held > 0 {
                    let fade = held / trailWeight
                    encoder.setRenderPipelineState(fadePass)
                    encoder.setBlendColor(red: fade, green: fade, blue: fade, alpha: fade)
                    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                }
                encoder.setVertexBuffer(positions, offset: 0, index: 0)
                encoder.setVertexBuffer(velocities, offset: 0, index: 1)
                encoder.setVertexBuffer(previous, offset: 0, index: 4)
                encoder.setVertexBuffer(lights, offset: 0, index: 5)
                encoder.setVertexBuffer(slots, offset: 0, index: ParticleSort.slotsIndex)
                if spriteCount > 0 && tiled == nil {
                    var spriteUniforms = uniforms
                    spriteUniforms.draw.y = spriteRadius
                    encoder.setRenderPipelineState(accented?.sprite ?? spritePipeline)
                    encoder.setVertexBytes(
                        &spriteUniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
                    encoder.drawPrimitives(
                        type: .triangleStrip, vertexStart: 0, vertexCount: 4,
                        instanceCount: spriteCount)
                }
                if lines && tiled == nil {
                    var lineUniforms = uniforms
                    encoder.setRenderPipelineState(accented?.draw ?? drawPipeline)
                    encoder.setVertexBytes(
                        &lineUniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
                    encoder.drawPrimitives(
                        type: .line, vertexStart: 2 * spriteCount, vertexCount: 2 * lineCount)
                }
                encoder.endEncoding()
            }
        }
        pass("whites", commands) { commands in
            guard counts, !(dt > 0) || seconds - whitesAt >= WhiteCount.between else { return }
            whitesAt = seconds
            encodeWhites(
                uniforms, scene: scene, tiled: tiled, accented: accented,
                size: (width, height), on: commands)
        }
        return Tone(
            uniforms: uniforms, stepped: stepped, scene: scene, tiled: tiled, accented: accented)
    }

    /// Steps the flock without drawing it. The scene's trail no longer matches the flock, so
    /// the next frame starts a new one.
    func encodeStep(features: LiveFeatures, dt: Float, on commands: MTLCommandBuffer) {
        // The last target's size, so the camera, and the lit share it sees, keep its shape.
        var uniforms = makeUniforms(
            features, dt: dt, headroom: 1, width: drawnSize.width, height: drawnSize.height)
        encodeStep(&uniforms, on: commands)
        settleCarried(on: commands)
        trailWeight = 0
        slowTrailsClear = true
    }

    /// Splats the particles into the grid, takes its gradient, then steers each particle by
    /// them and the orbs.
    func encodeStep(_ uniforms: inout FlockUniforms, on commands: MTLCommandBuffer) {
        if carried.waits || !(uniforms.motion.x > 0) { settleCarried(on: commands) }
        encodeOrder(movesPrevious: !(uniforms.motion.x > 0), on: commands)
        if uniforms.motion.x > 0 {
            let parts = halfSteer.parts(particles: uniforms.grid.w, seconds: uniforms.motion.x)
            gridShift = GridSplat.shifted(gridShift, parts: parts)
        }
        trailTurns.step(uniforms.motion.x, takes: particleCount >= halfSteer.least)
        uniforms.gridShift = gridShift
        encodeField(&uniforms, on: commands)
        encodeSteer(&uniforms, on: commands)
        encodeRanks(on: commands)
    }

    /// Ranks the particles for the sort the next step makes, where this step left them, so no
    /// one frame takes the whole sort and the next step's scatter finds them where they were
    /// ranked.
    private func encodeRanks(on commands: MTLCommandBuffer) {
        if sortsInSlices { return encodeSliceRanks(on: commands) }
        guard sortSteps > 1, !sortDue, sinceSort == sortEvery - 1 else { return }
        pass(ParticleSort.rankPass, commands) { commands in
            _ = sorter.encodeRanks(
                (positions, velocities, previous, lights), drawn: particleCount, on: commands)
        }
    }

    /// Sorts the particles by cell every `sortEvery` steps, from the ranks the step before made
    /// (`encodeRanks`), in the splat, which moves each as it reads it, and at once after a
    /// change of the count drawn; with the sort off, such a change puts them back in identity
    /// order. A step that moves the flock writes every
    /// drawn particle's previous position anew, so the sort needn't move them.
    private func encodeOrder(movesPrevious: Bool, on commands: MTLCommandBuffer) {
        sinceSort += 1
        if sortsInSlices { return encodeSlice(rests: movesPrevious, on: commands) }
        let sorts = sortSteps > 0 && (sortDue || sinceSort >= sortEvery)
        guard sorts || sortDue else { return }
        reorderLines(on: commands)
        defer {
            sinceSort = 0
            sortDue = false
        }
        if sorts && sorter.ranked == particleCount && !sortDue {
            scattersInSplat = movesPrevious
            return
        }
        let particles = (positions, velocities, previous, lights)
        pass(ParticleSort.sortPass, commands) { commands in
            let made =
                !sorts
                ? sorter.encodeRestore(particles, on: commands)
                : sorter.encodeSort(
                    particles, drawn: particleCount, previous: movesPrevious, on: commands)
            if let made { (positions, velocities, previous, lights) = made }
        }
    }

    /// Puts the particles back in identity order, waited for, for a test to read or write.
    func restoreOrder() throws {
        guard sorter.sorted else { return }
        guard let commands = queue.makeCommandBuffer(),
            let made = sorter.encodeRestore(
                (positions, velocities, previous, lights), on: commands)
        else { throw VisualizerError(description: "The GPU couldn't order the particles.") }
        (positions, velocities, previous, lights) = made
        commands.commit()
        commands.waitUntilCompleted()
        try Self.check(commands.status, commands.error, doing: "order the particles")
    }

    private func encodeField(_ uniforms: inout FlockUniforms, on commands: MTLCommandBuffer) {
        // With the species on, the same pass adds their weights into their own atlas.
        let kinds =
            uniforms.species.x > 0
            && swarmGrid.makeSpecies(side: Self.gridCells * Self.atlasColumns)
        pass("splat", commands) { commands in
            let particles = (positions, velocities, previous, lights)
            let scatters = scattersInSplat
            let writesSlots = drawsBySlot(uniforms)
            let encoded = splat.encode(
                positions: positions, velocities: velocities, identities: identities,
                drawn: particleCount, moved: scatters == nil ? nil : capacity,
                sample: carried.sample(
                    stride: max(Int(uniforms.tone.w), 1), of: particleCount),
                uniforms: &uniforms, atlas: atlas, species: kinds ? swarmGrid.speciesAtlas : nil,
                sort: { [sorter] encoder in
                    sorter.bindSplat(
                        encoder, particles, scatters: scatters != nil,
                        previous: scatters ?? false, slots: writesSlots)
                }, on: commands)
            if scatters != nil && encoded {
                (positions, velocities, previous, lights) = sorter.scattered(
                    particles, slots: writesSlots)
            }
            scattersInSplat = nil
        }
        pass("gradient", commands) { commands in
            guard let encoder = commands.makeComputeCommandEncoder() else { return }
            encoder.setComputePipelineState(gradientPipeline)
            encoder.setTexture(atlas, index: 0)
            encoder.setTexture(field, index: 1)
            encoder.setTexture(curl, index: 2)
            encoder.setTexture(grid, index: 3)
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 0)
            dispatchOverAtlas(encoder)
            encoder.endEncoding()
        }
        encodeSwarmGrids(&uniforms, on: commands)
        encodeGridFields(&uniforms, on: commands)
    }

    private func encodeSteer(_ uniforms: inout FlockUniforms, on commands: MTLCommandBuffer) {
        // The occupancy, read when the GPU is done, never waited on (`CameraFloor.counts`).
        if CameraFloor.counts(since: seconds - countedAt, compression: direction?.compression ?? 0)
        {
            pass("count", commands) { commands in
                guard let number = occupancyCount.begin(on: commands),
                    let encoder = commands.makeComputeCommandEncoder()
                else { return }
                countedAt = seconds
                encodeCount(encoder, uniforms: &uniforms, into: occupancyCount)
                encoder.endEncoding()
                let seen = seenByCount(uniforms)
                commands.addCompletedHandler { [occupancyCount] _ in
                    occupancyCount.finish(number, seen: seen)
                }
            }
        }
        events.write(shocks: &shocks, comets: &comets)
        uniforms.kickWaves = FlockWaveShaders.uniform(shocks)
        prepareLocalTime(&uniforms)
        var steering = uniforms
        steerUniforms?(&steering)
        encodeCellForces(steering, on: commands)
        let whole = steering
        steering = part(of: whole) ?? whole
        lineTurns.step(steering, takes: particleCount >= halfSteer.least, tick: halfSteer.tick)
        takeOnHalfLeft(&steering, on: commands)
        pass("steer", commands) { commands in
            guard let encoder = commands.makeComputeCommandEncoder() else { return }
            encoder.setBuffer(positions, offset: 0, index: 0)
            encoder.setBuffer(velocities, offset: 0, index: 1)
            encoder.setBytes(&steering, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            setOrbs(encoder.setBytes, index: 3)
            encoder.setBuffer(previous, offset: 0, index: 4)
            encoder.setBuffer(lights, offset: 0, index: 5)
            encoder.setBuffer(identities, offset: 0, index: ParticleSort.identitiesIndex)
            encoder.setTexture(grid, index: 0)
            encoder.setTexture(field, index: 1)
            encoder.setTexture(curl, index: 2)
            swarmGrid.bind(to: encoder, fallback: grid)
            cellForces.bind(to: encoder)
            shocks.withUnsafeBytes { encoder.setBytes($0.baseAddress!, length: $0.count, index: 6) }
            comets.withUnsafeBytes { encoder.setBytes($0.baseAddress!, length: $0.count, index: 7) }
            encodeBodyStep(encoder, steering)
            encodeSwimmerStep(encoder, steering)
            encodeAfterSteer(encoder, steering, whole: whole)
            encoder.endEncoding()
        }
        seconds += uniforms.motion.x
        lastStep = uniforms
    }

    /// Times each pass on a command buffer of its own while set, for the performance clip
    /// (ADR 0251); nil in the app, where every pass goes on the frame's.
    var passTimes: PassTimes?

    /// Changes the steer pass's uniforms alone, for the performance lane to time the steer
    /// kernel's features one at a time (ADR 0251); nil in the app.
    var steerUniforms: ((inout FlockUniforms) -> Void)?

    /// Picks the steer kernel for the steer pass's uniforms in place of
    /// `FlockPipelines.leanSteer(for:)`, for the tests that hold one variant to another;
    /// nil in the app.
    var steerKernel: ((FlockPipelines, FlockUniforms) -> MTLComputePipelineState?)?

    /// How many times thinner the splat's sample is, which `FeatureScale` raises before the
    /// frames run late (ADR 0251, 0252). The grid is still splatted every step: splatted every
    /// second or fourth, the whole frame's light pulsed at that rate.
    var splatThinning = 1

    /// Encodes the pass `name` by `body` on `commands`, or while `passTimes` is set on a
    /// command buffer of its own, committed and waited for now, whose GPU time it records.
    func pass(
        _ name: String, _ commands: MTLCommandBuffer, _ body: (MTLCommandBuffer) -> Void
    ) {
        guard let passTimes, let own = queue.makeCommandBuffer() else { return body(commands) }
        body(own)
        own.commit()
        // Waited for, or the next pass's buffer starts while this one runs and its time
        // counts the wait.
        own.waitUntilCompleted()
        passTimes.record(name, own.gpuEndTime - own.gpuStartTime)
    }

    /// While `passTimes` is set, each of the tiles' kernels as a pass of its own, named
    /// "`name` bin", "`name` scan" and so on; nil in the app, where they share one encoder.
    func tileStages(_ name: String, _ commands: MTLCommandBuffer) -> LineTiles.Stage? {
        guard passTimes != nil else { return nil }
        return { stage, body in self.pass("\(name) \(stage)", commands, body) }
    }

    /// A 3D texture of the grid's cells, `bands` grids deep, rounded up to a power of two so
    /// a slice's center is an exact coordinate, which the steer pass samples.
    static func gridTexture(_ device: MTLDevice, bands: Int = 1) -> MTLTexture? {
        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type3D
        descriptor.pixelFormat = pixelFormat
        descriptor.width = gridCells
        descriptor.height = gridCells
        descriptor.depth = gridCells << (Int.bitWidth - (bands - 1).leadingZeroBitCount)
        descriptor.storageMode = .private
        descriptor.usage = [.shaderRead, .shaderWrite]
        return device.makeTexture(descriptor: descriptor)
    }

    /// One thread an atlas pixel: 512 a side, a whole number of 16 by 16 groups.
    func dispatchOverAtlas(_ encoder: MTLComputeCommandEncoder) {
        let group = MTLSize(width: 16, height: 16, depth: 1)
        encoder.dispatchThreadgroups(
            MTLSize(
                width: atlas.width / group.width, height: atlas.height / group.height, depth: 1),
            threadsPerThreadgroup: group)
    }

    func setOrbs(_ set: (UnsafeRawPointer, Int, Int) -> Void, index: Int) {
        orbs.orbs.withUnsafeBytes { set($0.baseAddress!, $0.count, index) }
    }

    /// One thread a particle, in whole threadgroups: the Mac1 family has no uneven ones.
    func dispatch(
        _ encoder: MTLComputeCommandEncoder, _ pipeline: MTLComputePipelineState,
        threads: Int? = nil
    ) {
        let width = min(256, pipeline.maxTotalThreadsPerThreadgroup)
        let threads = threads ?? particleCount
        encoder.dispatchThreadgroups(
            MTLSize(width: (threads + width - 1) / width, height: 1, depth: 1),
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

    /// Whether the rasterizer can draw into a scene with `uniforms`: on an Apple GPU, the scene
    /// 1:1 with its target, since the last pass reads each pixel once,
    /// at its own place, where it clears or fades it.
    func canRaster(_ uniforms: FlockUniforms) -> Bool {
        rasterizes && lineTiles != nil && trailTiles != nil && uniforms.tone.z == 1
    }

    /// Whether a frame with `uniforms` draws by the slots: lines, sprites and trails drawn by
    /// the hardware, not the tiles. A frame this misses writes them in a pass of its own.
    func drawsBySlot(_ uniforms: FlockUniforms) -> Bool {
        !canRaster(uniforms) || tuning.isOn(.trails)
    }

    /// A private buffer of `length` bytes, zeroed on the GPU before the next frame's work.
    func zeroed(_ length: Int) -> MTLBuffer? {
        guard let made = device.makeBuffer(length: length, options: .storageModePrivate) else {
            return nil
        }
        clear(made)
        return made
    }

    func clear(_ buffer: MTLBuffer) {
        guard let commands = queue.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder()
        else { return }
        blit.fill(buffer: buffer, range: 0..<buffer.length, value: 0)
        blit.endEncoding()
        commands.commit()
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
}
