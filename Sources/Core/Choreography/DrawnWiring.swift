import Analysis
import Foundation

/// What the slower readings of the music move, drawn per track (plan entry 4aa C, ADR 0587), as
/// `DrumVerbs` draws what each drum does. The mids' level, the highs' level and the reverb each
/// move one quality of the flock, drawn from the track's seed among the few that suit the
/// reading and kept for the whole track, so it can be learned by eye. No two readings share
/// one. The director's old wiring, the mids on the stirring's scale, the highs on the streaks
/// and the reverb on the trails, is one of the draws. Each quality is values the director
/// already directs, within their ranges, and none is a hit's strength, the exposure or the hue.
///
/// While a reading has a quality, the wanderers of its values stand down (rules 12 and 13),
/// and it gives way itself to what holds the picture, an acid line and a synth swell, which
/// move some of them. At Drawn Wiring 0 the old wiring stands, to the bit. Values in, values out.
struct DrawnWiring {
    enum Reading: Int, CaseIterable { case mids, highs, reverb }
    /// What a reading may move, each toward its high end as the reading rises.
    enum Target: Int, CaseIterable {
        /// The stirring's scale: broad streams to fine ones.
        case flow
        /// The tracers' share and their length: clean points to many fine lines.
        case lines
        /// The slow trails' length.
        case trails
        /// The orbs' turn, and in the forms the dense parts' drag let go: tangled clumps to
        /// smooth, combed streams.
        case turn
    }

    /// The qualities that suit `reading`, the old wiring's first. The lines and the turn show in
    /// the most looks, so every draw has one of them.
    static func suits(_ reading: Reading) -> [Target] {
        switch reading {
        case .mids: [.flow, .turn, .lines]
        case .highs: [.lines, .turn]
        case .reverb: [.trails, .turn, .lines]
        }
    }

    /// Every way to give each reading a quality of its own, by `Reading`'s order.
    static let draws: [[Target]] = Reading.allCases.reduce([[]]) { drawn, reading in
        drawn.flatMap { taken in
            suits(reading).filter { !taken.contains($0) }.map { taken + [$0] }
        }
    }

    /// The octaves each value moves by either way at a reading's ends. A finer stirring is a
    /// little darker, so its reach is the old wiring's.
    static let flowOctaves: Float = 0.4
    static let lineOctaves: Float = 2
    static let streakOctaves: Float = 0.4
    static let trailOctaves: Float = 1
    static let turnOctaves: Float = 1.2
    /// The share of the dense parts' drag a whole turn lets go.
    static let undrag: Float = 0.7
    /// The most tracers a reading brings: more run together into a veil.
    static let mostLines: Float = 0.15
    /// How much less the turn moves on calm music (rule 6).
    static let calmed: Float = 0.5
    /// How hard music is, 0 to 1, from which a reading raises the turn no more.
    static let hardest: Float = 0.6
    /// The seconds a quality follows its reading over, and changes hands over at a new track.
    static let easeSeconds: Float = 0.8
    static let handoverSeconds: Float = 4
    private static let salt: UInt32 = 0x0587_3C19

    /// Each reading's quality, by `Reading`'s order.
    private(set) var targets = draws[0]
    private var seed: UInt32?
    /// How far each quality is a reading's now, 0 to 1, and where the reading has it, -1 to 1,
    /// by `Target`'s order.
    private var shares = SIMD8<Float>.zero
    private var places = SIMD8<Float>.zero

    /// The qualities `seed` draws for the readings, by `Reading`'s order.
    static func drawn(seed: UInt32) -> [Target] {
        var random = SeededRandom(seed: seed ^ salt)
        return draws[min(Int(random.next() * Float(draws.count)), draws.count - 1)]
    }

    func target(_ reading: Reading) -> Target { targets[reading.rawValue] }
    /// How far `target` is a reading's now, 0 to 1.
    func share(_ target: Target) -> Float { shares[target.rawValue] }
    /// The share of its wander the director's wanderer `index` keeps now: less where it
    /// wanders a value a reading has, the orbs' turn, the stirring's scale or the streaks.
    func free(_ index: Int) -> Float {
        switch index {
        case 4: 1 - share(.turn)
        case 6: 1 - share(.flow)
        case 7: 1 - share(.lines)
        default: 1
        }
    }
    /// The share of the old wiring that stands now, the mids on the stirring's scale, the highs
    /// on the streaks and the reverb on the trails.
    private(set) var old: Float = 1
    /// The panel's marker: how far the furthest reading has its quality from the middle.
    var marker: Float {
        Target.allCases.reduce(0) { max($0, abs(places[$1.rawValue]) * share($1)) }
    }

    /// Steps `dt` with the `readings`, each -1 to 1, by `Reading`'s order, under `lever`, for
    /// the track of `seed`; true as a new track's qualities are drawn. One not `heard`, 0 for
    /// 1, leaves its quality to the wanderers, which would otherwise stand still.
    mutating func step(
        _ readings: SIMD3<Float>, heard: SIMD3<Float> = .one, seed: UInt32, lever: Float, dt: Float
    ) -> Bool {
        let isNew = lever > 0 && seed != self.seed
        if isNew { (self.seed, targets) = (seed, Self.drawn(seed: seed)) }
        let (ease, handover) = (
            SongCues.share(dt, Self.easeSeconds), SongCues.share(dt, Self.handoverSeconds)
        )
        for target in Target.allCases {
            let lane = target.rawValue
            let reading = targets.firstIndex(of: target)
            let aim = reading.map { lever * heard[$0] } ?? 0
            shares[lane] += (aim - shares[lane]) * handover
            if abs(shares[lane] - aim) < 1e-3 { shares[lane] = aim }
            // One let go keeps its place as its share eases out.
            guard let reading, heard[reading] > 0 else { continue }
            places[lane] += (min(max(readings[reading], -1), 1) - places[lane]) * ease
        }
        old += (1 - lever - old) * handover
        if abs(old - (1 - lever)) < 1e-3 { old = 1 - lever }
        return isNew
    }

