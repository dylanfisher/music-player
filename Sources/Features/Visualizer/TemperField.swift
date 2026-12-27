import Choreography
import Metal
import simd

/// The tempers the particles hand on (`Tempers`, ADR 0629) on the GPU, and the flocks they part from the
/// body. Each particle keeps one, 4 bytes (`ParticleMarks`): the body's, or a way of its own.
///
/// **Handing on.** On a step a sixteenth of the flock adds itself to its cell of a coarse grid round
/// the body, and leaves its temper there to be found; then the same sixteenth looks at a cell beside
/// it and may take on the temper found there, the likelier the more there are of it. The body gives
/// way to a flock while less of the flock is out than may be, and takes back what reaches it past that.
///
/// **Parting.** One with a temper of its own is out of the steer's list, so no form, bound or orb
/// holds it, and steps in a kernel of its own (`temperParticles`): toward those like it, off the body
/// and those unlike it, at the pace and with the turn of its temper. Its list has `PackedFlock`'s
/// layout, so the hits and the light after the steer run over it too.
///
/// **What is where.** The grid holds, a cell, the sum of the tempers there and the body's particles,
/// and the velocity and the number of the rest: how like a place is to a particle is one product with
/// its own temper, so there may be any number of tempers. Others may read both (`likeIndex`,
/// `goingIndex`).
///
/// At Many Flocks 0 nothing runs and nothing is made.
final class TemperField {
    /// The slots its kernels take: each of another pass that binds its own again before it runs.
    static let heldIndex = CannonShaders.index
    static let lanesIndex = CellSplitShaders.index
    static let votesIndex = HardFormShaders.index
    static let listIndex = DensePockets.foundIndex
    /// The grid's textures, no other's on the encoder.
    static let (likeIndex, goingIndex) = (18, 19)
    static let cells = 48
    /// The words of the votes after the cells' own, and after these the predator's (`ShoalField`).
    static let totals = 6
    /// The grid's half width, in the flock's own space.
    static let halfWidth: Float = 2.9
    /// How long a cell keeps what was added, in seconds.
    static let memory: Float = 0.15
    /// The seconds a new temper is given for: a little over the steps every particle's turn takes.
    static let givingSeconds: Float = 0.3
    private static let group = 64

    private let device: MTLDevice
    private(set) var votes: MTLBuffer?
    private(set) var like: MTLTexture?
    private(set) var going: MTLTexture?
    /// Those that step by themselves, in `PackedFlock`'s layout.
    fileprivate var list: MTLBuffer?
    private var step = 0
    private var isClear = true
    private var gift: Tempers.Gift?
    /// Where the gift goes, in the flock's own space, if the voice gave it.
    private var place = SIMD3<Float>.zero
    private var gifts = 0
    private var left: Float = 0

    init(device: MTLDevice) { self.device = device }

    /// Whether a step of `u` has particles that live by themselves.
    static func runs(_ u: FlockUniforms) -> Bool { u.waveGrid.w > 0 }

    /// One in how many of the particles whose turn it is vote in the coarse grid of a flock of `count`, one
    /// for each two million, each vote for as many: at four million half are as steady, and a quarter
    /// were not. 0 where the turns don't go by where the particles lie, and all of them do.
    static func voters(_ count: Float, asTheyLie: Bool) -> Int {
        asTheyLie ? max(Int(count) / 2_000_000, 1) : 0
    }

    /// Dispatches the vote set on `encoder` over those that give one.
    static func encodeVote(
        _ encoder: MTLComputeCommandEncoder, _ u: FlockUniforms, asTheyLie: Bool
    ) {
        let share = max(voters(u.grid.w, asTheyLie: asTheyLie) * PigmentField.turns, 1) * group
        encoder.dispatchThreadgroups(
            MTLSize(width: Int(u.grid.w) / share + 1, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: group, height: 1, depth: 1))
    }

    /// `u` for the passes after the steer, which then go by the list, one part of one where the
    /// flock steps whole: by where they lie they would take those that aren't theirs.
    static func listed(_ u: FlockUniforms) -> FlockUniforms {
        var u = u
        if runs(u), u.dense.w == 0 { u.dense.w = Float(HalfSteer.laneParts) }
        return u
    }

    /// Makes what a flock of `capacity` needs; false if the GPU couldn't.
    fileprivate func make(capacity: Int, marks: ParticleMarks) -> Bool {
        let words = PackedFlock.header + capacity
        if list == nil || list!.length < 4 * words {
            list = device.makeBuffer(length: 4 * words, options: .storageModePrivate)
        }
        if votes == nil {
            let count = Self.cells * Self.cells * Self.cells
            votes = device.makeBuffer(
                length: 4 * (count * 9 + Self.totals + ShoalField.words),
                options: .storageModePrivate)
            (like, going) = (grid(), grid())
            isClear = true
        }
        return list != nil && votes != nil && like != nil && going != nil
            && marks.make(.temper) != nil
    }

