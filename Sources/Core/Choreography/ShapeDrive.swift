import Foundation
import simd

/// What the music does to the shape library's formations (ADR 0260), through four numbers the
/// shader reads: a phase that turns once a phrase, a twist, the kick's pump and a spin. Their
/// rates are fixed constants the music moves, not panel values: each shows one cue (the tempo,
/// the build, the kick, the mids), which a wander would blur, and the shapes' strength is
/// Formation Pull, which the director already moves. Phase and spin accumulate and never reset in a track;
/// every rate eases. `startTrack` resets all of it; a seek resets nothing, as a seek moves the
/// song's position and not the picture.
///
/// It also draws each shape's variant from the track's seed when a look starts, retying a torus
/// knot's (p, q) or a sphere's lobes on a phrase downbeat as a crossfade of two weights.
package struct ShapeDrive {
    /// What it hears and is told in a frame.
    package struct Moment {
        package var dt: Float
        var bpm: Float = 0
        var isLocked = false
        package var beatSeconds: Float = 0.5
        /// The first beat of a phrase.
        var phraseDownbeat = false
        /// The low onset's pulse, 0 to 1.
        package var lowOnset: Float = 0
        /// The mean of the mid bands, 0 to 1.
        var mids: Float = 0
        var drive: Float = 0
        package var build: Float = 0
        package var calm: Float = 0
        /// Under Slow Body (plan item 29): the calm the body behaves as (`BodyPace.calm`), which
        /// the organic forms' flow and the form's body follow, and what the spin is multiplied
        /// by (`BodyPace.motion`). The pump and the music's push on the form's edge keep the
        /// music's own calm.
        var bodyCalm: Float = 0
        var bodyPace: Float = 1
        /// How hard the track is, 0 to 1 (`TrackCharacter.Traits.hardness`).
        var hardness: Float = 0
        /// The formation of the look now.
        package var formation = Formation.ribbons
        /// A burst or comet runs or has just, or the flock gathers for a planned event.
        var busy = false
        /// The camera's side of the formations' axis: the dot of its way back from the center
        /// with the axis, -1 to 1. The tunnel's rings come toward it.
        package var cameraAlong: Float = 1
        /// For the audio-reactive shapes (wave 2): the 16 live bands, 0 to 1; a new low onset,
        /// a kick; the onsets a second; the intensity; how busy the arrangement is, 0 to 1;
        /// the first beat of a bar; a section's start; and the shape's lead voice's pitch
        /// class, 0 for C to 11 for B, nil with no lead or none heard.
        package var bands = SIMD16<Float>.zero
        var kicked = false
        var onsetRate: Float = 0
        var intensity: Float = 0
        package var arrangement: Float = 0
        var barBegan = false
        var sectionStart = false
        package var note: Int?
        /// Whether cymatics follows each new note a beat after the last, or waits
        /// `LeadVoice.easeSeconds`, the lead's channel gliding (`LeadChannels`).
        var noteFast = true
        /// The cover's lean a lead voice gives and how far it takes it (`ShapeOrganic`).
        var lean: Float = 0
        var leanPull: Float = 0
        /// Form Clarity: how far a calm figure's stream is narrowed (`ShapeOrganic.narrowed`)
        /// and the bound is drawn out along the tunnel's walls (`BoundOutline.Walls`).
        var clarity: Float = 0
        /// Hard Views (`HardFormView`).
        var hardViews: Float = 0
        /// How far the camera rests on a hard track's quiet stretch (`CameraCuts.still`).
        var still: Float = 0
        /// How far the look has no formation of its own (`LookShape.free`).
        var free: Float = 0
        /// The formations' axis, which the tunnel's walls run along.
        var axis = SIMD3<Float>(0, 1, 0)
    }

    package struct Frame: Equatable {
        package var params = SIMD4<Float>.zero
        package var mix = ShapeMix()
        package var music = ShapeMusic.Frame()
        package var organic = ShapeOrganic.Frame.legacy
        package var body = FormBody.Frame.neutral
    }

    /// A phrase's beats, over which the phase turns once.
    static let phraseBeats: Float = 16
    /// The phase's rate with no tempo locked, in radians a second.
    static let restingRate: Float = 0.15
    /// How long the pump takes to fall to 1/e, and the share of it a fully calm track keeps.
    static let pumpSeconds: Float = 0.15
    static let calmPump: Float = 0.3
    /// How long the rates take to ease, in seconds, and the twist's in beats.
    static let rateSeconds: Float = 1
    static let twistBeats: Float = 2
    /// A variant crossfade's beats, and its seconds with no tempo locked.
    static let fadeBeats: Float = 2
    package static let fadeSeconds: Float = 1
    /// A retie a change of look interrupts finishes in this long at most, and the incoming
    /// shape then rises at most this much a second, whole over a second, so it arrives at the
    /// pace of a change of look and no weight moves 0.05 in a frame at 60 fps.
    static let finishSeconds: Float = 0.8
    static let riseRate: Float = 1
    /// The spin's rate at rest and the mids' addition, in radians a second, and the share of it
    /// a Möbius strip keeps. Past about 0.8 radians a second a galaxy's rim outruns the
    /// flock's top speed and smears (99u's Legibility), so the loudest mids stop there.
    static let restingSpin: Float = 0.1
    static let spinPerMid: Float = 0.7
    static let mobiusSpin: Float = 0.25
    /// The fastest the loudest mids spin a shape, which a held shape still keeps up with.
    static var fastestSpin: Float { restingSpin + spinPerMid }
    /// The tunnel's scroll in radians a second at rest and the drive's addition.
    static let tunnelRate: Float = 0.3
    static let tunnelPerDrive: Float = 1.5
    /// The camera's side the scroll is whole from, so a camera passing across the axis turns
    /// it through 0 instead of flipping it.
    static let towardCamera: Float = 3

    private struct Fade {
        var kind: ShapeKind
        var from: Float
        var to: Float
        var progress: Float = 0
        var seconds: Float
        /// A change of look came during it, so it finishes within `finishSeconds`.
        var finishing = false
    }

    package private(set) var phase = 0.0
    package private(set) var spin = 0.0
    private(set) var twist: Float = 1
    private(set) var pump: Float = 0
    private(set) var phaseRate = ShapeDrive.restingRate
    private(set) var spinRate = ShapeDrive.restingSpin
    private var random: SeededRandom
    /// Each shape's variant once drawn; one not drawn yet keeps the look's own.
    private var variants: [ShapeKind: Float] = [:]
    private var fade: Fade?
    private var formation: Formation?
    /// The mix of the last frame, whose shapes keep their variants.
    private var shown = ShapeMix()
    /// The most a shape other than `exempt`, the retied one, may weigh while a retie that a
    /// change of look interrupted finishes, rising after it: the shader has two slots, and
    /// three entries would drop one at once.
    private var cap: Float = 1
    private var exempt: ShapeKind?
    /// Seconds since the last variant crossfade started, which a melody's note waits a beat
    /// after.
    private var sinceFade = Float.infinity
    var music: ShapeMusic
    /// The organic treatment's values, drawn per showing from a seed of their own, so the
    /// variants' draws stay as they were (ADR 0276).
    var organic: ShapeOrganic
    /// Where the form sits in the frame, drifting from a seed of its own.
    var body: FormBody

    package init(seed: UInt32 = 1) {
        random = SeededRandom(seed: seed ^ 0x0260_5EED)
        music = ShapeMusic(seed: seed)
        organic = ShapeOrganic(seed: seed)
        body = FormBody(seed: seed)
    }

    /// A new track: the draws start over from `seed`, or with none go on, as the director's
    /// other picks do. Nothing else does, since a shape still showing would jump: the phase,
    /// spin, twist and rates ease on from where they are, a retie finishes, and a shape keeps
    /// its variant until it is gone; the next look of a shape not showing draws its own.
    package mutating func startTrack(seed: UInt32?) {
        if let seed {
            random = SeededRandom(seed: seed ^ 0x0260_5EED)
            let showing = [shown.first, shown.second].contains { $0.kind == .subFlocks }
            music.reseed(seed, showing: showing)
            organic.reseed(seed)
            body.reseed(seed)
        }
        formation = nil
    }

    /// The variant drawn for `kind`, nil before one is.
    package func variant(of kind: ShapeKind) -> Float? { variants[kind] }

    /// Whether a variant crossfade is under way.
    var isRetying: Bool { fade != nil }

    /// The numbers for the shader and `look` with each variant this has drawn, after a frame of
    /// `moment`.
    package mutating func advance(_ moment: Moment, look: ShapeMix) -> Frame {
        let dt = moment.dt
        let beat = moment.isLocked ? moment.beatSeconds : 1
        let tunnel = moment.formation == .tunnel
        let phaseAim =
            tunnel
            ? 2 * .pi * (Self.tunnelRate + Self.tunnelPerDrive * moment.drive)
                * min(max(Self.towardCamera * moment.cameraAlong, -1), 1)
            : (moment.isLocked
                ? 2 * .pi * moment.bpm / 60 / Self.phraseBeats : Self.restingRate)
        let spinAim =
            (Self.restingSpin + Self.spinPerMid * moment.mids)
            * (moment.formation == .mobius ? Self.mobiusSpin : 1) * moment.bodyPace
        let twistAim =
            moment.formation == .galaxy ? 0.6 + 1.6 * moment.build : 1 + 0.5 * moment.drive
        if dt > 0 {
            let rate = SongCues.share(dt, Self.rateSeconds)
            phaseRate += (phaseAim - phaseRate) * rate
            spinRate += (spinAim - spinRate) * rate
            twist += (twistAim - twist) * SongCues.share(dt, Self.twistBeats * beat)
            phase += Double(phaseRate * dt)
            spin += Double(spinRate * dt)
            let kick = moment.lowOnset * (1 - (1 - Self.calmPump) * moment.calm)
            pump = max(pump * exp(-dt / Self.pumpSeconds), kick)
        }
        // A change of look lets a running retie finish: cutting it short would snap the new
        // variant's share back to the old one.
        let started = moment.formation != formation
        if started {
            formation = moment.formation
            drawVariant(for: moment.formation.shapeKind, moment)
            organic.draw(for: moment.formation)
            body.draw()
        }
        sinceFade += dt
        retie(moment, started: started, look: look)
        let others = [look.first, look.second].contains {
            $0.kind != .none && $0.weight > 0 && $0.kind != fade?.kind
        }
        if var running = fade {
            if started || others {
                running.finishing = true
                (cap, exempt) = (0, running.kind)
            }
            let seconds =
                running.finishing ? min(running.seconds, Self.finishSeconds) : running.seconds
            running.progress = min(running.progress + dt / seconds, 1)
            if running.progress >= 1 {
                variants[running.kind] = running.to
                fade = nil
            } else {
                fade = running
            }
        } else {
            cap = min(cap + Self.riseRate * dt, 1)
            if cap >= 1 { exempt = nil }
        }
        var entries: [ShapeMix.Entry] = []
        for var entry in [look.first, look.second] where entry.kind != .none {
            if entry.kind != exempt { entry.weight = min(entry.weight, cap) }
            if let fade, fade.kind == entry.kind {
                let x = fade.progress * fade.progress * (3 - 2 * fade.progress)
                entries.append(
                    ShapeMix.Entry(
                        kind: entry.kind, variant: fade.from, weight: entry.weight * (1 - x)))
                entries.append(
                    ShapeMix.Entry(kind: entry.kind, variant: fade.to, weight: entry.weight * x))
            } else {
                entries.append(
                    ShapeMix.Entry(
                        kind: entry.kind, variant: variants[entry.kind] ?? entry.variant,
                        weight: entry.weight))
            }
        }
        shown = ShapeMix(strongestOf: entries)
        let framed = organic.advance(
            ShapeOrganic.Moment(
                dt: dt, intensity: moment.intensity, calm: max(moment.calm, moment.bodyCalm),
                hardness: moment.hardness, kicked: moment.kicked,
                bass: Orbs.lowMean(moment.bands), build: moment.build,
                lean: moment.lean,
                leanPull: moment.leanPull, clarity: moment.clarity,
                hardViews: moment.hardViews, still: moment.still),
            formation: moment.formation, mix: shown)
        let walls = BoundOutline.Walls(
            axis: FlockSpace.formationAxis(moment.axis),
            share: moment.clarity * framed.follow * shown.weight(of: .tunnel))
        // The Möbius strip turns by half the spin, so the spin wraps at two turns, where every
        // shape is where it started.
        return Frame(
            params: SIMD4(
                Float(phase.truncatingRemainder(dividingBy: 2 * .pi)), twist, pump,
                Float(spin.truncatingRemainder(dividingBy: 4 * .pi))),
            mix: shown, music: music.advance(moment, mix: shown),
            organic: framed,
            body: body.advance(
                dt: dt, intensity: moment.intensity, calm: max(moment.calm, moment.bodyCalm),
                swinging: moment.calm, free: moment.free, walls: walls))
    }

    /// The variants each shape draws from: a helix's two or three strands, the knots of the
    /// shader's table, a galaxy's two to four arms, a sphere's lobes.
    static func variants(of kind: ShapeKind) -> [Float] {
        switch kind {
        case .helix: [2, 3]
        case .torusKnot: [0, 1, 2, 3, 4]
        case .galaxy: [2, 3, 4]
        case .sphere: [0, 2, 3, 4]
        case .cymatics: (0..<12).map(Float.init)
        case .attractor: Self.aizawaShows ? [0, 1] : [0]
        case .fountain: [0, 1]
        case .none, .torus, .mobius, .tunnel, .waveTerrain, .landscape, .nova, .subFlocks,
            .mirror, .walls, .columns, .rings:
            []
        }
    }

    /// Draws `kind`'s variant for a look that starts, unless the shape is still showing, from
    /// the last look or the last track, or a retie of it is running, which ends on its own.
    /// Cymatics takes the lead voice's note when there is one, and rain or a fountain is rain
    /// for a calm track; the rest draw from the seed.
    private mutating func drawVariant(for kind: ShapeKind, _ moment: Moment) {
        let choices = Self.variants(of: kind)
        guard !choices.isEmpty, fade?.kind != kind,
            !(shown.first.kind == kind || shown.second.kind == kind)
        else { return }
        variants[kind] =
            switch kind {
            case .cymatics: moment.note.map(Float.init) ?? random.pick(from: choices, avoiding: nil)
            case .fountain: Self.rainShows && moment.calm > Self.rainCalm ? 0 : 1
            default: random.pick(from: choices, avoiding: nil)
            }
    }

    /// The calm over which a track's streams are rain, not a fountain.
    static let rainCalm: Float = 0.5

    /// Whether rain and the Aizawa attractor show. They don't: they wait for the organic
    /// pass (ADR 0260, wave 2), so a calm track's streams are a fountain and the attractor
    /// is Lorenz's.
    static let rainShows = false
    static let aizawaShows = false

    /// Starts a crossfade to another of the shape's variants: a torus knot or a sphere on a
    /// phrase's downbeat; cymatics a beat after the last change on the lead voice's new note,
    /// or `LeadVoice.easeSeconds` after while the shape's lead glides, holding its mode with
    /// no note clear; an attractor on a section's start. Not on the
    /// look's first frame, while the look still eases in from another shape (the shader has
    /// two slots) or with a fade already running, and the phrase's reties not while a burst,
    /// a comet or a gather is (rule 8: that phrase is skipped).
    private mutating func retie(_ moment: Moment, started: Bool, look: ShapeMix) {
        let kind = moment.formation.shapeKind
        guard !started, fade == nil, look.second.weight == 0 else { return }
        let beat = moment.isLocked ? moment.beatSeconds : 0.5
        let current = variants[kind] ?? 0
        let phrase = moment.phraseDownbeat && !moment.busy
        let next: Float
        let beats: Float
        switch kind {
        case .torusKnot, .sphere:
            guard phrase else { return }
            (next, beats) = (random.pick(from: Self.variants(of: kind), avoiding: current), 2)
        case .cymatics:
            let wait = moment.noteFast ? beat : LeadVoice.easeSeconds
            guard let note = moment.note, Float(note) != current, sinceFade >= wait else {
                return
            }
            (next, beats) = (Float(note), 1)
        case .attractor:
            guard moment.sectionStart, Self.variants(of: kind).count > 1 else { return }
            (next, beats) = (random.pick(from: Self.variants(of: kind), avoiding: current), 2)
        default:
            return
        }
        sinceFade = 0
        fade = Fade(
            kind: kind, from: current, to: next,
            seconds: moment.isLocked
                ? beats * moment.beatSeconds : beats / Self.fadeBeats * Self.fadeSeconds)
    }
}

extension ShapeDrive {
    /// A frame with no music, for the director off: the panel's fixed formation, its phase and
    /// spin turning slowly, its variants drawn once.
    package mutating func rest(base: TuningValues, dt: Float, cameraAlong: Float) -> Frame {
        let look = LookDirector.holding(.start, to: LookFrame.fixedLook(base))
        return advance(
            Moment(dt: dt, formation: look.formation, cameraAlong: cameraAlong),
            look: LookShape.of(look).shapes)
    }
}
