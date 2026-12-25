import Analysis
import Foundation

/// Single table-driven orchestrator (ADR 0267) that moves the musical motion, spread-field,
/// orb force, and event parameters on slow seeded wanderers within character-shaped ranges, with
/// section lifts and multi-minute macro morphing so a long track never stays frozen on one
/// look's numbers.
struct ParameterOrchestrator {
    /// Stored values for every parameter orchestrated by this table, allocation-free inside
    /// `Direction`.
    struct Values: Equatable {
        // Flock steer & settling.
        var alignment: Float = 0
        var cohesion: Float = 0
        var separation: Float = 0
        var crowdDensity: Float = 0
        var centerPull: Float = 0
        // Orbs & onset response.
        var orbRepulsion: Float = 0
        var orbShell: Float = 0
        var orbReach: Float = 0
        var onsetKick: Float = 0
        var onsetStrength: Float = 0
        var onsetSwell: Float = 0
        var idleStrength: Float = 0
        var bandStrength: Float = 0
        var orbRadius: Float = 0
        var bandSwell: Float = 0
        var pathRadius: Float = 0
        // Spread field & event physics.
        var spreadDensity: Float = 0
        var spreadSeparation: Float = 0
        var spreadFlowScale: Float = 0
        var spreadFlowSpeed: Float = 0
        var shockKick: Float = 0
        var shockSpeed: Float = 0
        var shockWidth: Float = 0
        var shockReach: Float = 0
        var minorShocks: Float = 0
        var chainLightning: Float = 0
        var rippleSpeed: Float = 0
        var hitLight: Float = 0
        var hitWhite: Float = 0
        var hitSpeed: Float = 0
        var hitSeconds: Float = 0
        var beatPulse: Float = 0
        var cameraPunch: Float = 0
        var thump: Float = 0
        var kickWavePush: Float = 0
        var thumpPush: Float = 0
        var kickSpeedAllowance: Float = 0
        // The older formations' light (ADR 0298).
        var formationLight: Float = 0
        var snareTwistPush: Float = 0
        var snareSpeedAllowance: Float = 0
        // The edge's swing with the music (ADR 0330).
        var edgeSwing: Float = 0
        // The helix's coil family (ADR 0335).
        var coilFamily: Float = 0
        // Cymatics' modes weighted by the bands (ADR 0332).
        var cymaticsBands: Float = 0
        // The nova's burst's throw (ADR 0350).
        var novaBurst: Float = 0
        var burstKick: Float = 0
        var burstSeconds: Float = 0
        var burstSpeed: Float = 0
        var eventAim: Float = 0
        var cometKick: Float = 0
        var cometRadius: Float = 0
        var cometWake: Float = 0
        var cometSeconds: Float = 0
        var cometGlow: Float = 0
        // Director event scales & look dynamics.
        var directorBurst: Float = 0
        var directorComet: Float = 0
        var directorShift: Float = 0
        var formationPull: Float = 0
        var shapeShare: Float = 0
        var selfStir: Float = 0
        var cometSpin: Float = 0
        var cometSpinSeconds: Float = 0
        // Color (ADR 0258).
        var heatColor: Float = 0
        var trailCooling: Float = 0
        var depthHue: Float = 0
        var densityRamp: Float = 0
        // Event odds and the cells' speeds (ADR 0267, 0266).
        var burstIntensity: Float = 0
        var cometIntensity: Float = 0
        var macroEvents: Float = 0
        var fieldTakeovers: Float = 0
        var speedSpread: Float = 0
        // The look mingle (ADR 0281).
        var mingleBars: Float = 0
        var mingleChurn: Float = 0
        var mingleLoose: Float = 0
        var mingleEdge: Float = 0
        // The soft speed limits (ADR 0294).
        var headroom: Float = 0
        var speedKnee: Float = 0
        // The camera's comfort ceiling (ADR 0316).
        var cameraTurnCeiling: Float = 0
        // The calm path's roll's ceiling (ADR 0317).
        var cameraRollCeiling: Float = 0
        // The least an ordinary camera move lasts (ADR 0446).
        var cameraPace: Float = 0
        // The bound's band (ADR 0346).
        var edgeBand: Float = 0
        // Fine structure at high counts (ADR 0416).
        var fineStructure: Float = 0
        // Filaments in the free looks (ADR 0425).
        var filaments: Float = 0
        // The lattice's and the columns' strands (`StrandLength`).
        var strandLength: Float = 0
        // The rings' stack (`RingSpread`).
        var ringSpread: Float = 0
        // The rings' and the lattice's variety (`FormVariety`).
        var formVariety: Float = 0
        // The kick's own levers (ADR 0459).
        var kickThrow: Float = 0
        var loneKick: Float = 0
        var kickHardness: Float = 0
        // How far speeds follow the density (`DensityDrag`, ADR 0477).
        var densityDrag: Float = 0