    fileprivate func grid() -> MTLTexture? {
        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type3D
        descriptor.pixelFormat = FlockRenderer.pixelFormat
        (descriptor.width, descriptor.height, descriptor.depth) = (
            Self.cells, Self.cells, Self.cells
        )
        descriptor.storageMode = .private
        descriptor.usage = [.shaderRead, .shaderWrite]
        return device.makeTexture(descriptor: descriptor)
    }

    /// Binds what its kernels read, but the list, to hand on for `handed` seconds, and gives the lanes
    /// it bound.
    @discardableResult fileprivate func bind(
        _ encoder: MTLComputeCommandEncoder, _ frame: Tempers.Frame, _ u: FlockUniforms,
        marks: ParticleMarks, asTheyLie: Bool = false, handed: Float? = nil
    ) -> [SIMD4<Float>] {
        let dt = handed ?? u.motion.x
        let keep = isClear ? 0 : exp(-dt / Self.memory)
        // A particle's share of the density the body would have on its own, spread evenly.
        let cell = 2 * Self.halfWidth / Float(Self.cells)
        let even = u.grid.w * cell * cell * cell / (4 / 3 * Float.pi)
        let scale = Float(PigmentField.turns) * (1 - keep) / max(even, 1e-3)
        let given = left > 0 ? gift : nil
        let lanes = [
            SIMD4(u.motion.w, frame.weight, frame.most, scale),
            SIMD4(
                Float(step % PigmentField.turns), Float(step % 65536),
                1 - exp(-frame.rate * dt * Float(PigmentField.turns)), given == nil ? 0 : 1),
            SIMD4(place, given?.reach ?? 0),
            SIMD4(
                keep, Float(Self.voters(u.grid.w, asTheyLie: asTheyLie)), Float(gifts % 1024),
                frame.soft),
            SIMD4(given?.temper ?? SIMD3(0, 0, 1), given?.isSung == true ? 1 : 0),
        ]
        encoder.setLanes(lanes, index: Self.lanesIndex)
        encoder.setBuffer(marks[.temper], offset: 0, index: Self.heldIndex)
        encoder.setBuffer(votes, offset: 0, index: Self.votesIndex)
        encoder.setTexture(like, index: Self.likeIndex)
        encoder.setTexture(going, index: Self.goingIndex)
        return lanes
    }

    /// Hands the tempers on for one step of the whole flock's uniforms `u`, bound, or on the pigments'
    /// (`turns`) only binds what the predator reads.
    fileprivate func encode(
        _ encoder: MTLComputeCommandEncoder, _ pipelines: FlockOptionalPipelines,
        _ frame: Tempers.Frame, _ u: FlockUniforms, sung: SIMD3<Float>, marks: ParticleMarks,
        asTheyLie: Bool, turns: inout HandingTurns
    ) -> [SIMD4<Float>] {
        guard u.motion.x > 0, let vote = pipelines[.temperVote],
            let fill = pipelines[.temperCells], let turn = pipelines[.temperTurn]
        else { return [] }
        if let given = frame.gift {
            (gift, gifts, place) = (given, frame.gifts, sung)
            let steps = PigmentField.turns * HandingTurns.apart(u.motion.x, inParts: asTheyLie)
            left = max(Self.givingSeconds, Float(steps) * u.motion.x)
        }
        // A grid with nothing in it yet is filled at once, for those that read it.
        let handed = turns.seconds(.tempers, u.motion.x, inParts: asTheyLie && !isClear)
        let lanes = bind(encoder, frame, u, marks: marks, asTheyLie: asTheyLie, handed: handed)
        guard let handed else { return lanes }
        (step, isClear) = (step + 1, false)
        left -= handed
        let group = MTLSize(width: Self.group, height: 1, depth: 1)
        let share = asTheyLie ? PigmentField.turns * Self.group : Self.group
        let threads = MTLSize(width: Int(u.grid.w) / share + 1, height: 1, depth: 1)
        encoder.setComputePipelineState(vote)
        Self.encodeVote(encoder, u, asTheyLie: asTheyLie)
        encoder.setComputePipelineState(fill)
        let blocks = Self.cells / 4
        encoder.dispatchThreadgroups(
            MTLSize(width: blocks, height: blocks, depth: blocks),
            threadsPerThreadgroup: MTLSize(width: 4, height: 4, depth: 4))
        encoder.setComputePipelineState(turn)
        encoder.dispatchThreadgroups(threads, threadsPerThreadgroup: group)
        return lanes
    }
}

