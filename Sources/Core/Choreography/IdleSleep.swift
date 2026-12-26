import Foundation
import simd

/// Mellow, living sleep state while playback is paused or idle, plus per-track resting spread
/// and smooth haze dissolves on track changes (ADR 0255, ADR 0266): instead of freezing dead or
/// collapsing every pause and track change into tight streaming clumps, picks deterministically per
/// seed among five resting archetypes (haze, slow drifting sheets, sparse slime veins, loose
/// sphere, and slow clumps) and eases smoothly into it, waking on the first audible note.
struct IdleSleep {
    /// Five seeded resting archetypes so pauses and track transitions vary instead of collapsing.
    enum RestKind: Int, CaseIterable {
        case haze, sheets, veins, looseSphere, clumps
    }

    /// What a rest asks of the swarm and the look, eased from one rest's to the next's over
    /// `restEaseSeconds`, so a change of rest, as on a track skipped while paused, never jumps.
    struct RestShape: Equatable {
        /// The share of the clumps' rest, which keeps the orbs, the look and the camera, to the
        /// others', which clear them.
        var clumps: Float
        /// The swarm's slime, cells, gravity and noise asked for.
        var slime: Float
        var cells: Float
        var gravity: Float
        var noise: Float
        /// The least sheets in the look, and the least seconds of slime.
        var sheets: Float
        var slimeSeconds: Float

        init(_ kind: RestKind) {
            clumps = kind == .clumps ? 1 : 0
            sheets = kind == .sheets ? 0.15 : 0
            slimeSeconds = kind == .veins ? 6 : 0
            (slime, cells, gravity, noise) =
                switch kind {
                case .haze: (0, 0, 0, 0.3)
                case .looseSphere: (0, 0.05, 0, 0.4)
                case .sheets: (0, 0.05, 0, 0.3)
                case .veins: (0.12, 0, 0, 0.3)
                case .clumps: (0.25, 0.4, 0.3, 0.5)
                }
        }

        mutating func ease(to target: RestShape, _ share: Float) {
            clumps += (target.clumps - clumps) * share
            slime += (target.slime - slime) * share
            cells += (target.cells - cells) * share
            gravity += (target.gravity - gravity) * share
            noise += (target.noise - noise) * share
            sheets += (target.sheets - sheets) * share
            slimeSeconds += (target.slimeSeconds - slimeSeconds) * share
        }
    }

    /// One frame's sleep and track-transition values applied to `Direction`.
    struct Frame: Equatable {
        /// How deeply asleep the visualizer is, 0 (awake) to 1 (resting sleep).
        var depth: Float = 0
        /// Motion multiplier for speeds and orbit, 1 awake down to slow breathing sleep.
        var speedScale: Float = 1
        /// Track-seeded resting spread, smoothly eased across track changes.
        var restingSpread: Float = 0.35
        /// Resting archetype for this track, and what the rest asks, eased from the last's.
        var restKind: RestKind = .haze
        var rest = RestShape(.haze)
        /// Slow breathing modulation (-1...1) so the resting flock stays visibly alive.
        var breath: Float = 0
        /// Gentle light multiplier while sleeping so the flock stays softly luminous.
        var lightScale: Float = 1
        /// Subtle haze wind steer active during sleep or a track-change dissolve.
        var hazeSteer: Float = 0
        /// Smooth haze-dissolve envelope (0...dissolvePeak) during a track change.
        var dissolve: Float = 0
        /// Seeded opening spread bias that gently yields as the new track's dynamics take over.
        var openingSpread: Float = 0
    }

    /// Time constants in seconds.
    static let enterSeconds: Float = 4
    /// Waking is quick, so a song played or resumed takes hold at once; the resting spread
    /// and the rest's shaping leave with the depth.
    static let wakeSeconds: Float = 0.25
    static let spreadEaseSeconds: Float = 3
    static let breathPeriod: Float = 14
    static let dissolveSeconds: Float = 5
    static let openingSeconds: Float = 18
    static let restEaseSeconds: Float = 2
    /// Floor for motion speeds while fully asleep (slow living drift, never frozen dead).
    static let sleepSpeedFloor: Float = 0.28
    /// Peak extra haze spread during a track-change dissolve.
    static let dissolvePeak: Float = 0.55
    /// Minimum light level while sleeping so pausing a dark passage stays softly visible.
    static let sleepLightFloor: Float = 1.35

    /// Picks one of the five resting archetypes deterministically for `seed`.
    static func restKind(for seed: UInt32) -> RestKind {
        var random = SeededRandom(seed: seed ^ 0x51EE_9001)
        let index = min(
            Int(random.next() * Float(RestKind.allCases.count)), RestKind.allCases.count - 1)
        return RestKind.allCases[index]
    }

