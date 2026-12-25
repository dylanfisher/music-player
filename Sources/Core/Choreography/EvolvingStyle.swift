import Analysis

/// A style that evolves instead of choosing (plan item 25, slice 1, ADR 0452). The director
/// keeps a genome, the look's number genes (`Tune.genes` but the axes), and on each phrase's
/// downbeat moves several of them on along a direction it keeps for some phrases
/// (`StyleHeading`). Then it draws `mutations` candidates, each moving one other gene by a
/// small step, and takes the one furthest from where the genome has lately been and nearest the
/// sharpness the music asks for; it eases there over `easeBars`. Evolving Style lays the genome over the
/// panel's numbers, that share of the way, as the base the director moves its values around
/// (rule 7). The relays carry the formations (`ShapeRelay`) and the camera and orbs
/// (`CameraOrbsRelay`).
///
/// The randomness is the style's own, seeded from the play's seed (`Director.trackSeed`, a new
/// one each play), so one seed gives one evolution and a track played twice goes two ways. The
/// genome isn't reset by a new track, so an album is one journey. At Evolving Style 0 nothing
/// is drawn or laid over, and every value is the old one, bit for bit (rule 2).
struct EvolvingStyle {
    /// The candidates drawn on a phrase's downbeat.
    static let mutations = 4
    /// A step's size, as a share of its gene's band, from quiet music to the most intense.
    static let step: ClosedRange<Double> = 0.06...0.18
    /// A drop's one large mutation: this many genes, each by this share of its band.
    static let dropGenes = 3
    static let dropStep = 0.35
    /// The bars a change of genome eases over.
    static let easeBars: Float = 4
    /// The genomes remembered, a phrase apart, that a candidate is to be far from.
    static let remembered = 8
    /// The genes that make a hard edge (against mush, rule 4): the formed share, the
    /// formation's light, the filaments, the focal shell, the edge band and the fine structure.
    static let sharpGenes: [Tune] = [
        .shapeShare, .formationLight, .filaments, .focalShell, .edgeBand, .fineStructure,
    ]
    /// The sharpness floor from music that isn't sharp to the sharpest (ADR 0426).
    static let floor: ClosedRange<Double> = 0.5...0.75
    /// How far above the floor the aim sits in a build, and below it in a breakdown, as the
    /// share of the floor's headroom: a build tightens and a breakdown loosens.
    static let aimAbove: (build: Double, plain: Double, breakdown: Double) = (0.6, 0.3, 0)
    /// How much a candidate's distance from the aim weighs against its distance from where
    /// the genome has been.
    static let aimWeight = 1.0
    /// Homes (against mush, rule 7, ADR 0453): within this distance of a home the genome
    /// wanders freely; beyond it from every home, the pull toward the nearest grows over
    /// `homePhrases` phrases to `homeWeight`, weighed as `aimWeight` is.
    static let homeRadius = 0.25
    static let homePhrases = 2.0
    static let homeWeight = 1.0

    /// The seed the random was drawn from, the play's.
    private(set) var seed: UInt32?
    private var random = SeededRandom(seed: 0)
    /// The genome eased from and to, and the director's seconds the ease started at; nil
    /// before Evolving Style first takes a phrase.
    private(set) var from: LookGenes?
    private(set) var to: LookGenes?
    private var startedAt: Float = 0
    private var length: Float = 1
    /// The genomes taken, newest last, up to `remembered`.
    private(set) var recent: [LookGenes] = []
    /// The section's kind at the last phrase, so a drop's first phrase is known.
    private var lastKind: SongSection.Kind?
    /// The plan's section at the last phrase, so a section's first phrase is known.
    private var lastSection: Int?
    /// The genome each section opened with, by its root's index (its own where it returns to
    /// none), the play's; a section that returns eases back to it (ADR 0453).
    private(set) var opened: [Int: LookGenes] = [:]
    /// The phrases in a row the genome has been further than `homeRadius` from every home.
    private(set) var away = 0
    /// The direction several genes move in together (ADR 0585), and its own random; nil before
    /// the first phrase that takes one, and at Shared Drift 0.
    private(set) var heading: StyleHeading?
    private var headings = SeededRandom(seed: 0)
    /// The formations' relay (ADR 0454).
    var relay = ShapeRelay()
    /// The camera's and the orbs' relay (ADR 0456), which `relay.isOn` turns off with it.
    var steps = CameraOrbsRelay()
    /// Whether playback is paused, and the drift on its own clock while it is, nil when not
    /// drifting; the ease back to the genome above once it ends (ADR 0455).
    var paused = false
    var drift: PausedDrift?
    var snap: Snap?
    /// While the drift or the snap shows, the panel's values with the style's own genome laid
    /// over them, which the orchestrator's wanderers step on, so the drift leaves no trace in
    /// them once it has eased out; nil otherwise.
    var underneath: TuningValues?

