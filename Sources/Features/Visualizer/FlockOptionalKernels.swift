import Choreography
import Log
import Metal

private let logger = moduleLogger()

/// The kernels one effect alone needs, whose lever at 0 leaves them out of every frame. One that
/// can't be built, as happens on Intel graphics, turns its effect off; without any other kernel
/// the flock can't be stepped or drawn, and the visualizer doesn't start.
enum FlockOptionalKernel: String, CaseIterable {
    case speciesField, populationField, swarmField, hitFrontEntry, hitFront
    case flashField, flashParticles, swimParticles, fillSwimShapes
    case clearPacked, packFlock
    case carryFlock, strikeParticles, worldSettle, worldParticles
    case settleFlocks, leadFlocks, flockedParticles, fuzzParticles
    case ringSpreadParticles, formVarietyParticles, outlineParticles, growParticles
    case splitParticles, cannonParticles, hardFormParticles, riftParticles
    case releaseShellParticles, lightFormations, holdLevel
    case findPocket, stepChain, detonateParticles, dropActParticles, bassParticles, leadParticles
    case slamParticles, collideParticles, snapParticles, flybyParticles, flybyWorld
    case pianoNoteParticles
    case noteLocalTime, localTimeParticles, trailSpeeds, spreadFreeze
    case pigmentVote, pigmentCells, pigmentTurn, pigmentParticles
    case drainField, drainParticles
    case temperVote, temperCells, temperTurn, packTempers, temperParticles
    case shoalMove, shoalCells, shoalParticles, shakenParticles
    case hearingVote, hearingCells, hearingTurn, listenParticles
    case spreadVote, spreadGather, spreadHand, spreadRank, spreadOrder
    case circlingCells, circlingParticles
    case flockPlaces
    case carriedVote, carriedCells, carriedParticles
    case glintWays, glintParticles

    /// The levers held at 0 without the kernel. None for a crash's shell, whose release throws the
    /// whole body, for a composition's growth, whose body keeps the bound's outline, and for the
    /// parts carried on, without which the flock steps whole, and for the strikes,
    /// without which a hit's turns are shorter.
    var levers: [Tune] {
        switch self {
        case .speciesField: [.speciesLife]
        case .populationField: [.populations]
        case .swarmField: [.excitationWaves, .slimeTrails, .chainLightning]
        case .hitFrontEntry, .hitFront: [.hitsTravel]
        case .flashField, .flashParticles: [.flashTravel]
        case .swimParticles, .fillSwimShapes, .clearPacked, .packFlock: [.swimmers]
        case .ringSpreadParticles: [.ringSpread]
        case .formVarietyParticles: [.formVariety]
        case .outlineParticles: [.boundOutline]
        case .releaseShellParticles, .growParticles, .carryFlock, .strikeParticles: []
        case .pigmentVote, .pigmentCells, .pigmentTurn, .pigmentParticles: [.inheritedColor]
        case .worldSettle, .worldParticles: [.largerWorld]
        case .settleFlocks, .leadFlocks, .flockedParticles, .fuzzParticles: [.smallFlocks]
        case .drainField, .drainParticles: [.lightDrain]
        case .temperVote, .temperCells, .temperTurn, .packTempers, .temperParticles: [.manyFlocks]
        case .shoalMove, .shoalCells, .shoalParticles: [.shoaling]
        case .shakenParticles: [.shakenFlocks]
        case .hearingVote, .hearingCells, .hearingTurn, .listenParticles: [.listeningAreas]
        case .spreadVote, .spreadGather, .spreadHand, .spreadRank, .spreadOrder: [.formSpread]
        case .circlingCells, .circlingParticles: [.circlingFlocks]
        case .flockPlaces: [.cameraFlocks]
        case .carriedVote, .carriedCells, .carriedParticles: [.carriedLight]
        case .glintWays, .glintParticles: [.turnGlint]
        case .splitParticles: [.cellSplit]
        case .holdLevel: [.selfHeld, .cellSplit]
        case .cannonParticles: [.cannon]
        case .hardFormParticles: [.hardForms]
        case .riftParticles: [.riftPunch]
        case .findPocket, .stepChain, .detonateParticles: [.chainDetonation]
        case .dropActParticles:
            [.dropActs, .momentum, .swellStir, .wobbleRock, .shapeMemory, .loudLead]
        case .bassParticles: [.bassNotes]
        case .leadParticles: [.leadLine, .voiceFigure]
        case .slamParticles: [.slam]
        case .collideParticles: [.collision]
        case .snapParticles: [.snap]
        case .flybyParticles, .flybyWorld: [.flyby]
        case .pianoNoteParticles: [.pianoAnswers]
        case .noteLocalTime, .localTimeParticles: [.catchRelease, .quietRest]
        case .trailSpeeds: [.speedTrails]
        case .spreadFreeze: [.spreadingFreeze]
        case .lightFormations: [.formationLight]
        }
    }
}

