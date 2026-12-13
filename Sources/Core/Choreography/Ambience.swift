import simd

/// What the director adds over minutes (ADR 0248, 99i3): for calm music, slow wide forces that
/// keep a share of the frame lit, the layers of a haze drifting past each other at different
/// depths and a cloud's large curl, never a burst; slow trails, which fade out as a particle
/// speeds up; the tracers' share and length; and how long a calm look may hold. Each of these
/// wanders inside its range at its own period of one to seven minutes, seeded by the track so
/// a run repeats. Values in, values out, as the director is.
package struct Ambience {
    /// One frame's values, which `Direction` carries to the renderer.
    package struct Frame: Equatable {
        /// How hard the particles steer toward the haze's flow, per second; 0 for music that
        /// isn't calm.
        package var steer: Float = 0
        /// How far the frame is under its lit share, eased, 0 to 1, and how much of the push
        /// that keeps it lit is on.
        var sparse: Float = 0
        package var fill: Float = 0
        /// How far the calm's gate is in, 0 for music that isn't calm to 1: the camera floor
        /// gives way to the push and the calm camera by it (ADR 0276).
        package var calm: Float = 0
        /// The way the layers drift, as a unit vector, and the fastest they drift, in u/s.
        package var windAxis = SIMD3<Float>(1, 0, 0)
        package var windSpeed: Float = 0
        /// The way the layers stack, square to the wind, and how many lie across the sphere.
        package var layerAxis = SIMD3<Float>(0, 1, 0)
        package var layers: Float = 3
        /// Where the layers have slid to, in radians of their two waves.
        package var layerPhase = SIMD2<Float>(0, 0)
        /// The cloud's share of the flow, its scale in 1/u and its clock in seconds.
        package var cloud: Float = 0
        package var cloudScale: Float = 0.8
        package var cloudSeconds: Float = 0
        /// The banks the haze gathers into: how fast a particle steers into one, against the
        /// wind's speed; their waves' wavenumber, in 1/u; the field's value from which a place
        /// is in one; the share of particles that keep out, the veils; and where the four
        /// waves have slid to.
        package var bank: Float = 0
        package var bankScale: Float = 3
        package var bankLevel: Float = 0
        package var veils: Float = 0.3
        package var bankPhase = SIMD4<Float>(0, 0, 0, 0)
        /// What the flock's settling density and its separation are multiplied by, so the
        /// banks hold instead of parting into an even field.
        package var settle: Float = 1
        package var separation: Float = 1
        /// How far a calm haze's particles go toward white, all but the `colored` share.
        package var white: Float = 0
        /// What the bounding sphere's radius, the formations' pull and the light are
        /// multiplied by.
        package var reach: Float = 1
        package var formationPull: Float = 1
        /// The parts of `formationPull`: the share of it the calm's push gives, and the
        /// wander's and the track's factors on what is left (`formationPull(structure:)`).
        var formationGive: Float = 0
        var formationWander: Float = 1
        var formationTemper: Float = 1
        /// What the mirror's share of folded particles is multiplied by: a calm frame far
        /// short of its lit share lets the mirror go with its banks.
        package var mirror: Float = 1
        /// What the camera's distance past the panel's is multiplied by: a calm frame under
        /// its lit share draws the camera in.
        package var distance: Float = 1
        package var light: Float = 1
        /// What the form's aim (`FormBody`) is multiplied by: a calm frame short of its lit
        /// share draws the form back toward the center.
        package var aim: Float = 1
        /// The slow trails: their light against the particle's, the share of particles that
        /// leave one, where in the particles that share starts, 0 to 1, how long they take to
        /// fade, and how many octaves shorter the shortest is than the longest.
        package var trail: Float = 0
        package var trailShare: Float = 0
        package var trailStart: Float = 0
        package var trailSeconds: Float = 4
        package var trailSpread: Float = 2
        /// What the speed the trails end at and the tails' fade (ADR 0252) are multiplied by,
        /// and the trail level the gradation gave, 0 to 1 (ADR 0257).
        package var trailEndScale: Float = 1
        package var tailFadeScale: Float = 1
        var trailLevel: Float = 1
        /// The share of the trailing particles that draw dark at a frame full of trails
        /// (ADR 0252).
        package var darkShare: Float = 0
        /// What the mono palette's share of saturated particles is multiplied by; how many
        /// times longer a tracer's streak is drawn at most; how far the tracer palette's heat
        /// is moved toward a particle, by its own number.
        package var tracerShare: Float = 1
        package var tracerLength: Float = 0
        package var tracerReach: Float = 0
        /// How long a calm look may hold now, in seconds.
        package var hold: Float = 90
        /// The whole picture's sway (ADR 0253): x and y how far it has drifted, as shares of
        /// half the frame, z how far it has turned, in radians, w how far it has breathed in,
        /// as a share of its size.
        package var sway = SIMD4<Float>.zero
        /// Multiplier on camera azimuth orbit speed on calm tracks (ADR 0256), wandering
        /// smoothly so the camera can speed up and slow down while particles stay slow.
        package var orbitSpeed: Float = 1
        /// Gentle elevation drift speed in radians per second, wandering freely across 360°.
        package var elevationSpeed: Float = 0
        /// What a calm track's own spread and pace add and multiply (ADR 0257).
        package var spread: Float = 0
        package var pace: Float = 1

        package init() {}
    }

    /// Each value that wanders, one wanderer each.
    package enum Wander: Int, CaseIterable {
        case windAngle, windTilt, windStrength, layerAngle, layers, layerSpeed, cloud
        case cloudScale, steer, trail, trailShare, trailSeconds, trailSpread, trailTurn
        case tracerShare, tracerLength, tracerReach, hold, formationPull
        case bank, bankScale, bankLevel, bankSlide, darkShare, sway, orbitSpeed, elevationDrift
    }

    /// The wanderers' periods, in seconds: none faster than a minute or slower than seven.
    static let shortestPeriod: Float = 60
    static let longestPeriod: Float = 420
    /// The calm over which the slow forces come in, fully at its top.
    static let calmRange: ClosedRange<Float> = 0.45...0.7
    /// The push that keeps the frame lit comes in over `fillRise` seconds while the frame is
    /// under its share and goes over `fillFall` once it is `litMargin` over; with no count yet
    /// (no GPU, as in a run of the director alone) it holds at `blindFill`. Some push is always
    /// on for calm music: `restingPush` of it.
    static let fillRise: Float = 40
    static let fillFall: Float = 90
    static let litMargin: Float = 0.08
    static let blindFill: Float = 0.5
    static let restingPush: Float = 0.35
    /// How far a calm frame's sphere widens and its formations' pull gives at the full push.
    package static let widest: Float = 0.45
    static let formationGive: Float = 0.75
    static let closer: Float = 0.8
    /// How far a showing's full structure stiffens a calm lattice's and columns' pull, in
    /// octaves, past taking back what the push gives (ADR 0291).
    static let structureOctaves: Float = 2
    /// The stops of light a calm frame gains, fully sparse or fully pushed wide, since the push
    /// spreads the same light over about three times the room; and how fast it follows.
    static let sparseLight: Float = 1.5
    static let sparseSeconds: Float = 4
    /// The banks' wavenumber in the middle of its wander, in 1/u: about one and a half
    /// waves across the sphere at its widest; how fast their waves slide, as a share of the
    /// calm top speed, and each wave's own rate of that.
    static let bankWaves: Float = 3
    package static let bankSlide: Float = 0.5
    static let bankRates = SIMD4<Float>(1, -0.73, 0.61, -1.17)
    /// How much of the banks give, all of it once the frame is `bankSparse` short of its lit
    /// share, as a share of it; the rest gives on to `bankEmpty` short, and the mirror's fold
    /// with it, where a look that gathers the flock, as the mirror does, still left half the
    /// frame black.
    static let bankGive: Float = 0.65
    static let bankSparse: Float = 0.15
    static let bankEmpty: Float = 0.3
    /// How far short of its lit share, as a share of it, a calm frame lets the form's aim go,
    /// all of it at the top; and how long the aim's give takes, so the form moves back no
    /// faster than the aim drifts (0.05 frame halves a second at most, the drift 0.063).
    static let aimSparse: ClosedRange<Float> = 0.05...0.1
    static let aimSeconds: Float = 8
    /// At full banks, what the flock's settling density is multiplied by, and how much of its
    /// separation gives.
    static let bankSettle: Float = 2.5
    static let bankParting: Float = 0.5
    /// How far a calm haze goes toward white, and the share of particles that keep their
    /// color, fully saturated: mostly black and white with a few saturated specks.
    static let calmWhite: Float = 0.85
    package static let colored: Float = 0.06
    /// A new track's wanderers take over from the last one's over this many seconds, so its
    /// seed moves no value in one frame.
    static let reseedSeconds: Float = 20
    /// Trails come in over `trailRise` seconds once the flock is slow enough, and go over
    /// `trailFall`.
    static let trailRise: Float = 20
    static let trailFall: Float = 3
    /// The fastest the trailing share slides through the particles: once around in this many
    /// seconds.
    static let trailTurnSeconds: Float = 600

    /// The sway's reach at Sway 1: its drift, turn and breath, each at its farthest.
    static let swayReach = SIMD4<Float>(0.02, 0.02, 0.026, 0.03)
    /// Its periods, in seconds, for calm music; music that isn't calm sways
    /// `restlessSway` times faster and `restlessReach` as far. Under `stillAt` of its
    /// wanderer it holds still.
    static let swayPeriods = SIMD4<Float>(41, 53, 67, 31)
    static let restlessSway: Float = 1.8
    static let restlessReach: Float = 0.35
    static let stillAt: ClosedRange<Float> = -0.4...0.2
    /// Calm camera orbit speed wander: octaves of swing around a mild lift, plus the peak
    /// gentle elevation drift as a share of base orbit speed (ADR 0256).
    /// The push a field takeover's haze has at full weight, against the calm's resting push and
    /// full push (ADR 0257).
    static let fieldPush: Float = 0.8
    static let calmOrbitOctaves: Float = 1.5
    static let calmOrbitLift: Float = 0.35
    static let elevationDriftShare: Float = 0.35

    package private(set) var frame = Frame()
    /// Where the sway's four motions are in their turns, in radians, kept apart so a change of
    /// their rate doesn't make them jump.
    private var swayPhase = SIMD4<Float>.zero
    private var rates: [Float] = []
    private var rates2: [Float] = []
    private var phases: [Float] = []
    private var phases2: [Float] = []
    private var seconds: Float = 0
    private var trailRamp: Float = 0
    private var gradation: TrailGradation
    /// How this track differs from other calm ones (ADR 0257).
    private(set) var variety: AmbientVariety
    /// The wanderers' values when the last track's seed gave way, which a new one's take over
    /// from by `reseeded`, 0 to 1.
    private var old: [Float]?
    private var reseeded: Float = 1

    package init(seed: UInt32) {
        (rates, rates2, phases, phases2) = Self.wanderers(seed)
        gradation = TrailGradation(seed: seed)
        variety = AmbientVariety(seed: seed)
    }

    /// The wanderers' rates and phases for `seed`.
    private static func wanderers(_ seed: UInt32) -> ([Float], [Float], [Float], [Float]) {
        var random = SeededRandom(seed: seed ^ 0xA5A5_5A5A)
        var made: ([Float], [Float], [Float], [Float]) = ([], [], [], [])
        for _ in Wander.allCases {
            let period =
                shortestPeriod * pow(longestPeriod / shortestPeriod, random.next())
            made.0.append(2 * .pi / period)
            made.1.append(2 * .pi / period * (1.7 + random.next()))
            made.2.append(2 * .pi * random.next())
            made.3.append(2 * .pi * random.next())
        }
        return made
    }

    /// A new track's seed: its wanderers take over over `reseedSeconds`, and what the frame
    /// has eased to (the push, the trails, the layers' slide) carries on, so nothing jumps.
    /// A reseed during another's crossfade fades from the blend shown, so nothing steps.
    mutating func reseed(_ seed: UInt32) {
        old = Wander.allCases.map(wander)
        (rates, rates2, phases, phases2) = Self.wanderers(seed)
        gradation.reseed(seed)
        variety.reseed(seed)
        reseeded = 0
    }

    /// The wanderer of `value` now, -1 to 1.
    package func wander(_ value: Wander) -> Float {
        let index = value.rawValue
        func at(_ r: [Float], _ r2: [Float], _ p: [Float], _ p2: [Float]) -> Float {
            (sin(r[index] * seconds + p[index]) + 0.5 * sin(r2[index] * seconds + p2[index]))
                / 1.5
        }
        let now = at(rates, rates2, phases, phases2)
        guard let old, reseeded < 1 else { return now }
        let x = reseeded * reseeded * (3 - 2 * reseeded)
        return old[index] * (1 - x) + now * x
    }

    /// What the banks are multiplied by for a frame `sparse` short of its lit share.
    static func loosened(sparse: Float) -> Float {
        let rest = TrackCharacter.smooth(sparse, bankSparse...bankEmpty)
        return (1 - bankGive * min(sparse / bankSparse, 1)) * (1 - rest)
    }

    /// Whether `calm` is calm enough for the slow forces and the hold, half way in.
    static func isCalm(_ calm: Float) -> Bool {
        TrackCharacter.smooth(calm, calmRange) >= 0.5
    }

    /// The frame for a step of `dt` with the track's `calm` as shown, the directed top speed,
    /// the `lit` share of the frame the GPU last counted, the panel's values and the focus
    /// hold's lean as shown (`FocusHold.shown`), which moves the lit share held and the banks.
    package mutating func step(
        dt: Float, calm: Float, topSpeed: Float, lit: Float?, base: TuningValues,
        field: FieldTakeover.Frame = .none, focus: Float = 0,
        trailMoment: TrailGradation.Moment? = nil
    ) -> Frame {
        seconds += dt
        reseeded = min(reseeded + dt / Self.reseedSeconds, 1)
        let depth = base.float(.slowDrift)
        func w(_ value: Wander) -> Float { depth * wander(value) }
        func share(_ seconds: Float) -> Float { SongCues.share(dt, seconds) }
        let gate = TrackCharacter.smooth(calm, Self.calmRange)
        // A field takeover brings the haze's forces to music that isn't calm (ADR 0257).
        let take = field.weight
        let profile = field.profile
        let hazed = max(gate, take)
        gradation.step(dt: dt, moment: trailMoment ?? TrailGradation.Moment(calm: calm))
        variety.step(dt: dt, amount: base.float(.ambientVariety))
        // The track's push and pull apply only as the haze does, the calm's gate or a takeover.
        let temper = AmbientVariety.Values().mixed(with: variety.shown, hazed)
        let calmTemper = variety.shown
        let target = FocusHold.litShare(base.float(.litShare), shown: focus)

        frame.calm = gate
        // The push that keeps the frame lit, slowly, and only for calm music.
        if gate <= 0 {
            frame.fill = max(frame.fill - dt / Self.fillRise, 0)
        } else if let lit {
            if lit < target {
                frame.fill = min(frame.fill + dt / Self.fillRise, 1)
            } else if lit > target + Self.litMargin {
                frame.fill = max(frame.fill - dt / Self.fillFall, 0)
            }
        } else {
            frame.fill += (Self.blindFill - frame.fill) * share(Self.fillRise)
        }
        let sparse = lit.map { min(max((target - $0) / max(target, 1e-3), 0), 1) } ?? 0
        frame.sparse += (sparse - frame.sparse) * share(Self.sparseSeconds)
        let push =
            max(
                gate * (Self.restingPush + (1 - Self.restingPush) * frame.fill),
                take * Self.fieldPush * profile.steer)

        // The haze: layers that drift past each other, stacked square to the wind, and a
        // cloud's large curl, the way and the count turning over minutes.
        let azimuth = Float.pi * w(.windAngle)
        let tilt = 0.4 * w(.windTilt)
        let wind = SIMD3(cos(azimuth) * cos(tilt), sin(tilt), sin(azimuth) * cos(tilt))
        let side = simd_normalize(simd_cross(wind, SIMD3(0, 1, 0)))
        let over = simd_cross(side, wind)
        let turn = Float.pi * w(.layerAngle)
        frame.windAxis = wind
        frame.layerAxis = cos(turn) * side + sin(turn) * over
        frame.steer = base.float(.ambientWind) * push * exp2(0.4 * w(.steer)) * temper.push
        frame.windSpeed = topSpeed * (0.8 + 0.2 * w(.windStrength))
        frame.layers = min(
            max(
                base.float(.hazeLayers) * exp2(0.6 * w(.layers))
                    * (1 + take * (profile.layers - 1)), 1), 8)
        let slide = 0.05 * exp2(0.8 * w(.layerSpeed)) * dt
        frame.layerPhase += SIMD2(slide, -0.7 * slide)
        frame.layerPhase -= (frame.layerPhase / (2 * .pi)).rounded(.down) * 2 * .pi
        frame.cloud = 0.5 + 0.4 * w(.cloud) + take * (profile.cloud - 0.5)
        frame.cloudScale = 0.8 * exp2(0.5 * w(.cloudScale)) * (1 + take * (profile.cloud - 0.5))
        frame.cloudSeconds += dt * 0.3
        // The banks: a few cells across the sphere, sliding at a share of the calm top speed,
        // each wave its own way, so fronts form and dissolve.
        // A frame short of its lit share loosens its banks, which leave black between them.
        let loosened = Self.loosened(sparse: frame.sparse)
        frame.mirror =
            1 - gate * TrackCharacter.smooth(frame.sparse, Self.bankSparse...Self.bankEmpty)
        frame.bank =
            base.float(.hazeBanks) * exp2(0.5 * w(.bank)) * loosened * temper.pull
            * (1 + take * (profile.bank - 1)) * FocusHold.banks(shown: focus)
        frame.bankScale =
            Self.bankWaves * exp2(0.4 * w(.bankScale)) * (1 + take * (profile.bankScale - 1))
        frame.bankLevel = 0.15 * w(.bankLevel)
        let bankSlide =
            Self.bankSlide * topSpeed * frame.bankScale * exp2(0.6 * w(.bankSlide)) * dt
        frame.bankPhase += bankSlide * Self.bankRates
        frame.bankPhase -= (frame.bankPhase / (2 * .pi)).rounded(.down) * 2 * .pi
        let banked = hazed * min(base.float(.hazeBanks), 1) * loosened
        frame.settle = 1 + (Self.bankSettle - 1) * banked
        frame.separation = 1 - Self.bankParting * banked
        frame.white = Self.calmWhite * max(gate, take * profile.white)
        frame.reach = 1 + Self.widest * gate * frame.fill * min(temper.push, 1.5)
        frame.distance = 1 - Self.closer * gate * frame.fill
        frame.formationGive = Self.formationGive * push
        frame.formationWander = exp2(0.3 * w(.formationPull))
        frame.formationTemper = temper.pull
        frame.formationPull = frame.formationPull(structure: 0)
        frame.light = exp2(Self.sparseLight * gate * max(frame.sparse, frame.fill))
        // An aim far off the center on the haze seen close leaves a third of the frame black,
        // which the push, whole by then, can't light.
        let aimed = 1 - gate * TrackCharacter.smooth(frame.sparse, Self.aimSparse)
        frame.aim += (aimed - frame.aim) * share(Self.aimSeconds)

        // Slow trails come in while the flock is slower than the speed they end at.
        // The gradation (ADR 0257) sets how much trail the track has, what speed it ends at,
        // how long it lasts and how thick it is.
        let graded = gradation.frame(calm: calm, wander: wander(.trail), base: base)
        let end = base.float(.trailSpeed) * graded.endSpeed
        let slow = 1 - TrackCharacter.smooth(topSpeed, 0.6 * end...end)
        trailRamp += (slow - trailRamp) * share(slow > trailRamp ? Self.trailRise : Self.trailFall)
        frame.trail =
            base.float(.slowTrailLight) * trailRamp * exp2(0.5 * w(.trail)) * graded.weight
        frame.trailShare = base.float(.slowTrails) * (0.6 + 0.4 * w(.trailShare)) * graded.share
        frame.trailSeconds =
            base.float(.slowTrailSeconds) * exp2(0.7 * w(.trailSeconds)) * graded.seconds
        frame.trailSpread = base.float(.slowTrailSpread) * (1 + 0.75 * w(.trailSpread))
        frame.darkShare = base.float(.darkTrails) * (0.6 + 0.4 * w(.darkShare)) * graded.dark
        frame.trailEndScale = graded.endSpeed
        frame.tailFadeScale = graded.fade
        frame.trailLevel = graded.level
        frame.trailStart += dt / Self.trailTurnSeconds * (0.6 + 0.4 * w(.trailTurn))
        frame.trailStart -= frame.trailStart.rounded(.down)

        frame.tracerShare = exp2(1.2 * w(.tracerShare))
        frame.tracerLength = base.float(.tracerLength) * (0.6 + 0.4 * w(.tracerLength))
        frame.tracerReach = 0.3 * (1 + w(.tracerReach))
        frame.hold = base.float(.ambientHold) * exp2(0.5 * w(.hold))

        // The sway: calm music sways farther and slower; its own wanderer, not scaled by the
        // drift's depth, holds it still at times.
        let settled = TrackCharacter.smooth(calm, 0.2...0.7)
        let pace = Self.restlessSway + (1 - Self.restlessSway) * settled
        swayPhase += dt * pace * 2 * .pi / Self.swayPeriods
        swayPhase -= (swayPhase / (2 * .pi)).rounded(.down) * 2 * .pi
        let reach =
            base.float(.sway) * (Self.restlessReach + (1 - Self.restlessReach) * settled)
            * TrackCharacter.smooth(wander(.sway), Self.stillAt)
        let wave = SIMD4(sin(swayPhase.x), sin(swayPhase.y), sin(swayPhase.z), sin(swayPhase.w))
        frame.sway = reach * Self.swayReach * (wave + SIMD4(0, 0, 0, 1)) * SIMD4(1, 1, 1, 0.5)
        frame.orbitSpeed =
            1 + gate * (exp2(Self.calmOrbitOctaves * w(.orbitSpeed) + Self.calmOrbitLift) - 1)
        // The slow trails lie in the screen, so a faster orbit would smear them across it:
        // they shorten by as much as the orbit speeds up, and stay crisp.
        frame.trailSeconds /= max(frame.orbitSpeed, 1)
        frame.elevationSpeed =
            base.float(.orbitSpeed) * Self.elevationDriftShare * w(.elevationDrift)
            * (0.4 + 0.6 * gate)
        frame.spread = gate * calmTemper.spread
        frame.pace = 1 + gate * (calmTemper.pace - 1)
        return frame
    }
}

extension Ambience.Frame {
    /// The lattice's and the columns' pull for a showing of `structure`, 0 to 1 (ADR 0291): by
    /// the calm's gate times it, the push gives back less of the pull, none at the full
    /// product, and the pull stiffens by up to `Ambience.structureOctaves`. At 0, and on music
    /// that isn't calm, it is `formationPull` exactly.
    package func formationPull(structure: Float) -> Float {
        let firm = calm * structure
        return (1 - formationGive * (1 - firm)) * formationWander * formationTemper
            * exp2(Ambience.structureOctaves * firm)
    }
}