        subscript(_ tune: Tune) -> Float {
            get {
                switch tune {
                case .alignment: alignment
                case .cohesion: cohesion
                case .separation: separation
                case .crowdDensity: crowdDensity
                case .centerPull: centerPull
                case .orbRepulsion: orbRepulsion
                case .orbShell: orbShell
                case .orbReach: orbReach
                case .onsetKick: onsetKick
                case .onsetStrength: onsetStrength
                case .onsetSwell: onsetSwell
                case .idleStrength: idleStrength
                case .bandStrength: bandStrength
                case .orbRadius: orbRadius
                case .bandSwell: bandSwell
                case .pathRadius: pathRadius
                case .spreadDensity: spreadDensity
                case .spreadSeparation: spreadSeparation
                case .spreadFlowScale: spreadFlowScale
                case .spreadFlowSpeed: spreadFlowSpeed
                case .shockKick: shockKick
                case .shockSpeed: shockSpeed
                case .shockWidth: shockWidth
                case .shockReach: shockReach
                case .minorShocks: minorShocks
                case .chainLightning: chainLightning
                case .rippleSpeed: rippleSpeed
                case .hitLight: hitLight
                case .hitWhite: hitWhite
                case .hitSpeed: hitSpeed
                case .hitSeconds: hitSeconds
                case .beatPulse: beatPulse
                case .cameraPunch: cameraPunch
                case .thump: thump
                case .kickWavePush: kickWavePush
                case .thumpPush: thumpPush
                case .kickSpeedAllowance: kickSpeedAllowance
                case .formationLight: formationLight
                case .snareTwistPush: snareTwistPush
                case .snareSpeedAllowance: snareSpeedAllowance
                case .edgeSwing: edgeSwing
                case .coilFamily: coilFamily
                case .cymaticsBands: cymaticsBands
                case .novaBurst: novaBurst
                case .burstKick: burstKick
                case .burstSeconds: burstSeconds
                case .burstSpeed: burstSpeed
                case .eventAim: eventAim
                case .cometKick: cometKick
                case .cometRadius: cometRadius
                case .cometWake: cometWake
                case .cometSeconds: cometSeconds
                case .cometGlow: cometGlow
                case .directorBurst: directorBurst
                case .directorComet: directorComet
                case .directorShift: directorShift
                case .formationPull: formationPull
                case .shapeShare: shapeShare
                case .selfStir: selfStir
                case .cometSpin: cometSpin
                case .cometSpinSeconds: cometSpinSeconds
                case .heatColor: heatColor
                case .trailCooling: trailCooling
                case .depthHue: depthHue
                case .densityRamp: densityRamp
                case .burstIntensity: burstIntensity
                case .cometIntensity: cometIntensity
                case .macroEvents: macroEvents
                case .fieldTakeovers: fieldTakeovers
                case .speedSpread: speedSpread
                case .mingleBars: mingleBars
                case .mingleChurn: mingleChurn
                case .mingleLoose: mingleLoose
                case .mingleEdge: mingleEdge
                case .headroom: headroom
                case .speedKnee: speedKnee
                case .cameraTurnCeiling: cameraTurnCeiling
                case .cameraRollCeiling: cameraRollCeiling
                case .cameraPace: cameraPace
                case .edgeBand: edgeBand
                case .fineStructure: fineStructure
                case .filaments: filaments
                case .strandLength: strandLength
                case .ringSpread: ringSpread
                case .formVariety: formVariety
                case .kickThrow: kickThrow
                case .loneKick: loneKick
                case .kickHardness: kickHardness
                case .densityDrag: densityDrag
                default: preconditionFailure("\(tune) isn't orchestrated")
                }
            }
            set {
                switch tune {
                case .alignment: alignment = newValue
                case .cohesion: cohesion = newValue
                case .separation: separation = newValue
                case .crowdDensity: crowdDensity = newValue
                case .centerPull: centerPull = newValue
                case .orbRepulsion: orbRepulsion = newValue
                case .orbShell: orbShell = newValue
                case .orbReach: orbReach = newValue
                case .onsetKick: onsetKick = newValue
                case .onsetStrength: onsetStrength = newValue
                case .onsetSwell: onsetSwell = newValue
                case .idleStrength: idleStrength = newValue
                case .bandStrength: bandStrength = newValue
                case .orbRadius: orbRadius = newValue
                case .bandSwell: bandSwell = newValue
                case .pathRadius: pathRadius = newValue
                case .spreadDensity: spreadDensity = newValue
                case .spreadSeparation: spreadSeparation = newValue
                case .spreadFlowScale: spreadFlowScale = newValue
                case .spreadFlowSpeed: spreadFlowSpeed = newValue
                case .shockKick: shockKick = newValue
                case .shockSpeed: shockSpeed = newValue
                case .shockWidth: shockWidth = newValue
                case .shockReach: shockReach = newValue
                case .minorShocks: minorShocks = newValue
                case .chainLightning: chainLightning = newValue
                case .rippleSpeed: rippleSpeed = newValue
                case .hitLight: hitLight = newValue
                case .hitWhite: hitWhite = newValue
                case .hitSpeed: hitSpeed = newValue
                case .hitSeconds: hitSeconds = newValue
                case .beatPulse: beatPulse = newValue
                case .cameraPunch: cameraPunch = newValue
                case .thump: thump = newValue
                case .kickWavePush: kickWavePush = newValue
                case .thumpPush: thumpPush = newValue
                case .kickSpeedAllowance: kickSpeedAllowance = newValue
                case .formationLight: formationLight = newValue
                case .snareTwistPush: snareTwistPush = newValue
                case .snareSpeedAllowance: snareSpeedAllowance = newValue
                case .edgeSwing: edgeSwing = newValue
                case .coilFamily: coilFamily = newValue
                case .cymaticsBands: cymaticsBands = newValue
                case .novaBurst: novaBurst = newValue
                case .burstKick: burstKick = newValue
                case .burstSeconds: burstSeconds = newValue
                case .burstSpeed: burstSpeed = newValue
                case .eventAim: eventAim = newValue
                case .cometKick: cometKick = newValue
                case .cometRadius: cometRadius = newValue
                case .cometWake: cometWake = newValue
                case .cometSeconds: cometSeconds = newValue
                case .cometGlow: cometGlow = newValue
                case .directorBurst: directorBurst = newValue
                case .directorComet: directorComet = newValue
                case .directorShift: directorShift = newValue
                case .formationPull: formationPull = newValue
                case .shapeShare: shapeShare = newValue
                case .selfStir: selfStir = newValue
                case .cometSpin: cometSpin = newValue
                case .cometSpinSeconds: cometSpinSeconds = newValue
                case .heatColor: heatColor = newValue
                case .trailCooling: trailCooling = newValue
                case .depthHue: depthHue = newValue
                case .densityRamp: densityRamp = newValue
                case .burstIntensity: burstIntensity = newValue
                case .cometIntensity: cometIntensity = newValue
                case .macroEvents: macroEvents = newValue
                case .fieldTakeovers: fieldTakeovers = newValue
                case .speedSpread: speedSpread = newValue
                case .mingleBars: mingleBars = newValue
                case .mingleChurn: mingleChurn = newValue
                case .mingleLoose: mingleLoose = newValue
                case .mingleEdge: mingleEdge = newValue
                case .headroom: headroom = newValue
                case .speedKnee: speedKnee = newValue
                case .cameraTurnCeiling: cameraTurnCeiling = newValue
                case .cameraRollCeiling: cameraRollCeiling = newValue
                case .cameraPace: cameraPace = newValue
                case .edgeBand: edgeBand = newValue
                case .fineStructure: fineStructure = newValue
                case .filaments: filaments = newValue
                case .strandLength: strandLength = newValue
                case .ringSpread: ringSpread = newValue
                case .formVariety: formVariety = newValue
                case .kickThrow: kickThrow = newValue
                case .loneKick: loneKick = newValue
                case .kickHardness: kickHardness = newValue
                case .densityDrag: densityDrag = newValue
                default: preconditionFailure("\(tune) isn't orchestrated")
                }
            }
        }