/// The optional kernels' pipelines, compiled with the rest in `FlockPipelines`. Each that fails is
/// logged once with its name, and `FlockRenderer.drawNote` says so in the stats line. Immutable
/// once made, as Metal's pipeline states are.
struct FlockOptionalPipelines: @unchecked Sendable {
    /// Makes the pipeline of the kernel by that name.
    typealias Build = (String) throws -> MTLComputePipelineState

    private var built: [FlockOptionalKernel: MTLComputePipelineState] = [:]
    let failed: [FlockOptionalKernel]

    /// `report` hears each kernel that wasn't built.
    init(
        build: Build,
        report: (String) -> Void = { logger.error("\($0, privacy: .public)") }
    ) {
        var failed: [FlockOptionalKernel] = []
        for kernel in FlockOptionalKernel.allCases {
            do { built[kernel] = try build(kernel.rawValue) } catch {
                failed.append(kernel)
                let effect = kernel.levers.map { "\($0)" }.joined(separator: ", ")
                report(
                    "the kernel \(kernel.rawValue) couldn't be built, so "
                        + (effect.isEmpty ? "the frame goes without it" : "\(effect) is off")
                        + ": \(error)")
            }
        }
        self.failed = failed
    }

    subscript(kernel: FlockOptionalKernel) -> MTLComputePipelineState? { built[kernel] }

    /// Holds the levers of the effects without their kernels at 0, where nothing of them runs.
    func holdOff(_ tuning: inout TuningValues) {
        for kernel in failed {
            for lever in kernel.levers where tuning[lever] != 0 { tuning[lever] = 0 }
        }
    }

    /// The failed kernels, for the stats line; nil for none.
    var note: String? {
        failed.isEmpty
            ? nil : "off, not built: " + failed.map(\.rawValue).joined(separator: ", ")
    }
}

extension FlockRenderer {
    /// Runs `kernel` over the flock, or its first `threads`, on the steer's encoder, its buffers
    /// bound. Nothing if it wasn't built, though then its lever at 0 asks for none. With the
    /// step's uniforms `u`, one of `LeanSteps` runs without the code idle in them once that is
    /// compiled, which waits for the steer's.
    func encodePass(
        _ kernel: FlockOptionalKernel, _ encoder: MTLComputeCommandEncoder, threads: Int? = nil,
        leanFor u: FlockUniforms? = nil
    ) {
        guard let whole = pipelines.optional[kernel] else { return }
        let isLean = !stepsWhole && pipelines.steers.isSettled
        let pipeline =
            u.flatMap { isLean ? pipelines.leanSteps.pipeline(kernel, $0) : nil } ?? whole
        encoder.setComputePipelineState(pipeline)
        dispatch(encoder, pipeline, threads: threads)
    }

    /// Clears the lanes of the grids whose kernels weren't built, which the steer would read
    /// unfilled: the director's own drift may move a lever off the 0 it is held at.
    func dropUnbuiltGrids(_ uniforms: inout FlockUniforms) {
        let built = pipelines.optional
        if built[.swarmField] == nil {
            (uniforms.wave.x, uniforms.wave.z, uniforms.lightning.x) = (0, 0, 0)
        }
        if built[.populationField] == nil { PopulationLanes.fill(&uniforms, nil) }
        if built[.speciesField] == nil, uniforms.population.x <= 0 { uniforms.species.x = 0 }
    }

    /// What this GPU couldn't build or make, for the stats line; nil for nothing.
    var drawNote: String? {
        let notes = [pipelines.optional.note, tileNote].compactMap { $0 }
        return notes.isEmpty ? nil : notes.joined(separator: "; ")
    }
}
