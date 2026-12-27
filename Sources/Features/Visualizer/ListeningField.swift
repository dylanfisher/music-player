import Choreography
import Metal
import simd

/// What the particles hear of the music's parts, handed on (`Listening`, ADR 0640), on the GPU. Each keeps
/// how far it hears the bass, the drums, a line and the voice, 4 bytes (`ParticleMarks`). On a step a
/// sixteenth of the flock adds its own to its cell of a coarse grid, then takes on some of what a place
/// beside it hears. What most hear there wins over the rest, so areas form with an edge between them, which
/// the flock's flow bends; a part with less of the body than it asks for wins more, so the areas grow and
/// shrink with the music; and a push teaches those where it lands its part, so one that has died out comes
/// back. No area is listed, counted or placed here.
///
/// A pass after the steer (`listenParticles`) moves each particle by the pushes and what it hears. Others may
/// read the grid (`gridIndex`), and the marks (`.hearing`). At Listening Areas 0 nothing runs or is made.
final class ListeningField {
    /// Its votes' slot, which each other pass there binds again before it runs, and its grid's texture.
    static let votesIndex = HardFormShaders.index
    static let gridIndex = 25
    /// How far a particle looks round it, in cells, and how sharply what most hear wins.
    static let look: Float = 1.6
    static let sharp: Float = 1.7
    /// How far round it a push teaches its part, in body radii.
    static let near: Float = 0.45
    /// How long a cell keeps what was added, in seconds.
    static let memory: Float = 0.25
    /// How much of a bass note's heave its area takes over.
    static let takesBass: Float = 0.75
    private static let group = 64

    private let device: MTLDevice
    private var votes: MTLBuffer?
    private(set) var grid: MTLTexture?
    private var step = 0
    fileprivate var isClear = true
    /// The view each push landed in, kept while it lives, so the camera's own move doesn't turn it.
    private var views: [Int: simd_float3x3] = [:]

    init(device: MTLDevice) { self.device = device }

    fileprivate func make(_ marks: ParticleMarks) -> Bool {
        if votes == nil {
            let cells = TemperField.cells
            votes = device.makeBuffer(
                length: 4 * (cells * cells * cells * 4 + 8), options: .storageModePrivate)
            let descriptor = MTLTextureDescriptor()
            descriptor.textureType = .type3D
            descriptor.pixelFormat = FlockRenderer.pixelFormat
            (descriptor.width, descriptor.height, descriptor.depth) = (cells, cells, cells)
            descriptor.storageMode = .private
            descriptor.usage = [.shaderRead, .shaderWrite]
            grid = device.makeTexture(descriptor: descriptor)
            isClear = true
        }
        return votes != nil && grid != nil && marks.make(.hearing) != nil
    }

    /// The lanes: how many pushes and the lever; the turn, the step's number, how much a particle takes on at
    /// its turn, and how new a push is that still teaches; the shares asked for; the seed, whether the turns go by
    /// where the particles lie, and what a cell keeps; then the stuffs, in the pass's place of the second to
    /// the sixth, and each push.
    fileprivate func handing(
        _ frame: Listening.Frame, _ u: FlockUniforms, _ seconds: Float, facing: simd_float3x3,
        asTheyLie: Bool
    ) -> [SIMD4<Float>] {
        let turns = Float(PigmentField.turns)
        return [
            SIMD4(Float(frame.pushes.count), frame.weight, 0, 0),
            SIMD4(
                Float(step % PigmentField.turns), Float(step % 65536),
                1 - exp(-frame.rate * seconds * turns), seconds * (turns + 0.5)),
            frame.shares,
            SIMD4(
                frame.seed, Float(TemperField.voters(u.grid.w, asTheyLie: asTheyLie)),
                isClear ? 0 : exp(-seconds / Self.memory), 0),
            .zero, .zero,
        ] + pushes(frame, facing)
    }

    /// The lanes of the pass that moves the particles, for a step of `seconds`.
    fileprivate func moving(
        _ frame: Listening.Frame, facing: simd_float3x3, seconds: Float
    ) -> [SIMD4<Float>] {
        [SIMD4(Float(frame.pushes.count), frame.weight, seconds, 0)] + Listening.lanes
            + pushes(frame, facing)
    }