    /// Resting spread for `seed`: wide haze/sheets/loose sphere/veins stay open while only
    /// `.clumps` (1 in 5) settles tighter.
    static func restingSpread(for seed: UInt32) -> Float {
        var random = SeededRandom(seed: seed ^ 0x51EE_9001)
        // The first draw is the kind's, `restKind(for:)`.
        _ = random.next()
        let t = random.next()
        switch restKind(for: seed) {
        case .haze: return 0.92 + 0.06 * t
        case .looseSphere: return 0.88 + 0.08 * t
        case .sheets: return 0.82 + 0.10 * t
        case .veins: return 0.80 + 0.10 * t
        case .clumps: return 0.22 + 0.16 * t
        }
    }

    private(set) var depth: Float = 0
    private var breathPhase: Float = 0
    private var restKindTarget: RestKind
    private var rest: RestShape
    private var restingSpreadTarget: Float
    private var restingSpread: Float
    private var dissolveElapsed: Float = dissolveSeconds
    private var openingElapsed: Float = openingSeconds
    private var openingSpreadTarget: Float = 0
    private var openingSpread: Float = 0
    /// True when this track seed favors a wide sand/haze/fog opening state.
    var prefersWideOpening: Bool { restingSpreadTarget >= 0.65 }

    init(seed: UInt32 = 1) {
        restKindTarget = Self.restKind(for: seed)
        rest = RestShape(restKindTarget)
        let initial = Self.restingSpread(for: seed)
        restingSpreadTarget = initial
        restingSpread = initial
    }

    /// Starts a track-change haze dissolve (when transitioning from an already-running track)
    /// and eases into the new seed's resting/opening spread.
    mutating func trackChanged(seed: UInt32?, hadTrack: Bool) {
        if let seed {
            restKindTarget = Self.restKind(for: seed)
            restingSpreadTarget = Self.restingSpread(for: seed)
        }
        openingSpreadTarget = max(restingSpreadTarget - 0.35, 0)
        openingElapsed = 0
        if hadTrack { dissolveElapsed = 0 }
    }

    /// Advances sleep depth, breathing phase, dissolve envelope and resting spread by `dt`.
    mutating func step(isIdle: Bool, dt: Float) -> Frame {
        if dt > 0 {
            let rate = isIdle ? Self.enterSeconds : Self.wakeSeconds
            let target: Float = isIdle ? 1 : 0
            depth += (target - depth) * SongCues.share(dt, rate)
            breathPhase = (breathPhase + dt / Self.breathPeriod).truncatingRemainder(dividingBy: 1)
            rest.ease(to: RestShape(restKindTarget), SongCues.share(dt, Self.restEaseSeconds))
            restingSpread +=
                (restingSpreadTarget - restingSpread) * SongCues.share(dt, Self.spreadEaseSeconds)
            if dissolveElapsed < Self.dissolveSeconds {
                dissolveElapsed = min(dissolveElapsed + dt, Self.dissolveSeconds)
            }
            if openingElapsed < Self.openingSeconds {
                openingElapsed = min(openingElapsed + dt, Self.openingSeconds)
            }
            let openingFade = max(1 - openingElapsed / Self.openingSeconds, 0)
            let desiredOpening = openingSpreadTarget * openingFade
            openingSpread +=
                (desiredOpening - openingSpread) * SongCues.share(dt, Self.spreadEaseSeconds)
        }
        let breath = sin(2 * .pi * breathPhase)
        let speedScale =
            1 - depth * (1 - Self.sleepSpeedFloor) + depth * 0.04 * breath
        let lightScale = 1 + depth * 0.12 * breath
        let dissolveProgress = min(dissolveElapsed / Self.dissolveSeconds, 1)
        let dissolve = dissolveProgress < 1 ? Self.dissolvePeak * sin(.pi * dissolveProgress) : 0
        let restSteer: Float =
            switch restKindTarget {
            case .haze: 0.24
            case .looseSphere: 0.20
            case .sheets: 0.22
            case .veins: 0.18
            case .clumps: 0.16
            }
        let hazeSteer = max(restSteer * depth, 0.4 * dissolve)
        return Frame(
            depth: depth, speedScale: speedScale, restingSpread: restingSpread,
            restKind: restKindTarget, rest: rest, breath: breath, lightScale: lightScale,
            hazeSteer: hazeSteer, dissolve: dissolve, openingSpread: openingSpread)
    }