        init() {}

        init(base: TuningValues) {
            for spec in ParameterOrchestrator.specs {
                self[spec.tune] = base.float(spec.tune)
            }
        }
    }

    /// Declarative orchestration rule for one `Tune`.
    struct Spec: Sendable {
        var tune: Tune
        var calmFactor: ClosedRange<Float>
        var hardFactor: ClosedRange<Float>
        var buildLift: Float = 0
        var dropLift: Float = 0
        var breakLift: Float = 0
        var spanShift: Float = 0
        var wanderSeconds: Float
        var morphSeconds: Float = 260
        var easeSeconds: Float = 6
        /// The least factor of the panel's value, the lifts and the morph included.
        var floor: Float = 0.2
        /// Whether the value is scaled down by the calm's weight to 0 at `calmClosed`, for a
        /// value calm music holds closed.
        var closesOnCalm = false
        /// Whether the character sets the range in full whatever the Drift Depth: the depth
        /// scales only the wander about the character's centre, the lifts and the morph, so at
        /// depth 0 the value sits at the centre, not at the panel's value.
        var fullCharacter = false

        /// The range music neither calm nor hard wanders in: about the panel's value, from up
        /// to 15% under it to 20% over, within the calm's and the hard's ranges together.
        var neutralFactor: ClosedRange<Float> {
            let low = max(min(calmFactor.lowerBound, hardFactor.lowerBound), 0.85)
            let high = min(max(calmFactor.upperBound, hardFactor.upperBound), 1.2)
            return low...max(high, low)
        }
    }

    /// Inputs from the director for one frame.
    struct Moment {
        var dt: Float
        var driftRate: Float
        var fade: Float
        var depth: Float
        var calm: Float
        var hardness: Float
        var drive: Float
        var isBreakdown: Bool
        var build: Float
        var sectionKind: SongSection.Kind?
        /// The values a lead holds this frame (`LeadChannels`).
        var holds = Holds()
        /// How much of each value's wander toward the top of its range is open, 1 for all:
        /// the track's arc holds the top back (`ArcAnswer`, ADR 0476).
        var top: Float = 1
    }

    /// The values a lead voice holds from wandering (rule 13), each by an amount, 0 for none
    /// to 1 for whole: held where it is, or with an aim, 0 to 1, taken across its character's
    /// range to the aim, the lifts and the morph left out. At an amount of 0 the value is
    /// the one it would be with no hold, to the bit.
    struct Holds: Equatable, Sendable {
        /// The values a lead may hold, one lane each.
        static let tunes: [Tune] = [.formationPull, .orbRadius, .pathRadius]
        private(set) var amounts = SIMD4<Float>.zero
        private(set) var aims = SIMD4<Float>.zero
        /// One bit a lane: whether its hold has an aim.
        private(set) var aimed: UInt8 = 0

        /// Holds `tune` by `amount`, toward `aim` if there is one.
        mutating func hold(_ tune: Tune, by amount: Float, toward aim: Float? = nil) {
            guard let lane = Self.tunes.firstIndex(of: tune) else {
                preconditionFailure("\(tune) has no hold")
            }
            amounts[lane] = min(max(amount, 0), 1)
            if let aim {
                aims[lane] = min(max(aim, 0), 1)
                aimed |= 1 << UInt8(lane)
            }
        }

        /// Whether `lane`'s hold has an aim.
        func isAimed(_ lane: Int) -> Bool { aimed & 1 << UInt8(lane) != 0 }
    }

