import Foundation

/// Adaptive visibility for quiet acoustic passages and relative-contrast surges on sudden loud
/// transients (ADR 0255): classical and wide-dynamic-range recordings sit far below electronic
/// loudness in pianissimo passages, where normal intensity dimming leaves slow, spread particles
/// nearly black, and where an abrupt fortissimo bow stroke still falls under absolute loudness
/// thresholds. Values in, values out.
struct DynamicContrast {
    /// What one step hands to `Director`.
    struct Frame: Equatable {
        /// Minimum light lift, in stops, to keep a genuinely quiet passage clearly visible.
        var visibilityStops: Float = 0
        /// Share of negative intensity dimming suppressed during a quiet passage, 0 to 1.
        var quietGuard: Float = 0
        /// Active relative-contrast surge, 0 to 1, from an abrupt jump out of a quiet passage.
        var surge: Float = 0
        /// One-frame shock impulse for the transient itself, bypassing quiet/calm attenuation.
        var shock: Float = 0
        /// True on a dramatic quiet-to-fortissimo jump that calls for a fresh look.
        var changeLook = false
    }

    /// Levels below this range read as genuinely quiet acoustic passages; above its top, normal
    /// electronic/pop levels take over unchanged.
    static let quietLevelRange: ClosedRange<Float> = 0.18...0.48
    /// Pre-transient baseline range that qualifies as quiet before a contrast jump.
    static let quietBeforeRange: ClosedRange<Float> = 0.20...0.55
    /// Level jump over the pre-transient floor, on the 0..1 dB scale, that drives a surge.
    static let jumpRange: ClosedRange<Float> = 0.18...0.45
    /// Minimum contrast score to fire a surge shock, and to trigger a look shift.
    static let surgeThreshold: Float = 0.35
    static let lookShiftThreshold: Float = 0.65
    /// Light floor, in stops, for the quietest audible acoustic passages.
    static let quietVisibilityStops: Float = 2.2
    /// Time constants in seconds.
    static let baselineSeconds: Float = 4
    static let floorFallSeconds: Float = 1.2
    static let floorRiseSeconds: Float = 6
    static let fastRiseSeconds: Float = 0.06
    static let fastFallSeconds: Float = 0.6
    static let visibilityEaseSeconds: Float = 2
    static let surgeRiseSeconds: Float = 0.25
    static let surgeDecaySeconds: Float = 3.5
    /// Audible time required before contrast surges arm, so track starts never fire falsely.
    static let armSeconds: Float = 3
    /// Minimum spacing between contrast-triggered shocks, and the rising-edge window over which
    /// a single transient's peak can still raise `surgeAim` and trigger its look shift.
    static let cooldownSeconds: Float = 4
    static let attackWindowSeconds: Float = 0.25
    /// How strongly a contrast surge moves the picture.
    static let surgeLightStops: Float = 1.2
    static let surgeSpeedStops: Float = 1.6
    static let surgeSpreadPull: Float = 0.50
    static let surgeStreakStops: Float = 0.8
    static let surgeShockBase: Float = 0.6
    static let surgeShockScale: Float = 0.8

    private var quietBaseline: Float?
    private var recentFloor: Float?
    private var fastLevel: Float = 0
    private var heardFor: Float = 0
    private var cooldown: Float = 0
    private var lookShiftedThisSurge = false
    private var surgeAim: Float = 0
    private var surge: Float = 0
    private var visibilityStops: Float = 0
    private var quietGuard: Float = 0

    /// Resets per-track level history while letting the active visibility and surge ease smoothly.
    mutating func startTrack() {
        quietBaseline = nil
        recentFloor = nil
        fastLevel = 0
        heardFor = 0
        cooldown = 0
        lookShiftedThisSurge = false
        surgeAim = 0
    }