extension FlockRenderer {
    private var tempers: TemperField { swarmGrid.tempers }

    /// The lane that says some may live by themselves: none with the director off, without the
    /// kernels, or with the steer's kernel held to one over the whole flock.
    func encodeTemperLane(_ uniforms: inout FlockUniforms) {
        guard let frame = direction?.tempers, frame.weight > 0,
            [
                .temperVote, .temperCells, .temperTurn, .packTempers, .temperParticles,
                .clearPacked, .packFlock,
            ].allSatisfy({ pipelines.optional[$0] != nil }),
            steerKernel == nil, pipelines.plainPacked != nil,
            tempers.make(capacity: capacity, marks: sorter.marks)
        else { return }
        uniforms.waveGrid.w = 1
    }

    /// Lists the part of the flock the step takes, those with a temper of their own apart.
    func encodeTemperList(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard let frame = direction?.tempers else { return }
        encoder.setBuffer(tempers.list, offset: 0, index: PackedFlock.index)
        encodePass(.clearPacked, encoder, threads: PackedFlock.header)
        encoder.setBuffer(packed, offset: 0, index: PackedFlock.index)
        encodePass(.clearPacked, encoder, threads: PackedFlock.header)
        tempers.bind(encoder, frame, steering, marks: sorter.marks)
        encoder.setBuffer(tempers.list, offset: 0, index: TemperField.listIndex)
        encodePass(.packTempers, encoder, threads: HalfSteer.partThreads(steering))
    }

    /// Copies how many the last step took of the body and of the flocks that have left it into `count`.
    func encodeParted(on commands: MTLCommandBuffer, into count: OccupancyCount) {
        guard let lastStep, TemperField.runs(lastStep), let list = tempers.list,
            let blit = commands.makeBlitCommandEncoder()
        else { return }
        for (from, offset) in [
            (packed, OccupancyCount.bodyOffset), (list, OccupancyCount.partedOffset),
        ] {
            blit.copy(
                from: from, sourceOffset: 0, to: count.buffer, destinationOffset: offset,
                size: OccupancyCount.listBytes)
        }
        blit.endEncoding()
        if count === occupancyCount, let like = tempers.like, let going = tempers.going {
            encodeFlockPlaces(on: commands, like: like, going: going)
        }
    }

    /// The step of those with a temper of their own, in place of the steer's.
    func encodeTempered(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard TemperField.runs(steering), let frame = direction?.tempers else { return }
        let lanes = tempers.bind(encoder, frame, steering, marks: sorter.marks)
        encoder.setBuffer(tempers.list, offset: 0, index: TemperField.listIndex)
        encodeGlintWays(encoder, steering)
        encodePass(
            .temperParticles, encoder, threads: HalfSteer.partThreads(steering), leanFor: steering)
        encodeCirclingTurns(encoder, steering, after: lanes)
        encodeShoalTurns(encoder, steering, after: lanes)
        encodeCarriedGlow(encoder, steering, after: lanes)
    }

    /// After the body's own `passes`: the sudden hits, the light and what is heard among them over the
    /// flocks that live by themselves, then the tempers handed on over the `whole` step.
    func encodeTempers(
        _ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms, whole: FlockUniforms,
        passes: AfterSteer
    ) {
        guard TemperField.runs(steering), let frame = direction?.tempers else { return }
        encoder.setBuffer(tempers.list, offset: 0, index: PackedFlock.index)
        let sudden = passes.intersection(.sudden)
        if !sudden.isEmpty { encodeSudden(sudden, encoder, steering, strikes: false) }
        Self.bind(steering, encoder)
        let own = passes.intersection([.pigment, .flash, .listening])
        if own.contains(.flash) { swarmGrid.flash.bindHeld(encoder) }
        encodePasses(own, encoder, steering, \.tempered, felt: Self.felt(steering))
        encoder.setBuffer(packed, offset: 0, index: PackedFlock.index)
        Self.bind(whole, encoder)
        let lanes = tempers.encode(
            encoder, pipelines.optional, frame, whole,
            sung: SIMD3(whole.thrown.x, whole.thrown.y, whole.thrown.z) + leadPartView.end,
            marks: sorter.marks, asTheyLie: particleCount >= halfSteer.least && !halfSteer.isOff,
            turns: &swarmGrid.handingTurns)
        encodeShoal(encoder, whole: whole, after: lanes) { tempers.grid() }
        encodeCircling(encoder, whole: whole, after: lanes) { tempers.grid() }
        encodeCarriedLight(
            encoder, whole: whole, after: lanes, flashes: passes.contains(.flash)
        ) { tempers.grid() }
        Self.bind(steering, encoder)
    }
}