    /// Moves `direction`'s values to where the readings have them over the panel's `base`,
    /// less `giveWay`, on music `calm` and `hard`, 0 to 1.
    func apply(
        to direction: inout Direction, base: TuningValues, giveWay: Float, acid: Float,
        cells: Float, calm: Float, hard: Float
    ) {
        let open = 1 - min(max(giveWay, 0), 1)
        /// Where the quality stands, by its share.
        func place(_ target: Target) -> Float { places[target.rawValue] * share(target) * open }
        func scaled(_ value: Float, _ octaves: Float, _ tune: Tune) -> Float {
            octaves == 0 ? value : Self.kept(value * exp2(octaves), in: tune)
        }
        let flow = place(.flow) * (1 - min(max(direction.swell, acid, 0), 1))
        direction.flowScale = scaled(direction.flowScale, Self.flowOctaves * flow, .flowScale)
        let lines = place(.lines)
        if direction.tracers < Self.mostLines {
            direction.tracers = min(
                direction.tracers * exp2(Self.lineOctaves * lines), Self.mostLines)
        }
        direction.streakFrames = scaled(
            direction.streakFrames, Self.streakOctaves * lines, .streakFrames)
        let trails = Self.trailOctaves * place(.trails)
        direction.ambience.trailSeconds = scaled(
            direction.ambience.trailSeconds, trails, .slowTrailSeconds)
        direction.trailSpeed = scaled(direction.trailSpeed, trails, .trailSpeed)
        let turned = (1 - Self.calmed * min(max(calm, 0), 1)) * place(.turn)
        // Harder music only turns slower than its own, and keeps its drag: a faster flock took up to
        // a third off a kick's rise in speed.
        let soft = 1 - min(max(hard, 0) / Self.hardest, 1)
        let turn = turned > 0 ? turned * soft : turned
        direction.orbSpin = scaled(direction.orbSpin, Self.turnOctaves * turn, .orbSpin)
        // Density Drag, which the orchestrator wanders, is held at the middle of what that takes
        // it over on this music, and let go from there.
        let held = share(.turn) * open * (1 - min(max(cells, 0), 1)) * soft
        guard held > 0, base.float(.densityDrag) > 0 else { return }
        let middle = Self.kept(
            base.float(.densityDrag) * Self.drag.middle(calm: calm, hard: hard), in: .densityDrag)
        let now = direction.orchestrated.densityDrag
        direction.orchestrated.densityDrag =
            now + (middle * (1 - Self.undrag * max(turn, 0)) - now) * held
    }

    private static let drag = ParameterOrchestrator.spec(.densityDrag)

    private static func kept(_ value: Float, in tune: Tune) -> Float {
        min(max(value, Float(tune.range.lowerBound)), Float(tune.range.upperBound))
    }
}

extension ParameterOrchestrator {
    /// `tune`'s row of the table.
    fileprivate static func spec(_ tune: Tune) -> Spec {
        guard let spec = specs.first(where: { $0.tune == tune }) else {
            preconditionFailure("\(tune) isn't orchestrated")
        }
        return spec
    }
}

extension ParameterOrchestrator.Spec {
    /// The middle of the factors the value wanders over on music this `calm` and `hard`.
    fileprivate func middle(calm: Float, hard: Float) -> Float {
        func middle(_ range: ClosedRange<Float>) -> Float {
            (range.lowerBound + range.upperBound) / 2
        }
        let calm = calm * (1 - 0.5 * hard)
        let whole = max(calm + hard, 1)
        return middle(neutralFactor)
            + ((middle(calmFactor) - middle(neutralFactor)) * calm
                + (middle(hardFactor) - middle(neutralFactor)) * hard) / whole
    }
}

extension Director {
    /// Moves what this track's readings move (`DrawnWiring`), on `direction`, after the space's
    /// answer has read the reverb.
    @inline(never) mutating func stepWiring(
        _ direction: inout Direction, isTapped: Bool, _ base: TuningValues, _ dt: Float
    ) {
        // A track with no map, or no sure reverb, has none.
        let heard: SIMD3<Float> =
            isTapped ? SIMD3(1, 1, spaceAnswer.wetness == 0 ? 0 : 1) : .zero
        if wiring.step(
            SIMD3(2 * mids.value - 1, 2 * highs.value - 1, spaceAnswer.wetness), heard: heard,
            seed: trackSeed, lever: min(base.float(.drawnWiring), 1), dt: dt)
        {
            note(
                "this track's wiring: "
                    + zip(DrawnWiring.Reading.allCases, wiring.targets)
                    .map { "\($0) to \($1)" }.joined(separator: ", "))
        }
        wiring.apply(
            to: &direction, base: base, giveWay: heldShare(direction, field: 0),
            acid: acidRise.texture, cells: looks.cells.presence, calm: shown.calm,
            hard: shown.hardness)
        direction.wiring = wiring.marker
        ambience.trailWander = 1 - wiring.share(.trails)
    }
}