    /// Applies `frame`'s sleep and track-dissolve shaping onto `direction` smoothly within each
    /// tune's range, keeping `loosen` able to open a clumped sleeping flock.
    static func apply(
        to direction: inout Direction, frame: Frame, base: TuningValues, loosen: Float,
        surge: Float = 0
    ) {
        func clamped(_ tune: Tune, _ value: Float) -> Float {
            min(max(value, Float(tune.range.lowerBound)), Float(tune.range.upperBound))
        }
        let extraSpread = max(frame.dissolve, frame.openingSpread) * max(1 - 2 * surge, 0)
        if extraSpread > 0 {
            direction.spread = clamped(.spread, direction.spread + extraSpread)
        }
        if frame.hazeSteer > 0 {
            direction.ambience.steer = max(direction.ambience.steer, frame.hazeSteer)
            direction.ambience.windSpeed = max(
                direction.ambience.windSpeed,
                max(frame.depth, frame.dissolve) * direction.topSpeed)
        }
        guard frame.depth > 0 else { return }
        let d = frame.depth
        let clear = min(d * 1.6, 1)
        let open = 4 * d * (1 - d)
        let baseTop = Float(base.float(.topSpeed))
        let rest = frame.rest
        let others = 1 - rest.clumps
        let driftFloor = others * baseTop * (0.22 * d + 0.90 * open)
        direction.topSpeed = clamped(
            .topSpeed, max(direction.topSpeed * frame.speedScale, driftFloor))
        if frame.hazeSteer > 0 {
            direction.ambience.windSpeed = max(
                direction.ambience.windSpeed,
                max(frame.depth, frame.dissolve) * direction.topSpeed)
        }
        direction.lowestSpeed = clamped(.lowestSpeed, direction.lowestSpeed * frame.speedScale)
        let baseFlowSpeed = Float(base.float(.flowSpeed))
        let flowFloor = others * baseFlowSpeed * (0.25 * d + 0.90 * open)
        direction.flowSpeed = clamped(
            .flowSpeed, max(direction.flowSpeed * frame.speedScale, flowFloor))
        direction.pathSpeed = clamped(.pathSpeed, direction.pathSpeed * frame.speedScale)
        direction.orbitSpeed = clamped(.orbitSpeed, direction.orbitSpeed * frame.speedScale)
        direction.ambience.elevationSpeed *= frame.speedScale
        direction.orbSpin = clamped(.orbSpin, direction.orbSpin * frame.speedScale)
        let baseSpread = max(direction.spread - loosen, 0)
        let sleepSpread = min(max(frame.restingSpread + 0.06 * frame.breath, 0), 1)
        let blended = baseSpread + (sleepSpread - baseSpread) * d
        direction.spread = clamped(.spread, blended + loosen)
        let sleepLight = max(direction.light, Self.sleepLightFloor) * frame.lightScale
        direction.light = direction.light + (sleepLight - direction.light) * d
        direction.kick *= 1 - d
        direction.whiteness *= 1 - d
        // Shape the resting swarm physics and ease out tight formations so pauses vary cleanly:
        // the clumps' rest keeps the orbs, the look and the camera, half its planes; the others
        // clear them. Each by its share of the rest, which eases from one rest to the next.
        let gone = clear * others
        let halved = 0.5 * d * rest.clumps
        direction.look.shape.sheets *= 1 - halved
        direction.look.shape.lattice *= 1 - halved
        direction.look.shape.rings *= 1 - halved
        direction.look.shape.columns *= 1 - halved
        // The shape library's curves and shells are far thinner than the grid's planes and
        // lines, and with the clumps' own pull they packed into knots: they ease out in every
        // rest.
        direction.look.shape.shapes = direction.look.shape.shapes.mixed(with: ShapeMix(), clear)
        direction.swarm.wave *= 1 - halved - gone
        direction.orbAttraction = clamped(.orbAttraction, direction.orbAttraction * (1 - gone))
        direction.orbSpin = clamped(.orbSpin, direction.orbSpin * (1 - 0.85 * d * others))
        direction.flowStrength = clamped(
            .flowStrength,
            direction.flowStrength + (base.float(.flowStrength) - direction.flowStrength) * gone)
        direction.flowScale = clamped(
            .flowScale, direction.flowScale + (base.float(.flowScale) - direction.flowScale) * gone)
        direction.look.shape = direction.look.shape.mixed(with: LookShape(), gone)
        direction.ambience.bank *= 1 - gone
        direction.cameraDistance += (1.50 - direction.cameraDistance) * gone
        direction.look.shape.sheets = max(direction.look.shape.sheets, rest.sheets * d)
        let slimeSeconds = max(direction.swarm.slimeSeconds, rest.slimeSeconds)
        direction.swarm.slimeSeconds += (slimeSeconds - direction.swarm.slimeSeconds) * d
        direction.cameraDistance = clamped(.cameraDistance, direction.cameraDistance)
        direction.swarm.noise += (rest.noise - direction.swarm.noise) * d
        direction.swarm.slime += (rest.slime - direction.swarm.slime) * d
        direction.swarm.cells += (rest.cells - direction.swarm.cells) * d
        direction.swarm.gravity += (rest.gravity - direction.swarm.gravity) * d
        // Density Drag slows particles in the dense cells and Bound Outline gathers the body
        // into its lobes (ADRs 0477, 0462): in a rest both feed the clumps the rest's own
        // spread is there to keep open, so each gives way by the depth.
        direction.orchestrated.densityDrag *= 1 - d
        direction.body.outline.amount *= 1 - d
        direction.body.free.share *= 1 - d
    }
}
