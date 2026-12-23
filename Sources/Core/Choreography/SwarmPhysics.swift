import Analysis
import Foundation

/// What the kind of part a song is in asks of the swarm's own physics (ADR 0259): how much
/// noise the steering gets against its alignment, how long the slime trail remembers, and how
/// much the dense cells and the planets' gravity act. Values in, values out: the director gives
/// it each step's section kind and the music's state, and the renderer multiplies what it
/// returns by the panel's values, so a value of 0 on the panel turns each effect off whatever
/// the part asks.
///
/// The noise is held against the alignment, as in a flock's phase transition, at the point
/// where the flock is just ordered: a main part wanders around it, so the picture flickers
/// between cohesive and loose; a breakdown goes well past it, toward chaos; a build goes well
/// under it and aligns harder, so the flock is as ordered as it gets when the drop lands and
/// it snaps.
package struct SwarmPhysics {
    /// The kind of part the swarm is in, from the song's map or, live, from the cues.
    package enum Mood: String, CaseIterable {
        case main, drop, breakdown, build, calm

        /// What the mood asks for: the noise against the transition's (1 at it), the alignment
        /// it is multiplied by, the seconds the slime trail lasts and how hard it is followed,
        /// and the shares of the dense cells' and the gravity's force.
        package var target: Frame {
            switch self {
            case .main:
                Frame(
                    noise: 1, alignment: 1, slimeSeconds: 3, slime: 0.3, cells: 1, gravity: 0.4,
                    wave: 1)
            case .drop:
                Frame(
                    noise: 0.6, alignment: 1, slimeSeconds: 0.8, slime: 0.1, cells: 1.2, gravity: 0,
                    wave: 1.2)
            case .breakdown:
                Frame(
                    noise: 2.5, alignment: 0.4, slimeSeconds: 6, slime: 1, cells: 0.3, gravity: 1,
                    wave: 0.7)
            case .build:
                Frame(
                    noise: 0.15, alignment: 6, slimeSeconds: 4, slime: 0.2, cells: 0, gravity: 0,
                    wave: 0.85)
            case .calm:
                Frame(
                    noise: 1.6, alignment: 0.8, slimeSeconds: 8, slime: 1, cells: 0.2,
                    gravity: 0.8, wave: 0)
            }
        }
    }

    /// One step's values, which `Direction` carries.
    package struct Frame: Equatable {
        /// The noise against the phase transition's, 1 at it, over 1 chaos and under 1 order.
        package var noise: Float = 1
        /// What the alignment is multiplied by.
        package var alignment: Float = 1
        /// How long the slime trail lasts, in seconds, to fall to 1/e.
        package var slimeSeconds: Float = 3
        /// How hard the slime is followed against the panel's value: a breakdown and a calm
        /// part follow it, a main part and a drop, which need their clumps, barely.
        package var slime: Float = 0.3
        /// The shares of the dense cells' escape and of the planets' gravity at their panel
        /// values, 0 to 1.2.
        package var cells: Float = 1
        package var gravity: Float = 0.4
        /// How much the excitation waves are in, 0 to 1.2, and the multi-species life, 0 to 1,
        /// eased.
        package var wave: Float = 1
        package var species: Float = 0
        /// The share of the noise that circles, 0 to 1, eased: a particle's heading turning
        /// about a circle of its own, which disorders the flock without spreading it, for hard
        /// music, where a wandering heading walks it apart.
        package var circling: Float = 0
        /// Local Order as the mood sets it in the track's range, -2 to 2, eased, which the
        /// director gives only under Flock Order (`FlockOrder.localOrder`).
        package var localOrder: Float = 0
        /// How many times over the filaments' field has turned (`FreeFilaments`), 0 for one
        /// that stands: it only grows, by `SwarmPhysics.turnRate`, but for Filaments tear at 0.
        package var filamentTurn: Float = 0
        package var mood = Mood.main

        package static let neutral = Frame()

        /// This frame `fade` of the way in from a share of 1 each, 0 for the species and the
        /// circling, as the director eases its values in from its start.
        func easedIn(_ fade: Float) -> Frame {
            func easeIn(_ value: Float) -> Float { 1 + fade * (value - 1) }
            return Frame(
                noise: easeIn(noise), alignment: easeIn(alignment), slimeSeconds: slimeSeconds,
                slime: easeIn(slime), cells: easeIn(cells), gravity: easeIn(gravity),
                wave: easeIn(wave), species: species * fade, circling: circling * fade,
                localOrder: localOrder * fade, filamentTurn: filamentTurn, mood: mood)
        }
    }

    /// What one step knows of the music.
    package struct Moment {
        /// The map's kind of the part, nil with no map.
        package var kind: SongSection.Kind?
        /// Live: a breakdown the cues found, the build's preparation, 0 to 1, and the track's
        /// calm.
        var isBreakdown: Bool
        package var build: Float
        package var calm: Float
        package var isIdle: Bool
        package var beatSeconds: Float
        package var dt: Float
        /// Current intensity/drive, 0 to 1, distinct-band richness across low/mid/high, and
        /// whether a macro-event holds the flock.
        var drive: Float = 0
        var distinctBands: Float = 0
        var macroActive: Bool = false
        /// The track's hardness, 0 to 1.
        package var hardness: Float = 0
        /// The calm the body behaves as under Slow Body (`BodyPace.calm`), at least `calm`.
        var carried: Float = 0
    }

    /// The share of the build's preparation from which the live build counts as a build.
    static let buildFrom: Float = 0.3
    /// How far the noise at the transition wanders, as a share, and its period in seconds.
    package static let wander: Float = 0.35
    static let wanderSeconds: Float = 23
    /// How far a main part's waves wander, and over how many seconds.
    static let waveWander: Float = 0.3
    static let waveWanderSeconds: Float = 37
    /// The hardness over which the noise comes to circle, none at the bottom to all at the
    /// top: techno, 0.75, nearly all, hard techno all, and a track not yet heard, 0.4, none.
    static let circlingHardness: ClosedRange<Float> = 0.5...0.8
    /// The beats a change of mood eases over, and the fewest seconds.
    static let easeBeats: Float = 2
    static let easeLeast: Float = 1
    /// The calm's share past which the track's mood is calm whatever the part.
    static let calmFrom: Float = 0.5
    /// How much more noise a main part gets at full species life (ADR 0470): there the flow
    /// gathers the flock onto bright walls round dark cells, and the species sharpen them;
    /// 1.3 times the noise breaks the walls into a faint, moving cellular hint without a fog.
    static let foamNoise: Float = 0.3
    /// How fast the filaments' field turns, in turns a second: calm or quiet music's, which
    /// moves a sheet by about its own width in a few seconds, and hard, driving music's.
    static let turnRates: ClosedRange<Float> = 0.02...0.09

    /// How much of the foam's cut the forces that hold particles on the cell walls give way
    /// to, 0 to 1 at full species life: Flock Order's lower noise and Density Drag's slowing in
    /// the dense walls rebuild the foam (ADR 0470's amendment).
    package static func foamShare(species: Float) -> Float { min(max(species, 0), 1) }

    /// The turns a second `moment` gives the filaments' field: more the harder the music
    /// drives, the least on calm music, none with nothing playing.
    static func turnRate(_ moment: Moment) -> Float {
        guard !moment.isIdle else { return 0 }
        let driven = min(max(moment.drive, 0), 1) * (1 - min(max(moment.calm, 0), 1))
        return turnRates.lowerBound + (turnRates.upperBound - turnRates.lowerBound) * driven
    }

    package private(set) var frame = Frame.neutral
    /// Filaments tear, which multiplies the turning; 0 stands the field.
    var tearing: Float = 1
    private var turnRate: Float = 0
    /// The build's order a hard look holds outside a build, stepped by the director first.
    var order = LookOrder()
    private var seconds: Float = 0

    /// Starts over for a new track: the values ease from where they were.
    package mutating func reset() { seconds = 0 }

    /// How distinct the three band groups (low, mid, high) are in `bands`, 0 to 1: high when at
    /// least two groups carry strong energy with clear contrast between groups.
    static func distinctBands(_ bands: SIMD16<Float>, isTapped: Bool) -> Float {
        guard isTapped else { return 0 }
        var means = SIMD3<Float>.zero
        for (slot, group) in Orbs.groups.enumerated() {
            var sum: Float = 0
            for index in group { sum += min(max(bands[index], 0), 1) }
            means[slot] = sum / Float(group.count)
        }
        // The middle of three is their sum less the largest and the smallest.
        let second = means.sum() - means.max() - means.min()
        let spread = means.max() - means.min()
        return TrackCharacter.smooth(second, 0.12...0.45)
            * TrackCharacter.smooth(spread, 0.06...0.28)
    }

    /// The mood of `moment`: the map's kind where it has one, the cues' where it has none.
    package static func mood(of moment: Moment) -> Mood {
        if moment.calm >= calmFrom && !moment.isBreakdown { return .calm }
        if let kind = moment.kind {
            switch kind {
            case .build: return .build
            case .breakdown: return .breakdown
            case .drop: return .drop
            case .intro, .outro: return .calm
            case .main: return .main
            }
        }
        if moment.isBreakdown { return .breakdown }
        return moment.build >= buildFrom ? .build : .main
    }

    /// The frame for `moment`.
    package mutating func step(_ moment: Moment) -> Frame {
        seconds += moment.dt
        let mood = Self.mood(of: moment)
        var aim = mood.target
        // Main parts wander around the transition, so the flock tips between the two sides,
        // and their waves wander on a period of their own.
        if mood == .main {
            aim.noise *= 1 + Self.wander * sin(2 * .pi * seconds / Self.wanderSeconds)
            aim.wave *= 1 + Self.waveWander * sin(2 * .pi * seconds / Self.waveWanderSeconds)
        }
        // Species life comes in only for busy sections with distinct bands.
        if mood == .main || mood == .drop, !moment.isIdle, !moment.macroActive {
            aim.species =
                TrackCharacter.smooth(moment.drive, 0.4...0.75)
                * TrackCharacter.smooth(moment.distinctBands, 0.3...0.7)
        }
        if mood == .main { aim.noise *= 1 + Self.foamNoise * aim.species }
        // Hard music sits at the transition too, but tight, as its owner asked (ADR 0247):
        // its noise circles, more the harder it is, so the flock loses its order without
        // spreading, in every part but a breakdown, which loosens past the transition.
        if mood != .breakdown {
            aim.circling = TrackCharacter.smooth(moment.hardness, Self.circlingHardness)
        }
        // Slow Body (plan item 29) carries the calm's physics into a main part, by as much as
        // the haze's gate: a build, a drop and a breakdown keep their own.
        if mood == .main { aim = aim.toward(.calm, Self.carried(moment)) }
        // With nothing playing the physics rests at the transition.
        if moment.isIdle { aim = Mood.main.target }
        aim.localOrder = FlockOrder.localOrder(
            unit: FlockOrder.localOrder(moment.isIdle ? .main : mood), hardness: moment.hardness,
            calm: moment.calm)
        if mood == .main || mood == .drop, !moment.isIdle {
            aim = aim.ordered(
                order.share,
                localOrder: FlockOrder.localOrder(
                    unit: FlockOrder.localOrder(.build), hardness: moment.hardness,
                    calm: moment.calm))
        }
        let share = SongCues.share(
            moment.dt, max(Self.easeBeats * moment.beatSeconds, Self.easeLeast))
        frame.noise += (aim.noise - frame.noise) * share
        frame.alignment += (aim.alignment - frame.alignment) * share
        frame.slimeSeconds += (aim.slimeSeconds - frame.slimeSeconds) * share
        frame.slime += (aim.slime - frame.slime) * share
        frame.cells += (aim.cells - frame.cells) * share
        frame.gravity += (aim.gravity - frame.gravity) * share
        frame.wave += (aim.wave - frame.wave) * share
        frame.species += (aim.species - frame.species) * share
        frame.circling += (aim.circling - frame.circling) * share
        frame.localOrder += (aim.localOrder - frame.localOrder) * share
        turnRate += (Self.turnRate(moment) - turnRate) * share
        frame.filamentTurn =
            tearing > 0 ? frame.filamentTurn + tearing * turnRate * moment.dt : 0
        frame.mood = mood
        return frame
    }
}

extension SwarmPhysics {
    /// How far a main part takes the calm's physics under Slow Body: the haze's gate at the
    /// calm the body behaves as, beyond the music's own; 0 with no carried calm.
    static func carried(_ moment: Moment) -> Float {
        guard moment.carried > moment.calm else { return 0 }
        return TrackCharacter.smooth(moment.carried, Ambience.calmRange)
    }
}

extension SwarmPhysics.Frame {
    /// This frame `share` of the way to `mood`'s target in each value the moods set; 0 is this
    /// frame, bit for bit.
    func toward(_ mood: SwarmPhysics.Mood, _ share: Float) -> Self {
        guard share > 0 else { return self }
        let to = mood.target
        func mix(_ a: Float, _ b: Float) -> Float { a + (b - a) * share }
        var frame = self
        frame.noise = mix(noise, to.noise)
        frame.alignment = mix(alignment, to.alignment)
        frame.slimeSeconds = mix(slimeSeconds, to.slimeSeconds)
        frame.slime = mix(slime, to.slime)
        frame.cells = mix(cells, to.cells)
        frame.gravity = mix(gravity, to.gravity)
        frame.wave = mix(wave, to.wave)
        return frame
    }
}