    /// Complete declarative table driving all newly orchestrated `Tune` parameters.
    static let specs: [Spec] = [
        // Flock steering & density.
        Spec(
            tune: .alignment, calmFactor: 0.7...1.8, hardFactor: 0.9...2.2,
            buildLift: 0.25, dropLift: 0.3, breakLift: -0.15, spanShift: 0.04, wanderSeconds: 95),
        Spec(
            tune: .cohesion, calmFactor: 0.55...1.15, hardFactor: 0.85...1.65,
            buildLift: 0.3, dropLift: 0.15, breakLift: -0.25, wanderSeconds: 110),
        Spec(
            tune: .separation, calmFactor: 0.85...1.28,
            hardFactor: 0.78...1.18, buildLift: -0.1, dropLift: 0.12, breakLift: 0.18,
            wanderSeconds: 105),
        Spec(
            tune: .crowdDensity, calmFactor: 0.72...1.18,
            hardFactor: 0.88...1.42, buildLift: 0.15, dropLift: 0.22, breakLift: -0.15,
            wanderSeconds: 140),
        Spec(
            tune: .centerPull, calmFactor: 0.55...1.1,
            hardFactor: 0.85...1.55, buildLift: 0.35, dropLift: 0.1, breakLift: -0.25,
            wanderSeconds: 120),

        // Orbs & onset response.
        Spec(
            tune: .orbRepulsion, calmFactor: 0.8...1.15,
            hardFactor: 0.85...1.25, buildLift: -0.08, dropLift: 0.15, breakLift: 0.1,
            wanderSeconds: 130),
        Spec(
            tune: .orbShell, calmFactor: 0.9...1.28,
            hardFactor: 0.8...1.22, buildLift: -0.12, dropLift: 0.15, breakLift: 0.12,
            wanderSeconds: 150),
        Spec(
            tune: .orbReach, calmFactor: 0.82...1.32,
            hardFactor: 0.78...1.24, buildLift: 0.1, dropLift: 0.18, breakLift: -0.08,
            wanderSeconds: 165),
        Spec(
            tune: .onsetKick, calmFactor: 0.55...1.05,
            hardFactor: 0.8...1.45, buildLift: 0.2, dropLift: 0.3, breakLift: -0.2,
            wanderSeconds: 90),
        Spec(
            tune: .onsetStrength, calmFactor: 0.65...1.2,
            hardFactor: 0.8...1.55, buildLift: 0.2, dropLift: 0.28, breakLift: -0.15,
            wanderSeconds: 100),
        Spec(
            tune: .onsetSwell, calmFactor: 0.6...1.3,
            hardFactor: 0.8...1.75, buildLift: 0.15, dropLift: 0.35, breakLift: -0.15,
            spanShift: 0.03, wanderSeconds: 115),
        Spec(
            tune: .idleStrength, calmFactor: 0.7...1.4,
            hardFactor: 0.75...1.45, buildLift: 0.1, dropLift: 0.1, breakLift: 0.2,
            wanderSeconds: 155),
        Spec(
            tune: .bandStrength, calmFactor: 0.72...1.28,
            hardFactor: 0.82...1.4, buildLift: 0.15, dropLift: 0.2, breakLift: -0.1,
            wanderSeconds: 135),
        Spec(
            tune: .orbRadius, calmFactor: 0.82...1.3,
            hardFactor: 0.78...1.26, buildLift: -0.05, dropLift: 0.2, breakLift: 0.1,
            wanderSeconds: 170),
        Spec(
            tune: .bandSwell, calmFactor: 0.68...1.25,
            hardFactor: 0.82...1.48, buildLift: 0.18, dropLift: 0.22, breakLift: -0.12,
            wanderSeconds: 125),
        Spec(
            tune: .pathRadius, calmFactor: 0.78...1.28,
            hardFactor: 0.72...1.22, buildLift: -0.12, dropLift: 0.15, breakLift: 0.18,
            wanderSeconds: 185),

        // Spread field & event parameters.
        Spec(
            tune: .spreadDensity, calmFactor: 0.72...1.32,
            hardFactor: 0.82...1.48, buildLift: 0.1, dropLift: 0.15, breakLift: -0.1,
            wanderSeconds: 145),
        Spec(
            tune: .spreadSeparation, calmFactor: 0.8...1.3,
            hardFactor: 0.78...1.28, buildLift: -0.08, dropLift: 0.1, breakLift: 0.15,
            wanderSeconds: 155),
        Spec(
            tune: .spreadFlowScale, calmFactor: 0.72...1.25,
            hardFactor: 0.8...1.4, buildLift: 0.12, dropLift: 0.18, breakLift: -0.1,
            wanderSeconds: 130),
        Spec(
            tune: .spreadFlowSpeed, calmFactor: 0.65...1.35,
            hardFactor: 0.85...1.75, buildLift: 0.2, dropLift: 0.25, breakLift: -0.15,
            wanderSeconds: 118),
        Spec(
            tune: .shockKick, calmFactor: 0.6...1.1,
            hardFactor: 0.85...1.55, buildLift: 0.15, dropLift: 0.3, breakLift: -0.2,
            wanderSeconds: 92),
        Spec(
            tune: .shockSpeed, calmFactor: 0.72...1.15,
            hardFactor: 0.85...1.4, buildLift: 0.1, dropLift: 0.2, breakLift: -0.12,
            wanderSeconds: 122),
        Spec(
            tune: .shockWidth, calmFactor: 0.8...1.45,
            hardFactor: 0.75...1.35, buildLift: -0.08, dropLift: 0.18, breakLift: 0.15,
            wanderSeconds: 138),
        Spec(
            tune: .shockReach, calmFactor: 0.78...1.28,
            hardFactor: 0.82...1.35, buildLift: 0.1, dropLift: 0.22, breakLift: -0.1,
            wanderSeconds: 128),
        Spec(
            tune: .minorShocks, calmFactor: 0.6...1.25,
            hardFactor: 0.8...1.6, buildLift: 0.22, dropLift: 0.25, breakLift: -0.15,
            wanderSeconds: 108),
        Spec(
            tune: .chainLightning, calmFactor: 0.5...1.15,
            hardFactor: 0.8...1.5, buildLift: 0.2, dropLift: 0.35, breakLift: -0.25,
            wanderSeconds: 112),
        Spec(
            tune: .rippleSpeed, calmFactor: 0.72...1.18,
            hardFactor: 0.85...1.38, buildLift: 0.12, dropLift: 0.2, breakLift: -0.1,
            wanderSeconds: 132),
        Spec(
            tune: .hitLight, calmFactor: 0.68...1.25,
            hardFactor: 0.8...1.5, buildLift: 0.15, dropLift: 0.25, breakLift: -0.12,
            wanderSeconds: 102),
        Spec(
            tune: .hitWhite, calmFactor: 0.72...1.08,
            hardFactor: 0.82...1.18, buildLift: 0.08, dropLift: 0.12, breakLift: -0.1,
            wanderSeconds: 148),
        Spec(
            tune: .hitSpeed, calmFactor: 0.7...1.2,
            hardFactor: 0.85...1.42, buildLift: 0.1, dropLift: 0.25, breakLift: -0.15,
            wanderSeconds: 114),
        Spec(
            tune: .hitSeconds, calmFactor: 0.82...1.45,
            hardFactor: 0.72...1.25, buildLift: -0.08, dropLift: 0.12, breakLift: 0.18,
            wanderSeconds: 162),
        Spec(
            tune: .beatPulse, calmFactor: 0.55...1.1,
            hardFactor: 0.85...1.6, buildLift: 0.12, dropLift: 0.3, breakLift: -0.2,
            wanderSeconds: 98),
        Spec(
            tune: .cameraPunch, calmFactor: 0.5...1.1,
            hardFactor: 0.8...1.65, buildLift: 0.1, dropLift: 0.32, breakLift: -0.2,
            wanderSeconds: 104),
        Spec(
            tune: .thump, calmFactor: 0.5...0.9,
            hardFactor: 1.5...3.5, buildLift: 0.12, dropLift: 0.8, breakLift: -0.18,
            wanderSeconds: 106),
        Spec(
            tune: .burstKick, calmFactor: 0.65...1.15,
            hardFactor: 0.85...1.55, buildLift: 0.1, dropLift: 0.3, breakLift: -0.15,
            wanderSeconds: 116),
        Spec(
            tune: .burstSeconds, calmFactor: 0.8...1.38,
            hardFactor: 0.75...1.28, buildLift: -0.08, dropLift: 0.15, breakLift: 0.12,
            wanderSeconds: 158),
        Spec(
            tune: .burstSpeed, calmFactor: 0.72...1.2,
            hardFactor: 0.85...1.42, buildLift: 0.12, dropLift: 0.25, breakLift: -0.15,
            wanderSeconds: 124),
        Spec(
            tune: .eventAim, calmFactor: 0.65...1.35,
            hardFactor: 0.75...1.45, buildLift: -0.1, dropLift: 0.2, breakLift: 0.12,
            wanderSeconds: 136),
        Spec(
            tune: .cometKick, calmFactor: 0.75...1.12,
            hardFactor: 0.82...1.2, buildLift: 0.08, dropLift: 0.15, breakLift: -0.1,
            wanderSeconds: 142),
        Spec(
            tune: .cometRadius, calmFactor: 0.78...1.32,
            hardFactor: 0.75...1.28, buildLift: 0.08, dropLift: 0.15, breakLift: 0.05,
            wanderSeconds: 168),
        Spec(
            tune: .cometWake, calmFactor: 0.72...1.38,
            hardFactor: 0.78...1.42, buildLift: 0.12, dropLift: 0.2, breakLift: 0.08,
            wanderSeconds: 152),
        Spec(
            tune: .cometSeconds, calmFactor: 0.85...1.38,
            hardFactor: 0.75...1.25, buildLift: -0.08, dropLift: 0.1, breakLift: 0.15,
            wanderSeconds: 175),
        Spec(
            tune: .cometGlow, calmFactor: 0.7...1.3,
            hardFactor: 0.82...1.48, buildLift: 0.1, dropLift: 0.22, breakLift: -0.08,
            wanderSeconds: 126),

        // Director event scales & look dynamics.
        Spec(
            tune: .directorBurst, calmFactor: 0.65...1.12,
            hardFactor: 0.85...1.45, buildLift: 0.1, dropLift: 0.25, breakLift: -0.15,
            wanderSeconds: 134),
        Spec(
            tune: .directorComet, calmFactor: 0.65...1.22,
            hardFactor: 0.82...1.45, buildLift: 0.15, dropLift: 0.22, breakLift: 0.1,
            wanderSeconds: 146),
        Spec(
            tune: .directorShift, calmFactor: 0.65...1.2,
            hardFactor: 0.82...1.48, buildLift: 0.12, dropLift: 0.25, breakLift: -0.1,
            wanderSeconds: 154),
        Spec(
            tune: .formationPull, calmFactor: 0.75...1.22,
            hardFactor: 0.82...1.38, buildLift: 0.2, dropLift: 0.15, breakLift: -0.15,
            wanderSeconds: 160),
        // The share of the flock a shape holds (99u): fuller and steadier on calm music, a
        // freer flock around it on hard music and in a drop, a fuller one gathering in a build;
        // under hard music the free share keeps the occupancy off the clump line.
        Spec(
            tune: .shapeShare, calmFactor: 0.95...1.3,
            hardFactor: 0.8...1.05, buildLift: 0.1, dropLift: -0.1, breakLift: 0.1,
            wanderSeconds: 150),
        Spec(
            tune: .selfStir, calmFactor: 0.55...1.5,
            hardFactor: 0.75...1.9, buildLift: 0.25, dropLift: 0.3, breakLift: -0.15,
            wanderSeconds: 115),
        Spec(
            tune: .cometSpin, calmFactor: 0.68...1.3,
            hardFactor: 0.82...1.48, buildLift: 0.12, dropLift: 0.22, breakLift: -0.08,
            wanderSeconds: 144),
        Spec(
            tune: .cometSpinSeconds, calmFactor: 0.8...1.38,
            hardFactor: 0.75...1.28, buildLift: 0.08, dropLift: 0.12, breakLift: 0.15,
            wanderSeconds: 172),

        // Color (ADR 0258): more of the heat and the overlaps turn to color in drops and hard
        // music; the depth hue and the trails' cooling lean in in calm music and breakdowns.
        Spec(
            tune: .heatColor, calmFactor: 0.7...1.1,
            hardFactor: 0.9...1.45, buildLift: 0.1, dropLift: 0.3, breakLift: -0.15,
            wanderSeconds: 150),
        Spec(
            tune: .trailCooling, calmFactor: 0.85...1.5,
            hardFactor: 0.7...1.2, dropLift: -0.1, breakLift: 0.15, wanderSeconds: 175),
        Spec(
            tune: .depthHue, calmFactor: 0.9...1.8,
            hardFactor: 0.6...1.2, buildLift: -0.05, dropLift: 0.05, breakLift: 0.2,
            wanderSeconds: 165),
        Spec(
            tune: .densityRamp, calmFactor: 0.7...1.2,
            hardFactor: 0.9...1.6, buildLift: 0.15, dropLift: 0.3, breakLift: -0.1,
            wanderSeconds: 140),
        // Event odds: the intensity a live burst and a comet need, lower in hard music and in
        // a drop, and the chances of a macro-event and a field takeover.
        Spec(
            tune: .burstIntensity, calmFactor: 1...1.08, hardFactor: 0.94...1.04,
            dropLift: -0.03, wanderSeconds: 190),
        Spec(
            tune: .cometIntensity, calmFactor: 1...1.1, hardFactor: 0.9...1.05,
            dropLift: -0.05, breakLift: 0.05, wanderSeconds: 170),
        Spec(
            tune: .macroEvents, calmFactor: 0.6...1, hardFactor: 0.7...1.3, wanderSeconds: 230),
        Spec(
            tune: .fieldTakeovers, calmFactor: 0.7...1.2, hardFactor: 0.8...1.3,
            breakLift: 0.1, wanderSeconds: 210),
        // The cells' spread of speeds, which the director widens further on calm music.
        Spec(
            tune: .speedSpread, calmFactor: 0.85...1.25, hardFactor: 0.8...1.2,
            buildLift: -0.1, dropLift: 0.1, breakLift: 0.1, wanderSeconds: 120),
        // The look mingle (ADR 0281): long, with slow sides and long switches, on calm music;
        // short, its sides changing on the beat or the bar with quick switches and the pulls
        // held whole, on hard music. A build quickens the side change toward its drop, and a
        // breakdown stretches the length. The floors let a hard mingle reach a bar and its
        // sides a beat. The character sets these ranges in full; the depth scales the wander.
        Spec(
            tune: .mingleBars, calmFactor: 2...4, hardFactor: 0.125...0.5, breakLift: 0.75,
            wanderSeconds: 180, floor: 0.1, fullCharacter: true),
        Spec(
            tune: .mingleChurn, calmFactor: 2...4, hardFactor: 0.25...1, buildLift: -0.6,
            wanderSeconds: 140, floor: 0.25, fullCharacter: true),
        Spec(
            tune: .mingleLoose, calmFactor: 0.5...1.2, hardFactor: 0...0.25, wanderSeconds: 160,
            floor: 0, fullCharacter: true),
        Spec(
            tune: .mingleEdge, calmFactor: 1.5...2.5, hardFactor: 0.3...0.7, wanderSeconds: 150,
            fullCharacter: true),
        // The kick's pushes (ADR 0292), last so every
        // older value keeps its seeded phase: harder on hard music and in a drop, as the thump and
        // the shocks are; the allowance is at most the whole push, so the music only lowers
        // it, most on calm music and in a break.
        Spec(
            tune: .kickWavePush, calmFactor: 0.6...1.1,
            hardFactor: 0.85...1.55, buildLift: 0.15, dropLift: 0.3, breakLift: -0.2,
            wanderSeconds: 96),
        Spec(
            tune: .thumpPush, calmFactor: 0.5...1.15,
            hardFactor: 0.82...1.6, buildLift: 0.12, dropLift: 0.28, breakLift: -0.18,
            wanderSeconds: 110),
        Spec(
            tune: .kickSpeedAllowance, calmFactor: 0.6...1,
            hardFactor: 0.85...1, breakLift: -0.2, wanderSeconds: 120),
        // The soft speed limits' clip (ADR 0294), last for the same reason: hard music and a
        // drop get more room past the top speed, calm music and a break less, so a calm
        // track's few fast particles stay a few; the knee only wanders.
        Spec(
            tune: .headroom, calmFactor: 0.8...1.1, hardFactor: 0.95...1.25, dropLift: 0.15,
            breakLift: -0.1, wanderSeconds: 130),
        Spec(
            tune: .speedKnee, calmFactor: 0.95...1.1, hardFactor: 0.85...1.05,
            wanderSeconds: 140),
        // The older formations' light (ADR 0298), last for the same reason: whole on hard
        // music, where their mixed hues added up to gray, and little on calm music, whose
        // rings the owner likes as they are. The character sets the range in full.
        Spec(
            tune: .formationLight, calmFactor: 0.25...0.5, hardFactor: 1...1.25,
            wanderSeconds: 150, fullCharacter: true),
        // The snare's throw (ADR 0296, ADR 0370), last for the same reason: as the kick's wave's push,
        // a little lighter, and its allowance lowered only.
        Spec(
            tune: .snareTwistPush, calmFactor: 0.55...1.05,
            hardFactor: 0.8...1.45, buildLift: 0.12, dropLift: 0.25, breakLift: -0.2,
            wanderSeconds: 104),
        Spec(
            tune: .snareSpeedAllowance, calmFactor: 0.6...1,
            hardFactor: 0.85...1, breakLift: -0.2, wanderSeconds: 126),
        // The camera's comfort ceiling over a bar (ADR 0316), last for the same reason: lower
        // on calm music, whose camera drifts, a little higher on hard music and at a drop.
        Spec(
            tune: .cameraTurnCeiling, calmFactor: 0.5...0.8, hardFactor: 1...1.2, dropLift: 0.1,
            wanderSeconds: 160),
        // The calm path's roll's ceiling (ADR 0317), last for the same reason: lower on the
        // calmest music. Only the calm path rolls.
        Spec(
            tune: .cameraRollCeiling, calmFactor: 0.6...1, hardFactor: 1...1.2, wanderSeconds: 170),
        // The edge's swing with the music (ADR 0330), last for the same reason: whole on calm
        // music, whose soft edges the owner likes, and less on hard music, whose bound takes
        // little of its softness anyway.
        Spec(
            tune: .edgeSwing, calmFactor: 1...1.25, hardFactor: 0.6...1, wanderSeconds: 140),
        // The helix's coil family (ADR 0335), last for the same reason: whole on calm music,
        // whose helix has room to wind, and a little less on hard music.
        Spec(
            tune: .coilFamily, calmFactor: 1...1.25, hardFactor: 0.7...1, wanderSeconds: 150),
        // Cymatics' modes weighted by the bands (ADR 0332), last for the same reason: whole on
        // hard music, whose bands swing widely, and less on calm music, whose figure then
        // changes mostly with its note.
        Spec(
            tune: .cymaticsBands, calmFactor: 0.6...0.9, hardFactor: 1...1.25,
            wanderSeconds: 130),
        // The nova's burst's throw (ADR 0350), last for the same reason: whole on hard music,
        // whose kicks throw it, and less on calm music, whose nova mostly breathes.
        Spec(
            tune: .novaBurst, calmFactor: 0.5...0.8, hardFactor: 1...1.25, wanderSeconds: 120),
        // The bound's band (ADR 0346), last for the same reason: nearly whole on hard music,
        // whose speed threw the flock onto the grid's guard as a hard-edged disc, and less on
        // calm music, whose flock reaches it less often.
        Spec(
            tune: .edgeBand, calmFactor: 0.6...0.9, hardFactor: 0.85...1, wanderSeconds: 150),
        // Fine structure at high counts (ADR 0416), last for the same reason: nearly whole on
        // hard music, whose edges it sharpens, and a little less on calm music, whose soft
        // sheets the owner keeps for a chosen moment.
        Spec(
            tune: .fineStructure, calmFactor: 0.8...0.95, hardFactor: 0.9...1,
            wanderSeconds: 160),
        // Filaments in the free looks (ADR 0425), last for the same reason: the hard music's
        // whole, and a little less on calm music, whose soft field is a chosen moment.
        Spec(tune: .filaments, calmFactor: 0.75...0.9, hardFactor: 0.9...1, wanderSeconds: 170),
        // The least an ordinary camera move lasts (ADR 0446), last for the same reason: longer
        // on calm music and in a breakdown, shorter on hard music, whose moves keep to its
        // phrases. The character sets the range in full.
        Spec(
            tune: .cameraPace, calmFactor: 1.5...2.5, hardFactor: 0.6...1, breakLift: 0.5,
            wanderSeconds: 180, fullCharacter: true),
        // The lattice's and the columns' strands (`StrandLength`), last for the same reason:
        // long on calm music and in a breakdown, where they reach out from a dense middle,
        // short on hard music and in a drop, whose lines the hits break up.
        Spec(
            tune: .strandLength, calmFactor: 1.2...1.6, hardFactor: 0.3...0.7, dropLift: -0.3,
            breakLift: 0.2, wanderSeconds: 150),
        // The rings' stack along its axis (`RingSpread`), last for the same reason: a build
        // pulls the rings apart and a drop lets them close, eased over the spec's seconds.
        // Closed as the music gets calm: the ambience holds a calm frame lit, open rings leave
        // fewer lit cells, and calm music is loose already.
        Spec(
            tune: .ringSpread, calmFactor: 0.9...1.3, hardFactor: 0.6...1, buildLift: 0.8,
            dropLift: -0.5, breakLift: 0.2, wanderSeconds: 130, closesOnCalm: true),
        // The kick's own levers (ADR 0459), last for the same reason: hard music wanders from
        // about the panel's value to its range's top, and a drop lifts it there whatever the
        // wander; calm music stays under the panel's value. A breakdown lowers none of them,
        // since a heavy kick alone there is the hardest moment a hard track has.
        Spec(
            tune: .kickThrow, calmFactor: 0.55...0.9, hardFactor: 0.95...1.5, dropLift: 0.5,
            wanderSeconds: 100),
        Spec(
            tune: .loneKick, calmFactor: 0.55...0.9, hardFactor: 0.95...1.5, dropLift: 0.5,
            wanderSeconds: 118),
        Spec(
            tune: .kickHardness, calmFactor: 0.55...0.9, hardFactor: 0.95...1.6, dropLift: 0.7,
            wanderSeconds: 108),
        // The rings' and the lattice's variety (`FormVariety`), last for the same reason: a
        // little less on calm music, whose forms are loose already, and more in a build and a
        // drop, where the rings take their own hits.
        Spec(
            tune: .formVariety, calmFactor: 0.7...1, hardFactor: 0.9...1.3, buildLift: 0.2,
            dropLift: 0.3, wanderSeconds: 140),
        // Density Drag (ADR 0477), last for the same reason: hard music wanders from about the
        // panel's value to its top, and a drop lifts it there, so its scatters fly from a heavy
        // body; calm music keeps it low.
        Spec(
            tune: .densityDrag, calmFactor: 0.3...0.6, hardFactor: 0.95...1.5, buildLift: 0.1,
            dropLift: 0.4, breakLift: -0.2, wanderSeconds: 125),
    ]

