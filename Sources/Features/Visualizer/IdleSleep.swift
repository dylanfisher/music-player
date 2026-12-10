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

    /// One frame's sleep and track-transition values applied to `Direction`.
    struct Frame: Equatable {
        /// How deeply asleep the visualizer is, 0 (awake) to 1 (resting sleep).
        var depth: Float = 0
        /// Motion multiplier for speeds and orbit, 1 awake down to slow breathing sleep.
        var speedScale: Float = 1
        /// Track-seeded resting spread, smoothly eased across track changes.
        var restingSpread: Float = 0.35
        /// Resting archetype for this track.
        var restKind: RestKind = .haze
        /// Slow breathing modulation (-1...1) so the resting flock stays visibly alive.
        var breath: Float = 0
        /// Gentle light multiplier while sleeping so the flock stays softly luminous.
        var lightScale: Float = 1
        /// Subtle haze wind steer active during sleep or a track-change dissolve.
        var hazeSteer: Float = 0
        /// Subtle breathing sway added while sleeping.
        var sway = SIMD4<Float>.zero
        /// Smooth haze-dissolve envelope (0...dissolvePeak) during a track change.
        var dissolve: Float = 0
        /// Seeded opening spread bias that gently yields as the new track's dynamics take over.
        var openingSpread: Float = 0
    }

    /// Time constants in seconds.
    static let enterSeconds: Float = 4
    static let wakeSeconds: Float = 0.8
    static let spreadEaseSeconds: Float = 3
    static let breathPeriod: Float = 14
    static let dissolveSeconds: Float = 5
    static let openingSeconds: Float = 18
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
        let kindIndex = min(
            Int(random.next() * Float(RestKind.allCases.count)), RestKind.allCases.count - 1)
        let kind = RestKind.allCases[kindIndex]
        let t = random.next()
        switch kind {
        case .haze: return 0.92 + 0.06 * t
        case .looseSphere: return 0.88 + 0.08 * t
        case .sheets: return 0.82 + 0.10 * t
        case .veins: return 0.80 + 0.10 * t
        case .clumps: return 0.22 + 0.16 * t
        }
    }

    private(set) var depth: Float = 0
    private var breathPhase: Float = 0
    private var swayPhase: Float = 0
    private var restKindTarget: RestKind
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
            swayPhase += dt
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
        let sway =
            depth
            * SIMD4<Float>(
                0.008 * sin(swayPhase * 0.21), 0.008 * sin(swayPhase * 0.17),
                0.010 * sin(swayPhase * 0.13), 0.015 * (0.5 + 0.5 * breath))
        return Frame(
            depth: depth, speedScale: speedScale, restingSpread: restingSpread,
            restKind: restKindTarget, breath: breath, lightScale: lightScale,
            hazeSteer: hazeSteer, sway: sway, dissolve: dissolve, openingSpread: openingSpread)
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
        let driftFloor = frame.restKind == .clumps ? 0 : baseTop * (0.22 * d + 0.90 * open)
        direction.topSpeed = clamped(
            .topSpeed, max(direction.topSpeed * frame.speedScale, driftFloor))
        if frame.hazeSteer > 0 {
            direction.ambience.windSpeed = max(
                direction.ambience.windSpeed,
                max(frame.depth, frame.dissolve) * direction.topSpeed)
        }
        direction.lowestSpeed = clamped(.lowestSpeed, direction.lowestSpeed * frame.speedScale)
        let baseFlowSpeed = Float(base.float(.flowSpeed))
        let flowFloor = frame.restKind == .clumps ? 0 : baseFlowSpeed * (0.25 * d + 0.90 * open)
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
        direction.ambience.sway += frame.sway * base.float(.sway)
        // Shape the resting swarm physics and ease out tight formations so pauses vary cleanly.
        let targetSlime: Float
        let targetCells: Float
        let targetGravity: Float
        let targetNoise: Float
        if frame.restKind == .clumps {
            direction.look.shape.sheets *= 1 - 0.5 * d
            direction.look.shape.lattice *= 1 - 0.5 * d
            direction.look.shape.rings *= 1 - 0.5 * d
            direction.look.shape.columns *= 1 - 0.5 * d
            // The shape library's curves and shells are far thinner than the grid's planes and
            // lines, and with the clumps' own pull they packed into knots: they ease out as in
            // the other rests.
            direction.look.shape.shapes = direction.look.shape.shapes.mixed(
                with: ShapeMix(), clear)
            direction.swarm.wave *= 1 - 0.5 * d
            (targetSlime, targetCells, targetGravity, targetNoise) = (0.25, 0.4, 0.3, 0.5)
        } else {
            direction.orbAttraction = clamped(
                .orbAttraction, direction.orbAttraction * (1 - clear))
            direction.orbSpin = clamped(.orbSpin, direction.orbSpin * (1 - 0.85 * d))
            direction.flowStrength = clamped(
                .flowStrength,
                direction.flowStrength + (base.float(.flowStrength) - direction.flowStrength)
                    * clear)
            direction.flowScale = clamped(
                .flowScale,
                direction.flowScale + (base.float(.flowScale) - direction.flowScale) * clear)
            direction.look.shape = direction.look.shape.mixed(with: LookShape(), clear)
            direction.ambience.bank *= 1 - clear
            direction.swarm.wave *= 1 - clear
            direction.cameraDistance += (1.50 - direction.cameraDistance) * clear
            switch frame.restKind {
            case .haze:
                (targetSlime, targetCells, targetGravity, targetNoise) = (0, 0, 0, 0.3)
            case .looseSphere:
                (targetSlime, targetCells, targetGravity, targetNoise) = (0, 0.05, 0, 0.4)
            case .sheets:
                direction.look.shape.sheets = max(direction.look.shape.sheets, 0.15 * d)
                (targetSlime, targetCells, targetGravity, targetNoise) = (0, 0.05, 0, 0.3)
            case .veins:
                (targetSlime, targetCells, targetGravity, targetNoise) = (0.12, 0, 0, 0.3)
                direction.swarm.slimeSeconds = max(direction.swarm.slimeSeconds, 6)
            case .clumps:
                (targetSlime, targetCells, targetGravity, targetNoise) = (0.25, 0.4, 0.3, 0.5)
            }
        }
        direction.cameraDistance = clamped(.cameraDistance, direction.cameraDistance)
        direction.swarm.noise += (targetNoise - direction.swarm.noise) * d
        direction.swarm.slime += (targetSlime - direction.swarm.slime) * d
        direction.swarm.cells += (targetCells - direction.swarm.cells) * d
        direction.swarm.gravity += (targetGravity - direction.swarm.gravity) * d
        direction.swarmJitter = clamped(
            .swarmJitter, base.float(.swarmJitter) * direction.swarm.noise)
        direction.slimeTrails = clamped(
            .slimeTrails, base.float(.slimeTrails) * direction.swarm.slime)
        direction.cellEscape = clamped(.cellEscape, base.float(.cellEscape) * direction.swarm.cells)
        direction.cellExplode = clamped(
            .cellExplode, base.float(.cellExplode) * direction.swarm.cells)
        direction.planetGravity = clamped(
            .planetGravity, base.float(.planetGravity) * direction.swarm.gravity)
        direction.excitationWaves = clamped(
            .excitationWaves, base.float(.excitationWaves) * direction.swarm.wave)
    }
}