    /// Steps `dt` with the raw (unsmoothed) audio `level`, whether audio is tapped and not idle,
    /// and returns this frame's visibility floor and contrast surge.
    mutating func step(level rawLevel: Float, isTapped: Bool, isIdle: Bool, dt: Float) -> Frame {
        guard dt > 0 else {
            return Frame(visibilityStops: visibilityStops, quietGuard: quietGuard, surge: surge)
        }
        let playing = isTapped && !isIdle
        let audible = playing && rawLevel >= SongCues.silentLevel
        let level = isTapped ? min(max(rawLevel, 0), 1) : 0
        cooldown = max(cooldown - dt, 0)

        var shock: Float = 0
        var changeLook = false

        if !playing {
            heardFor = 0
            recentFloor = nil
            quietBaseline = nil
            fastLevel += (0 - fastLevel) * SongCues.share(dt, Self.fastFallSeconds)
        } else if audible {
            if quietBaseline == nil {
                quietBaseline = level
                recentFloor = level
                fastLevel = level
            }
            heardFor += dt
            let base = quietBaseline!
            quietBaseline = base + (level - base) * SongCues.share(dt, Self.baselineSeconds)

            let fastTime = level > fastLevel ? Self.fastRiseSeconds : Self.fastFallSeconds
            fastLevel += (level - fastLevel) * SongCues.share(dt, fastTime)

            let floor = recentFloor!
            let jump = fastLevel - floor
            let quietBefore = 1 - TrackCharacter.smooth(floor, Self.quietBeforeRange)
            let contrast = quietBefore * TrackCharacter.smooth(jump, Self.jumpRange)

            if heardFor >= Self.armSeconds, contrast >= Self.surgeThreshold {
                if cooldown <= 0 {
                    surgeAim = max(surgeAim, contrast)
                    shock = Self.surgeShockBase + Self.surgeShockScale * contrast
                    lookShiftedThisSurge = contrast >= Self.lookShiftThreshold
                    changeLook = lookShiftedThisSurge
                    cooldown = Self.cooldownSeconds
                } else if cooldown >= Self.cooldownSeconds - Self.attackWindowSeconds {
                    // Track the true peak of the same rising attack so an early frame crossing
                    // `surgeThreshold` does not cap `surgeAim` or miss `lookShiftThreshold`.
                    surgeAim = max(surgeAim, contrast)
                    if !lookShiftedThisSurge && contrast >= Self.lookShiftThreshold {
                        lookShiftedThisSurge = true
                        changeLook = true
                    }
                }
            }

            // Update the floor after checking the jump so an abrupt onset measures full contrast.
            let floorTime = level < floor ? Self.floorFallSeconds : Self.floorRiseSeconds
            recentFloor = floor + (level - floor) * SongCues.share(dt, floorTime)
        } else if let floor = recentFloor {
            // Brief musical rest while playing: stay armed and ease the floor down gently so a
            // fortissimo entrance right after the rest still gets its full contrast surge.
            fastLevel += (level - fastLevel) * SongCues.share(dt, Self.fastFallSeconds)
            recentFloor = floor + (level - floor) * SongCues.share(dt, Self.floorFallSeconds)
        } else {
            fastLevel += (0 - fastLevel) * SongCues.share(dt, Self.fastFallSeconds)
        }

        let targetQuiet =
            playing && quietBaseline != nil
            ? 1 - TrackCharacter.smooth(quietBaseline!, Self.quietLevelRange) : 0
        let visShare = SongCues.share(dt, Self.visibilityEaseSeconds)
        quietGuard += (targetQuiet - quietGuard) * visShare
        visibilityStops += (Self.quietVisibilityStops * targetQuiet - visibilityStops) * visShare

        surgeAim *= exp(-dt / Self.surgeDecaySeconds)
        let surgeShare = SongCues.share(dt, Self.surgeRiseSeconds)
        surge = surge < surgeAim ? surge + (surgeAim - surge) * surgeShare : surgeAim

        return Frame(
            visibilityStops: visibilityStops, quietGuard: quietGuard, surge: surge, shock: shock,
            changeLook: changeLook)
    }
}