    private func pushes(_ frame: Listening.Frame, _ facing: simd_float3x3) -> [SIMD4<Float>] {
        views = views.filter { view in frame.pushes.contains { $0.number == view.key } }
        return frame.pushes.flatMap { push -> [SIMD4<Float>] in
            let view = views[push.number] ?? facing
            views[push.number] = view
            let number = Float(push.number % 1024)
            let bend = FlockOrganicShaders.shifted(by: ListeningShaders.bendShift * number)
            return [
                SIMD4(view * push.place, push.force), push.felt,
                SIMD4(push.since, push.pushed, number, push.size), SIMD4(bend.cosines, 0),
                SIMD4(bend.sines, 0),
            ]
        }
    }

    fileprivate func encode(
        _ encoder: MTLComputeCommandEncoder,
        _ kernels: (
            vote: MTLComputePipelineState, cells: MTLComputePipelineState,
            turn: MTLComputePipelineState
        ),
        _ u: FlockUniforms, lanes: [SIMD4<Float>], marks: ParticleMarks, asTheyLie: Bool
    ) {
        encoder.setLanes(lanes, index: ListeningShaders.index)
        encoder.setBuffer(marks[.hearing], offset: 0, index: ListeningShaders.heldIndex)
        encoder.setBuffer(votes, offset: 0, index: Self.votesIndex)
        encoder.setTexture(grid, index: Self.gridIndex)
        (step, isClear) = (step + 1, false)
        let group = MTLSize(width: Self.group, height: 1, depth: 1)
        let share = asTheyLie ? PigmentField.turns * Self.group : Self.group
        let threads = MTLSize(width: Int(u.grid.w) / share + 1, height: 1, depth: 1)
        encoder.setComputePipelineState(kernels.vote)
        TemperField.encodeVote(encoder, u, asTheyLie: asTheyLie)
        encoder.setComputePipelineState(kernels.cells)
        let blocks = TemperField.cells / 4
        encoder.dispatchThreadgroups(
            MTLSize(width: blocks, height: blocks, depth: blocks),
            threadsPerThreadgroup: MTLSize(width: 4, height: 4, depth: 4))
        encoder.setComputePipelineState(kernels.turn)
        encoder.dispatchThreadgroups(threads, threadsPerThreadgroup: group)
    }
}

extension FlockRenderer {
    private var listening: ListeningField { swarmGrid.listening }
    private var facing: simd_float3x3 { pose?.camera.facing ?? matrix_identity_float3x3 }

    /// Whether the pushes move the particles by what they hear in this step.
    var listens: Bool {
        ListeningShaders.runs(direction?.listening) && sorter.marks[.hearing] != nil
    }

    /// The share of a bass note's own heave that a particle which hears the bass alone gives up for its
    /// area's answer. The heave takes a lump whatever its particles hear, so outside the area it is whole.
    var bassTaken: Float {
        guard listens, let frame = direction?.listening,
            frame.pushes.contains(where: { $0.part == .bass })
        else { return 0 }
        return ListeningField.takesBass * frame.weight
    }

    /// Binds what the pass after the steer and a strike read, for `seconds` of a hit; lanes of zeros,
    /// for the strike with every hit's code, where nothing pushes.
    func bindListening(_ encoder: MTLComputeCommandEncoder, seconds: Float) {
        let frame = listens ? direction?.listening : nil
        encoder.setBuffer(
            sorter.marks[.hearing] ?? identities, offset: 0, index: ListeningShaders.heldIndex)
        encoder.setLanes(
            frame.map { listening.moving($0, facing: facing, seconds: seconds) }
                ?? [SIMD4<Float>](repeating: .zero, count: ListeningShaders.firstPush),
            index: ListeningShaders.index)
    }

    /// Hands on what the particles hear for the `whole` step, on the steer's encoder, its buffers bound.
    func encodeHearing(
        _ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms, whole: FlockUniforms
    ) {
        guard let frame = direction?.listening, frame.weight > 0, whole.motion.x > 0,
            let vote = pipelines.optional[.hearingVote],
            let cells = pipelines.optional[.hearingCells],
            let turn = pipelines.optional[.hearingTurn],
            pipelines.optional[.listenParticles] != nil, listening.make(sorter.marks)
        else { return }
        let asTheyLie = particleCount >= halfSteer.least && !halfSteer.isOff
        // A grid with nothing in it yet is filled at once, for those that read it.
        guard
            let handed = swarmGrid.handingTurns.seconds(
                .hearing, whole.motion.x, inParts: asTheyLie && !listening.isClear)
        else { return }
        Self.bind(whole, encoder)
        listening.encode(
            encoder, (vote, cells, turn), whole,
            lanes: listening.handing(
                frame, whole, handed, facing: facing, asTheyLie: asTheyLie),
            marks: sorter.marks, asTheyLie: asTheyLie)
        Self.bind(steering, encoder)
    }
}
