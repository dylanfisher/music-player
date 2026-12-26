import Analysis
import Foundation
import simd

/// A macro-event (ADR 0259): rarely, in an intro or in the bars before the largest planned
/// drop, the whole flock gathers into one shape and then lets go. It condenses into a tight
/// sphere or an uneven lump and explodes; it condenses into a sphere that divides into daughter
/// spheres and explodes; or it slowly aligns into an even lattice of small dense spheres and
/// bursts back into the swarm. The shader pulls each particle toward a target from its own
/// number (`FlockShaders`' `macroTarget`), so nothing is kept per particle.
///
/// It stays clear of what the song's plan holds. Before a drop it ends on the drop's own
/// burst, and adds none; elsewhere it starts only where no planned event comes within the
/// sequence and `SongPlan.liveBurstBeats` after it, and it holds back the director's live
/// bursts while it runs, so its release is the only one. Values in, values out: the director
/// gives it each step's beat and the seed's random.
package struct MacroEvents {
    package enum Kind: Int, CaseIterable {
        case sphere, block, split, grid
        /// A drop's moves only (`DropMove`): the flock thrown into clumps that fly apart and
        /// slam back together, a ball of bands whose count jumps on each beat, and a ball a
        /// front travels through, ringing behind it.
        case shatter, bands, shockwave

        /// The kinds a sequence of its own picks among: not a drop's.
        static let sequences: [Kind] = [.sphere, .block, .split, .grid]

        package var name: String {
            switch self {
            case .sphere: "condense to a sphere"
            case .block: "condense to a lump"
            case .split: "divide into daughter spheres"
            case .grid: "align into small spheres"
            case .shatter: "shatter and slam back"
            case .bands: "pack into bands"
            case .shockwave: "ring with a shockwave"
            }
        }

        /// The beats it gathers over, holds, divides over (a split only) and holds again before
        /// its release.
        var gatherBeats: Float {
            switch self {
            case .grid: 16
            default: 8
            }
        }
        var holdBeats: Float { self == .split ? 2 : 4 }
        var divideBeats: Float { self == .split ? 4 : 0 }
        var settleBeats: Float { self == .split ? 2 : 0 }

        /// All of it, in beats, to the release.
        var totalBeats: Float { gatherBeats + holdBeats + divideBeats + settleBeats }
    }

    /// One step's values, which `Direction` carries.
    package struct Frame: Equatable {
        /// How far the flock is pulled to the shape, 0 to 1, and which.
        package var weight: Float = 0
        package var kind = Kind.sphere
        /// How far the daughters have moved apart, 0 to 1, and how many there are; for a
        /// shockwave, how far its front has travelled, 0 to 1, and its start's angle in turns.
        package var divide: Float = 0
        package var daughters: Float = 3
        /// The shape's radius, in world units.
        package var radius: Float = 0.3
        /// The size of the burst that lets it go this step, 0 for none: for a sequence that
        /// ends on a planned drop, the drop's burst is its release.
        package var release: Float = 0
        /// How much stiffer and less damped the pull is, 0 to 1: a drop's shatter or bands
        /// snap the flock into place inside a beat, overshooting and ringing down.
        package var snap: Float = 0

        package static let none = Frame()
    }

    /// What lies ahead in the song's plan, from the played position.
    struct Outlook: Equatable {
        /// The kind of the section now.
        var kind: SongSection.Kind
        /// Beats to the next planned drop and its size, nil with none.
        var dropBeats: Float?
        var dropSize: Float = 0
        /// Beats to the next planned event of any kind, nil with none.
        var eventBeats: Float?
    }

    /// What one step knows of the music.
    package struct Moment {
        var beatBegan: Bool
        package var beats: Int
        var phraseBeats: Int
        package var beatSeconds: Float
        var trackSeconds: Float
        /// The map's outlook, nil with no plan.
        var outlook: Outlook?
        /// The beats since the last burst, and whether a field takeover is in.
        var beatsSinceBurst: Float
        var fieldActive: Bool
        package var isIdle: Bool
        /// Whether the position jumped this step, a seek.
        var jumped: Bool
        package var dt: Float
        /// Whether a phrase's downbeat began this step, where the director's phrases are the
        /// deep map's; nil to count it from `beats`.
        var phraseDownbeat: Bool? = nil
        /// Whether a hit near the track's hardest strikes now, on which a sequence of its own lets
        /// go early.
        var isStruck = false
    }

    /// The chance a phrase's downbeat starts one at the panel's value 1, in an intro and
    /// before the largest drop. Rare on purpose: at the default a track's opening holds one in
    /// about one of five, and a track with a big drop one before it in about one of four.
    static let introChance: Float = 0.08
    static let dropChance: Float = 0.5
    /// An intro's one is in the track's first seconds, from the music's first phrases.
    static let introFrom: Float = 4
    static let introUntil: Float = 90
    /// The beats a macro-event rests after one, and the burst's spacing it needs behind it.
    static let restBeats = 128
    static let quietBeats: Float = 16
    /// Only the largest drops, and the burst a release makes, as a share of the director's.
    static let leastDropSize: Float = 1
    static let releaseSize: Float = 1
    /// The seconds a release lets go over, and an abort eases out over.
    static let letGoSeconds: Float = 0.12
    static let abortBeats: Float = 2
    /// The shapes' radii: a sphere's and a block's half width, a daughter's, and the lattice's
    /// half extent.
    package static let sphereRadius: Float = 0.32
    static let daughterRadius: Float = 0.2
    static let latticeExtent: Float = 0.8
    /// A drop's compression (`DropMove.compress`): the beats it gathers over, and to its
    /// release, two bars.
    static let compressGatherBeats: Float = 1
    static let compressBeats: Float = 8
    /// A drop's shatter: the beats its pull comes in over, its clumps fly apart over and are
    /// held apart to, the beat they are slammed back together by, and the beats to its
    /// release, one bar. How many clumps, drawn per drop between these.
    static let shatterGatherBeats: Float = 0.25
    static let shatterApartBeats: Float = 0.5
    static let shatterHeldBeats: Float = 1
    static let shatterSlamBeats: Float = 1.75
    static let shatterBeats: Float = 4
    static let shatterClumps: ClosedRange<Float> = 7...13
    /// A drop's bands: the beats its pull comes in over, the band counts it jumps through, one
    /// a beat from the drop's, and the beats to its release, two bars, as a compression's.
    static let bandsGatherBeats: Float = 0.5
    static let bandCounts: [Float] = [2, 3, 5, 8]
    static let bandsBeats: Float = 8
    /// How far a ball of bands is tilted off upright, in radians, drawn per drop.
    static let bandsTilt: ClosedRange<Float> = 0.2...0.7
    /// A drop's shockwave: the beats its pull comes in over, its front travels four radii over
    /// (`macroTarget`), the beats from the drop its snap eases out from, and to its release.
    static let shockwaveGatherBeats: Float = 0.25
    static let shockwaveTravelBeats: Float = 2.5
    static let shockwaveRingBeats: Float = 3
    static let shockwaveBeats: Float = 6
    /// A drop's zoom: the beats its sphere, snapped, holds the flock before it bursts out
    /// into the takeover's field.
    static let zoomBeats: Float = 2

    package private(set) var frame = Frame.none
    private var random: SeededRandom
    private var active = false
    private var kind = Kind.sphere
    /// The beats since it started, and whether it ends on a drop.
    private var elapsed: Float = 0
    /// The beats the sequence lasts: its shape's, or at its start to the drop it ends on; and
    /// the beats it gathers over.
    private var length: Float = 0
    private var gather: Float = 8
    /// Whether it is a drop's compression, which lets go with no burst: the drop had its own.
    private var compressing = false
    /// A drop's draw for its shatter's clumps or its bands' tilt, 0 to 1.
    private var variant: Float = 0
    /// Whether a drop's sphere is snapped, as its zoom's is.
    private var snapping = false
    /// Whether the last drop's hold ran to its end, not cut short by a seek, the music
    /// stopping, a new track or the next drop.
    private(set) var heldOut = false
    private var endsOnDrop = false
    /// The beats to the drop it ends on, at the last step.
    private var dropLeft: Float = 0
    private var resting = 0
    private var usedInIntro = false
    private var letting = false

    package init(seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0x0259_BEEF)
    }

    /// A new track: any sequence ends at once, over its abort, and the track may have an
    /// intro one; a `seed` starts the run over.
    package mutating func startTrack(seed: UInt32?) {
        active = false
        letting = false
        resting = 0
        usedInIntro = false
        endsOnDrop = false
        frame.release = 0
        if let seed { random = SeededRandom(seed: seed ^ 0x0259_BEEF) }
    }

    package var isActive: Bool { active }
    /// Whether a sequence is gathering into the planned drop it ends on.
    var gathersIntoDrop: Bool { active && endsOnDrop }
    /// Whether a drop's compression holds the flock.
    var isCompressing: Bool { active && compressing }

    /// The frame for `moment`, the panel's `chance` multiplier, and a note of what began or
    /// ended.
    package mutating func step(_ moment: Moment, chance multiplier: Float) -> (
        frame: Frame, note: String?
    ) {
        var note: String?
        frame.release = 0
        let beat = max(moment.beatSeconds, 0.1)
        if moment.dt > 0 && active { elapsed += moment.dt / beat }
        if active && (moment.isIdle || moment.jumped) {
            active = false
            note = "macro-event ends: \(moment.isIdle ? "the music stopped" : "a seek")"
        }
        let downbeat =
            (moment.phraseDownbeat
                ?? (moment.beatBegan && moment.beats % moment.phraseBeats == 0)) && moment.dt > 0
        if downbeat && !active {
            if resting > 0 {
                resting -= max(moment.phraseBeats, 1)
            } else {
                note = start(moment, chance: multiplier) ?? note
            }
        }
        if active {
            // One that ends on a drop lets go on the drop's own step: when the plan's next
            // drop is no longer this one, not when its count of beats runs out.
            let ends: Bool
            if endsOnDrop {
                let left = moment.outlook?.dropBeats
                ends = left.map { $0 <= 0 || $0 > dropLeft + 1 } ?? true
                dropLeft = left ?? 0
            } else {
                ends = elapsed >= length || moment.isStruck && !compressing
            }
            if ends && moment.dt > 0 {
                active = false
                heldOut = compressing
                // A drop's compression spends no rest: the macro-events' next one, into
                // the next drop, may still come.
                if !compressing { resting = Self.restBeats }
                letting = true
                // A sequence that ends on a drop adds no burst: the drop's own is its release.
                if !endsOnDrop && !compressing { frame.release = Self.releaseSize }
                note = "macro-event: \(kind.name), let go" + (endsOnDrop ? " on the drop" : "")
            }
            frame.kind = kind
            frame.weight = Self.smooth(elapsed / gather)
            frame.divide =
                kind == .split
                ? Self.smooth((elapsed - kind.gatherBeats - kind.holdBeats) / kind.divideBeats) : 0
            if compressing { stepDropShape() }
        }
        if !active {
            let seconds = letting ? Self.letGoSeconds : Self.abortBeats * beat
            frame.weight -= frame.weight * SongCues.share(moment.dt, seconds)
            if frame.weight < 0.002 {
                frame.weight = 0
                letting = false
            }
        }
        return (frame, note)
    }

    /// Starts one on this downbeat if the roll and the plan allow it; the roll is drawn each
    /// time, so a run repeats from its seed.
    private mutating func start(_ moment: Moment, chance multiplier: Float) -> String? {
        let roll = random.next()
        let pick = random.next()
        let daughters = 2 + min(Int(random.next() * 3), 2)
        guard multiplier > 0, !moment.isIdle, !moment.fieldActive,
            moment.beatsSinceBurst >= Self.quietBeats
        else { return nil }
        var ends = false
        var dropIn: Float = 0
        let odds: Float
        let chosen: Kind
        if let outlook = moment.outlook {
            let before = Self.pick(pick, among: [.sphere, .split, .block])
            if let beats = outlook.dropBeats, outlook.dropSize >= Self.leastDropSize,
                (0..<Float(moment.phraseBeats)).contains(beats - before.totalBeats)
            {
                // Before the largest drop: from the downbeat where the sequence fits before
                // it, up to a phrase early, held until the drop.
                chosen = before
                ends = true
                dropIn = beats
                odds = Self.dropChance
            } else if outlook.kind == .intro, !usedInIntro {
                chosen = Self.pick(pick, among: Kind.sequences)
                // No planned event within the sequence and the live burst's spacing after it.
                if let event = outlook.eventBeats,
                    event < chosen.totalBeats + Float(SongPlan.liveBurstBeats)
                {
                    return nil
                }
                odds = Self.introChance
            } else {
                return nil
            }
        } else {
            // Live, with no plan: only in the track's opening.
            guard moment.trackSeconds >= Self.introFrom, moment.trackSeconds <= Self.introUntil,
                !usedInIntro
            else { return nil }
            chosen = Self.pick(pick, among: Kind.sequences)
            odds = Self.introChance
        }
        guard roll < odds * multiplier else { return nil }
        active = true
        kind = chosen
        endsOnDrop = ends
        elapsed = 0
        (gather, compressing, frame.snap) = (chosen.gatherBeats, false, 0)
        length = ends ? dropIn : chosen.totalBeats
        dropLeft = dropIn
        usedInIntro = usedInIntro || !ends
        // A lump's own bends, from the pick, so no draw after it moves.
        frame.daughters =
            chosen == .block
            ? (pick * 97).truncatingRemainder(dividingBy: 1)
            : Float(daughters)
        frame.radius =
            chosen == .split
            ? Self.daughterRadius : (chosen == .grid ? Self.latticeExtent : Self.sphereRadius)
        return "macro-event: \(chosen.name)" + (ends ? ", ending on the drop" : "")
    }

    /// Starts a drop's compression on its burst: the flock pulled into a tight shape over a
    /// beat, held to two bars and let go with no burst, the drop having had its own, so the
    /// flock springs back out as the pull falls over `letGoSeconds`. It gathers from the pull
    /// there is, as a sequence still letting go has, into a sphere. Or, as `shape` says, a
    /// drop's shatter or its bands, with `variant`, 0 to 1, drawn per drop for the clumps' count or
    /// the bands' tilt; or, `zoom`, a sphere snapped shut within a beat and held `zoomBeats`.
    /// Returns the note.
    mutating func compress(_ shape: Kind = .sphere, variant: Float = 0, zoom: Bool = false)
        -> String
    {
        let from = frame.weight
        (active, letting, endsOnDrop, kind, compressing) = (true, false, false, shape, true)
        heldOut = false
        self.variant = min(max(variant, 0), 1)
        snapping = zoom
        switch shape {
        case .shatter: (gather, length) = (Self.shatterGatherBeats, Self.shatterBeats)
        case .bands: (gather, length) = (Self.bandsGatherBeats, Self.bandsBeats)
        case .shockwave: (gather, length) = (Self.shockwaveGatherBeats, Self.shockwaveBeats)
        default:
            (gather, length) =
                zoom
                ? (Self.shatterGatherBeats, Self.zoomBeats)
                : (Self.compressGatherBeats, Self.compressBeats)
        }
        elapsed = Self.unsmooth(from) * gather
        frame.radius = Self.sphereRadius
        frame.snap = 0
        stepDropShape()
        return "macro-event: \(kind.name), compressed for the drop"
    }

    /// A drop's shatter, bands or shockwave at `elapsed`: the clumps' count and how far apart
    /// they are, the bands' count and tilt, or how far the front has travelled and where it
    /// starts, and the snap, all from the beats since the drop alone, so a step replays the
    /// same at the same beat.
    private mutating func stepDropShape() {
        func lerp(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + (range.upperBound - range.lowerBound) * variant
        }
        switch kind {
        case .shatter:
            frame.daughters = lerp(Self.shatterClumps).rounded()
            frame.divide =
                elapsed < Self.shatterHeldBeats
                ? Self.smooth(elapsed / Self.shatterApartBeats)
                : 1
                    - Self.smooth(
                        (elapsed - Self.shatterHeldBeats)
                            / (Self.shatterSlamBeats - Self.shatterHeldBeats))
            frame.snap = 1 - Self.smooth((elapsed - Self.shatterSlamBeats) / 1)
        case .bands:
            let index = min(max(Int(elapsed), 0), Self.bandCounts.count - 1)
            frame.daughters = Self.bandCounts[index]
            frame.divide = lerp(Self.bandsTilt)
            frame.snap = 1 - Self.smooth((elapsed - Float(Self.bandCounts.count)) / 2)
        case .shockwave:
            // The front travels at one speed: an eased start would hold it at its point.
            frame.divide = min(max(elapsed / Self.shockwaveTravelBeats, 0), 1)
            frame.daughters = variant
            frame.snap = 1 - Self.smooth(elapsed - Self.shockwaveRingBeats)
        default:
            frame.snap = snapping ? 1 - Self.smooth(elapsed - 1) : 0
        }
    }

    /// Lets a drop's compression go now, as its hold's end does: over `letGoSeconds`, with no
    /// burst. Returns the note.
    mutating func letGo() -> String {
        (active, letting) = (false, true)
        return "macro-event: \(kind.name), let go for the next drop"
    }

    private static func pick(_ roll: Float, among kinds: [Kind]) -> Kind {
        kinds[min(Int(roll * Float(kinds.count)), kinds.count - 1)]
    }

    /// The `x` in 0...1 whose smoothstep is `y`.
    static func unsmooth(_ y: Float) -> Float {
        0.5 - sin(asin(1 - 2 * min(max(y, 0), 1)) / 3)
    }

    /// Smoothstep of `x`, clamped to 0...1.
    static func smooth(_ x: Float) -> Float {
        let t = min(max(x, 0), 1)
        return t * t * (3 - 2 * t)
    }
}

extension SongPlan {
    /// What lies ahead of `seconds`, with `beatSeconds` the beat's length, for a macro-event.
    func macroOutlook(at seconds: Double, beatSeconds: Float) -> MacroEvents.Outlook {
        let index = sectionIndex(at: seconds)
        // A fake drop's part is the build it pulls back into.
        let kind = fakes.contains { $0.section == index } ? .build : map.sections[index].kind
        let beat = Double(max(beatSeconds, 0.1))
        func beats(_ event: Event) -> Float { Float((event.seconds - seconds) / beat) }
        let next = events.first { $0.seconds > seconds }
        let drop = events.first { $0.isDrop && $0.seconds > seconds }
        return MacroEvents.Outlook(
            kind: kind, dropBeats: drop.map(beats), dropSize: drop?.size ?? 0,
            eventBeats: next.map(beats))
    }
}