    /// What the music is on a phrase's downbeat.
    struct Music {
        var energy: Float
        var sharpness: Float
        var kind: SongSection.Kind?
        var barSeconds: Float
        /// The plan's section and the earlier one it returns to, nil without a map.
        var section: Int? = nil
        var root: Int? = nil
        /// How calm the music is, 0 to 1, and Shared Drift.
        var calm: Double = 0
        var drift: Double = 0
    }

    /// The genome on screen at the director's `seconds`, nil before the first phrase.
    func shown(at seconds: Float) -> LookGenes? {
        guard let from, let to else { return nil }
        let share = Double(LookEase.share((seconds - startedAt) / length, slow: true))
        return share >= 1 ? to : LookGenes.between(from, to, share: share)
    }

    /// Takes a phrase's downbeat at the director's `seconds`: the first starts the genome
    /// from `start`, the look on screen; each after it mutates, with the play's `seed`, pulled
    /// toward the nearest of `homes`, the kept looks near the music, once away from them all.
    /// A section's first phrase where it returns to one that opened on a genome eases back to
    /// that genome instead.
    mutating func phrase(
        start: LookGenes, music: Music, seconds: Float, seed: UInt32, homes: [LookGenes] = []
    ) {
        if self.seed != seed {
            self.seed = seed
            random = SeededRandom(seed: seed)
            (opened, lastSection) = ([:], nil)
            (headings, heading) = (SeededRandom(seed: seed ^ 0x2F6B_90E3), nil)
        }
        let now = shown(at: seconds) ?? start
        let entered = music.section.flatMap { $0 == lastSection ? nil : music.root ?? $0 }
        defer {
            (lastKind, lastSection) = (music.kind, music.section)
            if let entered, let to, opened[entered] == nil || music.root != nil {
                opened[entered] = to
            }
        }
        guard to != nil else {
            (from, to, recent) = (now, now, [now])
            return
        }
        if music.root != nil, let entered, let earlier = opened[entered] {
            heading = nil
            take(earlier, from: now, at: seconds, music: music)
            return
        }
        let drop = music.kind == .drop && lastKind != .drop
        if music.drift <= 0 { heading = nil }
        let headed = head(from: now, homes: homes, music: music)
        guard
            let next = Self.mutation(
                of: headed ?? now, recent: recent, away: &away, homes: homes,
                floor: Self.floor(sharpness: music.sharpness),
                aim: Self.aim(sharpness: music.sharpness, kind: music.kind),
                step: Self.stepSize(energy: music.energy), drop: drop,
                without: heading?.genes ?? [], random: &random) ?? headed
        else { return }
        take(next, from: now, at: seconds, music: music)
    }

    /// `now` moved a phrase along the heading, a new one drawn where the last has run out; nil
    /// at Shared Drift 0.
    private mutating func head(
        from now: LookGenes, homes: [LookGenes], music: Music
    ) -> LookGenes? {
        guard music.drift > 0 else { return nil }
        let floor = Self.floor(sharpness: music.sharpness)
        let step = Self.stepSize(energy: music.energy) * min(music.drift, 1)
        if heading.map({ $0.phrases <= 0 }) ?? true {
            heading = StyleHeading.drawn(
                from: now, recent: recent, homes: homes, pull: Self.pull(away, homes), floor: floor,
                aim: Self.aim(sharpness: music.sharpness, kind: music.kind), step: step,
                calm: music.calm, random: &headings)
        }
        heading?.phrases -= 1
        return heading?.moved(now, step: step, calm: music.calm, floor: floor)
    }

