import Choreography
import Metal
import simd

/// The light the flocks that have parted from the body carry with them (ADR 0647), on their own grid
/// (`TemperField`): how brightly what is in each cell glows, which goes along with the flock.
///
/// **What feeds it.** Where a flock touches the body its cells take up the light the body has there, against
/// what it mostly has, so a flock that has just left is as bright as the body was, and one that leaves on a hit
/// brighter. And a flash that travels (`FlashField`) and comes to a flock runs on in it, from cell to cell,
/// with little loss where the flock is dense; a thin stream passes it on for a few cells.
///
/// **What drains it.** It dies away over seconds, the brighter the faster, and goes to what lies beside it,
/// the more of that the more. Nothing lights a flock that nothing has reached.
///
/// **What reads it.** Each particle out there is lit by its cell, under its own light where the cell is dark
/// and over it where it glows. Thin dust hardly glows. The body is left alone.
///
/// At Carried Light 0, or with no flocks out, nothing runs and nothing is made.
final class CarriedLightField {
    /// The slots of its textures, no other's on the steer's encoder.
    static let (beforeIndex, afterIndex) = (33, 34)
    static let firstLane = 5
    /// The shortest time between two steps of the grid, in seconds: every other step at 60 Hz.
    static let interval: Float = 1.0 / 45
    /// How many flashes are told apart, which half floats hold.
    static let flashes: UInt32 = 2047

    private var states: [MTLTexture] = []
    private var votes: MTLBuffer?
    private var latest = 0
    private var isClear = true
    private var waited: Float = 0

    var isMade: Bool { !states.isEmpty }
    /// Each cell's light in x, and in y to w the last flash that ran through it: how strong it was, the
    /// seconds since and its number.
    var light: MTLTexture? { states.isEmpty ? nil : states[latest] }

    fileprivate func rest() { (isClear, waited) = (true, 0) }

    fileprivate func make(_ device: MTLDevice, _ grid: () -> MTLTexture?) -> Bool {
        if states.isEmpty, let first = grid(), let second = grid() { states = [first, second] }
        if votes == nil {
            let cells = TemperField.cells * TemperField.cells * TemperField.cells
            votes = device.makeBuffer(length: 4 * (2 * cells + 4), options: .storageModePrivate)
        }
        return !states.isEmpty && votes != nil
    }

    /// Whether the grid steps in a step of `dt`.
    fileprivate func isDue(_ dt: Float) -> Bool {
        waited += dt
        return waited >= Self.interval || isClear
    }

    /// Steps the grid by the seconds waited, bound with the tempers' own, on `flash`'s light if it runs.
    fileprivate func encode(
        _ encoder: MTLComputeCommandEncoder,
        _ kernels: (vote: MTLComputePipelineState, cells: MTLComputePipelineState),
        _ u: FlockUniforms, after tempers: [SIMD4<Float>], flash: FlashField?, fallback: MTLTexture,
        asTheyLie: Bool
    ) {
        let lanes = [
            SIMD4(waited, Float(latest), isClear ? 1 : 0, u.reach.x),
            SIMD4(Float((flash?.flashes ?? 0) % Self.flashes + 1), flash == nil ? 0 : 1, 0, 0),
        ]
        encoder.setLanes(tempers + lanes, index: TemperField.lanesIndex)
        encoder.setBuffer(votes, offset: 0, index: TemperField.votesIndex)
        encoder.setTexture(states[latest], index: Self.beforeIndex)
        encoder.setTexture(states[1 - latest], index: Self.afterIndex)
        encoder.setTexture(flash?.grid ?? fallback, index: FlashField.stateIndices.grid)
        let group = 64
        let share = asTheyLie ? PigmentField.turns * group : group
        encoder.setComputePipelineState(kernels.vote)
        encoder.dispatchThreadgroups(
            MTLSize(width: Int(u.grid.w) / share + 1, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: group, height: 1, depth: 1))
        encoder.setComputePipelineState(kernels.cells)
        let blocks = TemperField.cells / 4
        encoder.dispatchThreadgroups(
            MTLSize(width: blocks, height: blocks, depth: blocks),
            threadsPerThreadgroup: MTLSize(width: 4, height: 4, depth: 4))
        (latest, isClear, waited) = (1 - latest, false, 0)
    }

    /// Binds what a particle reads; false with nothing to read yet.
    fileprivate func bind(
        _ encoder: MTLComputeCommandEncoder, _ amount: Float, after tempers: [SIMD4<Float>]
    ) -> Bool {
        guard !isClear, let light else { return false }
        encoder.setLanes(tempers + [SIMD4(amount, 0, 0, 0)], index: TemperField.lanesIndex)
        encoder.setTexture(light, index: Self.beforeIndex)
        return true
    }
}

extension FlockRenderer {
    /// The light of those that live by themselves, listed, by what they carry and by their turns
    /// (`TurnGlint`), after their own step.
    func encodeCarriedGlow(
        _ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms, after lanes: [SIMD4<Float>]
    ) {
        let amount = direction?.carriedLight ?? 0
        let carries = amount > 0 && swarmGrid.carriedLight.bind(encoder, amount, after: lanes)
        if encodeGlint(encoder, steering, carried: carries ? amount : 0, after: lanes) { return }
        guard carries else { return }
        encodePass(.carriedParticles, encoder, threads: HalfSteer.partThreads(steering))
    }

    /// Steps the light by the `whole` step, after the tempers' grid, all bound, on the flash if it runs.
    func encodeCarriedLight(
        _ encoder: MTLComputeCommandEncoder, whole: FlockUniforms, after lanes: [SIMD4<Float>],
        flashes: Bool, _ grid: () -> MTLTexture?
    ) {
        let field = swarmGrid.carriedLight
        guard (direction?.carriedLight ?? 0) > 0 else { return field.rest() }
        guard whole.motion.x > 0, !lanes.isEmpty, let like = swarmGrid.tempers.like,
            let vote = pipelines.optional[.carriedVote],
            let cells = pipelines.optional[.carriedCells],
            pipelines.optional[.carriedParticles] != nil, field.make(device, grid),
            field.isDue(whole.motion.x)
        else { return }
        field.encode(
            encoder, (vote, cells), whole, after: lanes, flash: flashes ? swarmGrid.flash : nil,
            fallback: like, asTheyLie: lanes[3].y > 0)
    }
}