    /// Maps each orchestrated `Tune` back to its orchestrated value in `values`.
    static func value(of tune: Tune, in values: Values) -> Float? {
        guard let index = indices[tune] else { return nil }
        return values[specs[index].tune]
    }

    private static let indices: [Tune: Int] = Dictionary(
        uniqueKeysWithValues: specs.enumerated().map { ($1.tune, $0) })
    /// Each spec's lane in `Holds`, -1 for one no lead holds.
    private static let holdLanes: [Int] = specs.map { Holds.tunes.firstIndex(of: $0.tune) ?? -1 }

    private static let morphSpread: Float = 0.2
    /// The calm weight at which a value that closes on calm is 0. The weight stays under 1 even
    /// for the calmest music, since neutral music takes a share while the character settles.
    private static let calmClosed: Float = 0.8
    private static let maxSpanRate: Float = 0.22
    private static let reseedSeconds: Float = 8

    private var elapsed: Float = 0
    private var phases: [Float]
    private var morphPhases: [Float]
    /// The drifts the track's values share (ADR 0585).
    private(set) var shared: SharedDrift
    private var offsets = [Float](repeating: 0, count: specs.count)
    private var previousOffsets = [Float](repeating: 0, count: specs.count)
    private var reseedFade: Float = 1

    init(seed: UInt32 = 1) {
        (phases, morphPhases) = Self.makePhases(seed: seed)
        shared = SharedDrift(seed: seed, tunes: Self.specs.map(\.tune))
    }