    /// The mutation taken from `now`: `mutations` candidates drawn from `random`, each moving
    /// one gene by `step` of its band (`drop`: `dropGenes` genes by `dropStep`), with one more
    /// toward the nearest of `homes` once `away` (counted here) says the genome has been
    /// away from them all; the pick of them by `pick`, nil when none is taken. The genes in
    /// `without` stay as they are: a heading moves them.
    static func mutation(
        of now: LookGenes, recent: [LookGenes], away: inout Int, homes: [LookGenes],
        floor: Double, aim: Double, step: Double, drop: Bool, without: Set<Tune> = [],
        random: inout SeededRandom
    ) -> LookGenes? {
        if !homes.isEmpty {
            away = homes.contains { distance(now, $0) <= homeRadius } ? 0 : away + 1
        }
        let pull = pull(away, homes)
        let numbers =
            without.isEmpty ? Tune.styleGenes : Tune.styleGenes.filter { !without.contains($0) }
        var candidates: [LookGenes] = []
        for _ in 0..<mutations {
            candidates.append(
                drop
                    ? mutated(now, genes: dropGenes, of: numbers, step: dropStep, &random)
                    : mutated(now, genes: 1, of: numbers, step: step, &random))
        }
        // Pulled, one more candidate steps toward the nearest home: four random moves rarely
        // touch the few genes that are off it, so a score alone pulls weakly.
        if pull > 0, let home = homes.min(by: { distance(now, $0) < distance(now, $1) }) {
            candidates.append(homeward(now, home, step: step, of: numbers))
        }
        return pick(
            candidates, current: now, recent: recent, floor: floor, aim: aim, homes: homes,
            pull: pull)
    }

    /// How strongly the nearest of `homes` pulls after `away` phrases away from them all.
    static func pull(_ away: Int, _ homes: [LookGenes]) -> Double {
        homes.isEmpty ? 0 : homeWeight * min(Double(away) / homePhrases, 1)
    }

    /// Eases from `now` to `next` over `easeBars`, starting at `seconds`, and remembers it.
    private mutating func take(
        _ next: LookGenes, from now: LookGenes, at seconds: Float, music: Music
    ) {
        (from, to, startedAt) = (now, next, seconds)
        length = Self.easeBars * music.barSeconds
        recent = Array((recent + [next]).suffix(Self.remembered))
    }

    /// The step's share of a band at `energy`, 0 to 1.
    static func stepSize(energy: Float) -> Double {
        step.lowerBound + (step.upperBound - step.lowerBound) * Double(min(max(energy, 0), 1))
    }

    /// The floor at the music's `sharpness`, 0 to 1.
    static func floor(sharpness: Float) -> Double {
        floor.lowerBound
            + (floor.upperBound - floor.lowerBound) * Double(min(max(sharpness, 0), 1))
    }

    /// The sharpness a candidate is scored against: above the floor, more in a build, at it
    /// in a breakdown.
    static func aim(sharpness: Float, kind: SongSection.Kind?) -> Double {
        let floor = floor(sharpness: sharpness)
        let above =
            switch kind {
            case .build: aimAbove.build
            case .breakdown: aimAbove.breakdown
            default: aimAbove.plain
            }
        return floor + (1 - floor) * above
    }

    /// The candidate taken: of those not under the floor, or under it but no looser than
    /// `current` (when one loosens another must tighten), the furthest from `recent` less
    /// its distance from `aim` and `pull` times its distance from the nearest of `homes`; nil
    /// when every one is under the floor and looser.
    static func pick(
        _ candidates: [LookGenes], current: LookGenes, recent: [LookGenes], floor: Double,
        aim: Double, homes: [LookGenes] = [], pull: Double = 0
    ) -> LookGenes? {
        let held = sharpness(current)
        var best: (genes: LookGenes, score: Double)?
        for candidate in candidates {
            let sharp = sharpness(candidate)
            guard sharp >= floor || sharp >= held else { continue }
            let far = recent.map { distance(candidate, $0) }.min() ?? 0
            var score = far - aimWeight * abs(sharp - aim)
            if pull > 0, let home = homes.map({ distance(candidate, $0) }).min() {
                score -= pull * home
            }
            if best.map({ score > $0.score }) ?? true { best = (candidate, score) }
        }
        return best?.genes
    }

    /// `genes` with the one of `numbers` furthest from `home`, as a share of its band, moved
    /// `step` of its band toward it, or onto it where it is nearer than that.
    static func homeward(
        _ genes: LookGenes, _ home: LookGenes, step: Double, of numbers: [Tune]
    ) -> LookGenes {
        let gap = { (tune: Tune) in abs(place(home[tune], of: tune) - place(genes[tune], of: tune))
        }
        guard let tune = numbers.max(by: { gap($0) < gap($1) }), gap(tune) > 0 else { return genes }
        let share = min(step / gap(tune), 1)
        return genes.with(tune, genes[tune] + share * (home[tune] - genes[tune]))
    }

