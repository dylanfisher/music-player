import Foundation
import simd

/// Mellow, living sleep state while playback is paused or idle, plus per-track resting spread
/// and smooth haze dissolves on track changes (ADR 0255): instead of freezing dead or continuing
/// a paused hard track's aggressive motion, eases into slow breathing drift and subtle layered
/// currents, waking smoothly on the first audible note. Track seeds vary the resting/opening
/// spread between loose structure and wide sand/haze/fog pixel spread. Values in, values out.
struct IdleSleep {
    /// One frame's sleep and track-transition values applied to `Direction`.
    struct Frame: Equatable {
        /// How deeply asleep the visualizer is, 0 (awake) to 1 (resting sleep).
        var depth: Float = 0
        /// Motion multiplier for speeds and orbit, 1 awake down to slow breathing sleep.
        var speedScale: Float = 1
        /// Track-seeded resting spread, smoothly eased across track changes.
        var restingSpread: Float = 0.35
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

    /// Resting spread for `seed`: roughly half of track seeds settle into wide sand/haze/fog
    /// pixel spread (0.68...0.95) and half into looser structured clumps/ribbons (0.20...0.45).
    static func restingSpread(for seed: UInt32) -> Float {
        var random = SeededRandom(seed: seed ^ 0x51EE_9001)
        let wide = random.next() >= 0.5
        return wide ? 0.68 + 0.27 * random.next() : 0.20 + 0.25 * random.next()
    }

    private(set) var depth: Float = 0
    private var breathPhase: Float = 0
    private var swayPhase: Float = 0
    private var restingSpreadTarget: Float
    private var restingSpread: Float
    private var dissolveElapsed: Float = dissolveSeconds
    private var openingElapsed: Float = openingSeconds
    private var openingSpreadTarget: Float = 0
    private var openingSpread: Float = 0
    /// True when this track seed favors a wide sand/haze/fog opening state.
    var prefersWideOpening: Bool { restingSpreadTarget >= 0.65 }

    init(seed: UInt32 = 1) {
        let initial = Self.restingSpread(for: seed)
        restingSpreadTarget = initial
        restingSpread = initial
    }

    /// Starts a track-change haze dissolve (when transitioning from an already-running track)
    /// and eases into the new seed's resting/opening spread.
    mutating func trackChanged(seed: UInt32?, hadTrack: Bool) {
        if let seed {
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
        let hazeSteer = max(0.35 * depth, 0.4 * dissolve)
        let sway =
            depth
            * SIMD4<Float>(
                0.008 * sin(swayPhase * 0.21), 0.008 * sin(swayPhase * 0.17),
                0.010 * sin(swayPhase * 0.13), 0.015 * (0.5 + 0.5 * breath))
        return Frame(
            depth: depth, speedScale: speedScale, restingSpread: restingSpread, breath: breath,
            lightScale: lightScale, hazeSteer: hazeSteer, sway: sway, dissolve: dissolve,
            openingSpread: openingSpread)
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
        direction.topSpeed = clamped(.topSpeed, direction.topSpeed * frame.speedScale)
        direction.lowestSpeed = clamped(.lowestSpeed, direction.lowestSpeed * frame.speedScale)
        direction.flowSpeed = clamped(.flowSpeed, direction.flowSpeed * frame.speedScale)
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
    }
}