    /// Crossfades smoothly to a new track's seeded phases without snapping any parameter.
    mutating func startTrack(seed: UInt32) {
        previousOffsets = offsets
        reseedFade = 0
        (phases, morphPhases) = Self.makePhases(seed: seed)
        shared = SharedDrift(seed: seed, tunes: Self.specs.map(\.tune))
    }

    /// Last step's normalized values computed over `base`.
    func current(base: TuningValues) -> Values {
        var values = Values()
        for (index, spec) in Self.specs.enumerated() {
            let baseVal = base.float(spec.tune)
            let range = spec.tune.range
            let span = Float(range.upperBound - range.lowerBound)
            let raw = baseVal + offsets[index] * span
            values[spec.tune] =
                baseVal <= 0
                ? baseVal : min(max(raw, Float(range.lowerBound)), Float(range.upperBound))
        }
        return values
    }

    /// Advances seeded wanderers, character blending, section lifts, and multi-minute morphs,
    /// returning smoothly eased values clamped cleanly within every `Tune`'s range.
    mutating func step(base: TuningValues, moment: Moment) -> Values {
        if moment.dt > 0 {
            elapsed += moment.dt * max(moment.driftRate, 0.25)
            reseedFade = min(reseedFade + moment.dt / Self.reseedSeconds, 1)
        }
        let blend = reseedFade * reseedFade * (3 - 2 * reseedFade)
        let activeScale = moment.fade * min(max(moment.depth, 0), 1)
        // The character's weights, at most 1 together; music neither calm nor hard wanders
        // within each value's neutral range.
        let rawHard = moment.hardness
        let rawCalm = moment.calm * (1 - 0.5 * rawHard)
        let whole = max(rawCalm + rawHard, 1)
        let hardMix = rawHard / whole
        let calmMix = rawCalm / whole
        let neutralMix = 1 - calmMix - hardMix
        let buildWeight =
            max(moment.build, moment.sectionKind == .build ? 1 : 0)
        let dropWeight =
            max(moment.sectionKind == .drop ? 1 : 0, max(moment.drive - 0.55, 0) * 1.4)
        let breakWeight =
            (moment.isBreakdown || moment.sectionKind == .breakdown || moment.sectionKind == .intro)
            ? Float(1) : 0
        let sectionWave =
            buildWeight * 0.8 + dropWeight - breakWeight * 0.7

        let lever = base.float(.sharedDrift)
        shared.step(elapsed: elapsed)

        var values = Values()
        for (index, spec) in Self.specs.enumerated() {
            let baseVal = base.float(spec.tune)
            let range = spec.tune.range
            let lower = Float(range.lowerBound)
            let upper = Float(range.upperBound)
            let span = upper - lower

            var target: Float
            if baseVal <= 0 {
                target = baseVal
            } else {
                let w1 = sin(elapsed * 2 * .pi / spec.wanderSeconds + phases[index])
                let w2 = sin(
                    elapsed * 2 * .pi / (spec.wanderSeconds * 0.618) + phases[index] * 1.7 + 1.1)
                let wander = (w1 + 0.5 * w2) / 1.5
                let ownMorph = sin(elapsed * 2 * .pi / spec.morphSeconds + morphPhases[index])
                let own = min(max(0.5 + 0.5 * (0.75 * wander + 0.25 * ownMorph), 0), 1)
                let u = shared.place(own, at: index, lever: lever, calm: calmMix)
                let macroMorph = shared.place(
                    ownMorph, at: index, over: -1...1, lever: lever, calm: calmMix)

                let neutral = spec.neutralFactor
                let lowFactor =
                    spec.calmFactor.lowerBound * calmMix + spec.hardFactor.lowerBound * hardMix
                    + neutral.lowerBound * neutralMix
                let highFactor =
                    spec.calmFactor.upperBound * calmMix + spec.hardFactor.upperBound * hardMix
                    + neutral.upperBound * neutralMix
                let rawFactor = lowFactor + (highFactor - lowFactor) * u * moment.top
                let sectionLift =
                    spec.buildLift * buildWeight + spec.dropLift * dropWeight
                    + spec.breakLift * breakWeight
                let totalFactor = max(
                    rawFactor + sectionLift + Self.morphSpread * macroMorph * 0.4, spec.floor)
                let shifted =
                    baseVal * totalFactor
                    + spec.spanShift * span * (0.5 + 0.5 * wander + 0.25 * sectionWave)
                let desired: Float
                if spec.fullCharacter {
                    let centre = (lowFactor + highFactor) / 2
                    let moved =
                        rawFactor - centre + sectionLift + Self.morphSpread * macroMorph * 0.4
                    let depth = min(max(moment.depth, 0), 1)
                    let factor = max(centre + moved * depth, spec.floor)
                    desired = baseVal + (baseVal * factor - baseVal) * moment.fade
                } else {
                    desired = baseVal + (shifted - baseVal) * activeScale
                }
                target = min(max(desired, lower), upper)
                if spec.closesOnCalm { target *= max(1 - calmMix / Self.calmClosed, 0) }
                let lane = Self.holdLanes[index]
                if lane >= 0, moment.holds.amounts[lane] > 0 {
                    // A held value aims where it is now, or at its lead's aim across the
                    // character's range.
                    let aim = moment.holds.aims[lane]
                    let held =
                        moment.holds.isAimed(lane)
                        ? min(
                            max(baseVal * (lowFactor + (highFactor - lowFactor) * aim), lower),
                            upper)
                        : min(max(baseVal + offsets[index] * span, lower), upper)
                    // A lead's aimed hold gives way as the music gets hard, to the unled
                    // director's own value: a held form on hard music stays as tight as the
                    // wanderers leave it (rule 6, ADR 0271).
                    let amount =
                        moment.holds.amounts[lane]
                        * (moment.holds.isAimed(lane) ? 1 - hardMix : 1)
                    target += (held - target) * amount
                }
            }

            let targetOffset = span > 0 ? (target - baseVal) / span : 0
            let prev = offsets[index]
            let smoothed: Float
            if moment.dt > 0 {
                let alpha = SongCues.share(moment.dt, spec.easeSeconds)
                var next = prev + (targetOffset - prev) * alpha
                let blended = previousOffsets[index] * (1 - blend) + next * blend
                let maxStep = Self.maxSpanRate * moment.dt
                next = prev + min(max(blended - prev, -maxStep), maxStep)
                smoothed = next
            } else {
                smoothed = prev
            }
            offsets[index] = smoothed
            // A lever the panel sets to 0 is off at once (rule 2), not eased off by the offset
            // it had: Kick Throw 0 throws none from the next frame (ADR 0459).
            values[spec.tune] =
                baseVal <= 0 ? baseVal : min(max(baseVal + smoothed * span, lower), upper)
        }
        return values
    }

    private static func makePhases(seed: UInt32) -> ([Float], [Float]) {
        var rng = SeededRandom(seed: seed ^ 0x04C3_9973)
        var p1: [Float] = []
        var p2: [Float] = []
        p1.reserveCapacity(specs.count)
        p2.reserveCapacity(specs.count)
        for _ in specs {
            p1.append(2 * .pi * rng.next())
            p2.append(2 * .pi * rng.next())
        }
        return (p1, p2)
    }
}