    /// How hard an edge `genes` make, 0 to 1: the mean of the sharp genes' places in their
    /// bands.
    static func sharpness(_ genes: LookGenes) -> Double {
        sharpGenes.map { place(genes[$0], of: $0) }.reduce(0, +) / Double(sharpGenes.count)
    }

    /// How far apart two genomes are: the root of the summed squares of each number gene's
    /// difference as a share of its band.
    static func distance(_ a: LookGenes, _ b: LookGenes) -> Double {
        var sum = 0.0
        for tune in Tune.styleGenes {
            let gap = place(a[tune], of: tune) - place(b[tune], of: tune)
            sum += gap * gap
        }
        return sum.squareRoot()
    }

    /// `value`'s place in `tune`'s band, 0 to 1, or past it for a value the panel holds
    /// outside the band.
    static func place(_ value: Double, of tune: Tune) -> Double {
        guard case .number(let band) = tune.gene else { return 0 }
        return (value - band.lowerBound) / (band.upperBound - band.lowerBound)
    }

    /// `genes` with `count` of `numbers`, each drawn once, moved by `step` of its band.
    private static func mutated(
        _ genes: LookGenes, genes count: Int, of numbers: [Tune], step: Double,
        _ random: inout SeededRandom
    ) -> LookGenes {
        var pool = numbers
        var next = genes
        for _ in 0..<count {
            let tune = pool.remove(at: min(Int(random.next() * Float(pool.count)), pool.count - 1))
            next = LookAudition.moved(next, tune, step, &random)
        }
        return next
    }
}

extension Director {
    /// Takes a phrase's downbeat for the evolving style, at Evolving Style from `base`; none
    /// at 0, in the audition, nor while playback is paused (ADR 0455). Out of line, so
    /// `onBeat`'s frame stays small.
    @inline(never) mutating func evolveStyle(base: TuningValues) {
        guard base.float(.evolvingStyle) > 0, !looks.auditioned, !style.paused else { return }
        // With the switch off, or the map not covering the position, the director is the live
        // one: no section, no root.
        let plan = wasPlanning ? plan : nil
        let section = plan.flatMap { plan in
            plan.map.sections.indices.contains(plan.section) ? plan.section : nil
        }
        let kind = section.flatMap { plan?.map.sections[$0].kind }
        let start = LookGenes.of(base, look: looks.look)
        var music = EvolvingStyle.Music(
            energy: intensity.value,
            sharpness: FocalShell.sharpness(
                hardness: shown.hardness, calm: shown.calm,
                onsets: intensity.onsetRate * clock.beatSeconds),
            kind: kind, barSeconds: Float(Director.barBeats) * clock.beatSeconds)
        (music.calm, music.drift) = (Double(shown.calm), Double(base.float(.sharedDrift)))
        if let section, let plan, plan.roots.indices.contains(section) {
            (music.section, music.root) = (section, plan.roots[section])
        }
        // A home is a promoted look near the music, its numbers over the genome's axes.
        let homes = promotedNear().map { home in
            home.numbers.reduce(start) { $0.with($1.key, $1.value) }
        }
        style.phrase(start: start, music: music, seconds: seconds, seed: trackSeed, homes: homes)
    }

    /// `base` with the evolving genome on screen laid over it (ADR 0452), or the paused
    /// drift's or the ease back from it (ADR 0455), each number gene
    /// moved Evolving Style of the way to the genome's, as the base the director moves its
    /// values around (rule 7). At 0, in the audition, or before the first phrase, `base` as
    /// it is.
    package func evolvedNumbers(over base: TuningValues) -> TuningValues {
        let weight = Double(base.float(.evolvingStyle))
        guard weight > 0, !looks.auditioned, let genome = style.onScreen(at: seconds) else {
            return base
        }
        return Self.laid(genome, over: base, weight: weight)
    }

    /// `base` with each number gene moved `weight` of the way to `genome`'s, those that move
    /// together further with Shared Drift (`StyleHeading.weight`).
    static func laid(_ genome: LookGenes, over base: TuningValues, weight: Double) -> TuningValues {
        var values = base
        let together = StyleHeading.weight(weight, drift: base[.sharedDrift])
        for tune in Tune.styleGenes {
            let share = SharedDrift.tunes.contains(tune) ? together : weight
            values[tune] = base[tune] + share * (genome[tune] - base[tune])
        }
        return values
    }
}
