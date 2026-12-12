import Analysis
import Foundation

/// What the flock does when the map's sound layers change (ADR 0279): with the drums out, the
/// pulse leaves the picture and the flock loosens and drifts; when they come back it tightens
/// at once, on the bar; with the bass out a while, it loses weight; and while a voice sings
/// after a quiet stretch, it gathers toward a more coherent figure.
/// All of it comes from the played position and the track's `LayerEvents`, so a seek shows the
/// state there within a beat and nothing carries over a seek or a track change. It gives way
/// to a takeover, a macro-event, a field, a drop's move or its lead-in holding the flock, and
/// entirely within `giveWayBeats` of a planned event or a fake, whose own answer wins. No
/// speed is lowered: a flock slowed before a drop let its compression land as a small ball.
struct LayerAnswers {
    /// The bars the drums' absence eases in over.
    static let drumsInBars = 1.0
    /// The beats the drums' return lasts, falling from its whole at the bar it comes back on.
    static let backBeats = 2.0
    /// The shortest bass dropout answered: most shorter ones are part of a riff, and the corpus
    /// has 73 at `LayerEvents`' hold of 2 s over 30 tracks.
    static let bassLeastSeconds = 8.0
    /// The bars the bass's absence eases in over, and its return out over.
    static let bassEaseBars = 1.0
    /// The fewest seconds without a voice before an entrance is answered, and the bars the
    /// voice's answer eases in and out over.
    static let voiceQuietSeconds = 8.0
    static let voiceEaseBars = 2.0
    /// Within these beats of a planned event or a fake, nothing; over the same beats again it
    /// comes back.
    static let giveWayBeats = 4.0
    /// The beats every answer follows its target over, so a seek eases in within a beat.
    static let followBeats: Float = 0.25

    /// With the drums out: the kick, the shocks, the beat's pulse and its pump taken off; the
    /// alignment taken off and the spread and the current added, so the flock loosens and
    /// drifts; and the streaks added, so its motion reads as continuous.
    static let drumsPulse: Float = 0.9
    static let drumsAlignment: Float = 0.7
    static let drumsSpread: Float = 0.35
    static let drumsFlow: Float = 1
    static let drumsTrails: Float = 1.5
    /// The drums' return: the spread taken off and the alignment and orbs' pull added, so the
    /// flock tightens; the noise taken off, so it orders.
    static let backSpread: Float = 0.4
    static let backAlignment: Float = 6
    static let backPull: Float = 2
    static let backStill: Float = 0.7
    /// With the bass out: the planets' gravity and the saturation taken off and the spread
    /// added, so the flock is lifted out of its disk, paler and thinner.
    static let bassGravity: Float = 0.9
    static let bassSaturation: Float = 0.45
    static let bassSpread: Float = 0.2
    /// While the voice sings: the noise taken off, the alignment added and the spread taken
    /// off, so the flock reads as one figure.
    static let voiceStill: Float = 0.5
    static let voiceAlignment: Float = 2.5
    static let voiceSpread: Float = 0.15

    /// How far each answer is in, 0 to 1.
    struct Target: Equatable {
        var drums: Float = 0
        var back: Float = 0
        var bass: Float = 0
        var voice: Float = 0
    }

    /// The track's events, nil until its map has layers.
    var events: LayerEvents?
    var drums = Director.Eased(0)
    var back = Director.Eased(0)
    var bass = Director.Eased(0)
    var voice = Director.Eased(0)
    /// Whether it acts on the flock: false only for the stills that show a moment without it
    /// (`LayerStills`), as the app always has it true.
    var shown = true

    /// A new track has no events until its map's layers arrive; what is shown eases out.
    mutating func startTrack() {
        events = nil
        (drums.target, back.target, bass.target, voice.target) = (0, 0, 0, 0)
    }

    /// How far into each answer `seconds` is, of `events` on `plan`'s grid, none within
    /// `giveWayBeats` of the plan's events and fakes.
    static func target(at seconds: Double, events: LayerEvents, plan: SongPlan) -> Target {
        let map = plan.map
        let beat = map.deep?.bars?.grid.beatSeconds ?? map.beats?.beatSeconds ?? 0.5
        let bar = beat * Double(map.deep?.bars?.beatsPerBar ?? 4)
        let planned = (plan.events + plan.fakes).map { abs($0.seconds - seconds) / beat }
        let open = smooth((planned.min() ?? .infinity) / giveWayBeats - 1)
        guard open > 0 else { return Target() }
        var target = Target()
        for event in events.events {
            let since = seconds - event.seconds
            switch event.kind {
            case .drumsOut where since >= 0 && since < event.holdSeconds:
                target.drums = smooth(since / (drumsInBars * bar))
            case .drumsBack where since >= 0 && since < backBeats * beat:
                // A return after a dropout too short to have eased in is as small.
                let out = events.events.last {
                    $0.kind == .drumsOut && $0.seconds < event.seconds
                }
                let length = out.map { event.seconds - $0.seconds } ?? 0
                let fall = 1 - Float(since / (backBeats * beat))
                target.back = fall * fall * smooth(length / (drumsInBars * bar))
            case .bassOut where event.holdSeconds >= bassLeastSeconds:
                target.bass = max(
                    target.bass,
                    held(since, hold: event.holdSeconds, easing: bassEaseBars * bar))
            default: break
            }
        }
        for (start, end) in voiced(events) {
            target.voice = max(
                target.voice, held(seconds - start, hold: end - start, easing: voiceEaseBars * bar))
        }
        target.drums *= open
        target.back *= open
        target.bass *= open
        target.voice *= open
        return target
    }

    /// The voice's stretches answered: those that start after `voiceQuietSeconds` without a
    /// voice, each running on over gaps shorter than that.
    static func voiced(_ events: LayerEvents) -> [(Double, Double)] {
        var stretches: [(Double, Double)] = []
        var left: Double?
        var answering = false
        for event in events.events {
            switch event.kind {
            case .voiceEnters:
                let end = event.seconds + event.holdSeconds
                if event.seconds - (left ?? 0) >= voiceQuietSeconds {
                    stretches.append((event.seconds, end))
                    answering = true
                } else if answering {
                    stretches[stretches.count - 1].1 = end
                }
            case .voiceLeaves: left = event.seconds
            default: break
            }
        }
        return stretches
    }

    /// A state `since` seconds after it began, held for `hold`: in over `easing`, then out over
    /// it from where it had reached.
    private static func held(_ since: Double, hold: Double, easing: Double) -> Float {
        guard since >= 0 else { return 0 }
        let reached = smooth(min(since, hold) / easing)
        return since < hold ? reached : reached * (1 - smooth((since - hold) / easing))
    }

    private static func smooth(_ share: Double) -> Float {
        let into = Float(min(max(share, 0), 1))
        return into * into * (3 - 2 * into)
    }

    /// Eases each answer toward `target` over `followBeats` of `beat` seconds.
    mutating func step(_ target: Target, dt: Float, beat: Float) {
        drums.target = target.drums
        back.target = target.back
        bass.target = target.bass
        voice.target = target.voice
        let share = SongCues.share(dt, Self.followBeats * beat)
        for answer in [\Self.drums, \.back, \.bass, \.voice] { self[keyPath: answer].step(share) }
    }

    /// The answers on `direction`, each times `1 - giveWay`, the share of the flock something
    /// else holds.
    func apply(to direction: inout Direction, giveWay: Float) {
        guard shown else { return }
        let open = 1 - min(max(giveWay, 0), 1)
        let out = drums.value * open
        let tight = back.value * open
        let light = bass.value * open
        let sung = voice.value * open
        guard max(out, tight, light, sung) > 0.001 else { return }
        func scale(_ value: inout Float, _ tune: Tune, _ by: Float) {
            value = min(
                max(value * by, Float(tune.range.lowerBound)), Float(tune.range.upperBound))
        }
        let pulse = 1 - Self.drumsPulse * out
        direction.kick *= pulse
        direction.shock *= pulse
        direction.shockScale *= pulse
        direction.pumpMost *= pulse
        direction.lowOnset = direction.lowOnset.map { $0 * pulse }
        direction.swarm.alignment *=
            (1 - Self.drumsAlignment * out) * (1 + Self.backAlignment * tight)
            * (1 + Self.voiceAlignment * sung)
        direction.spread = min(
            max(
                direction.spread + Self.drumsSpread * out - Self.backSpread * tight
                    + Self.bassSpread * light - Self.voiceSpread * sung, 0), 1)
        scale(&direction.flowStrength, .flowStrength, 1 + Self.drumsFlow * out)
        scale(&direction.streakFrames, .streakFrames, 1 + Self.drumsTrails * out)
        scale(&direction.orbAttraction, .orbAttraction, 1 + Self.backPull * tight)
        scale(
            &direction.swarmJitter, .swarmJitter,
            (1 - Self.backStill * tight) * (1 - Self.voiceStill * sung))
        scale(&direction.planetGravity, .planetGravity, 1 - Self.bassGravity * light)
        scale(&direction.saturation, .saturation, 1 - Self.bassSaturation * light)
    }
}

extension Director {
    /// The sound layers of `map` for the track now (ADR 0279), which the director answers from
    /// the next step with a position; a map without layers, or with the same, changes nothing.
    package mutating func useLayers(_ map: SongMap) {
        guard map.layers != nil else { return }
        let made = LayerEvents(map: map)
        guard made != layers.events else { return }
        layers.events = made
        note("layers: \(made.events.count) events")
    }

    /// The answers to the layers at the map's `position`, on `direction` after the drop's
    /// lead-in (`LayerAnswers`).
    mutating func stepLayers(
        _ direction: inout Direction, position: Double?, dt: Float, beat: Float
    ) {
        let target = layers.events.flatMap { events in
            plan.flatMap { plan in
                position.map { LayerAnswers.target(at: $0, events: events, plan: plan) }
            }
        }
        layers.step(target ?? LayerAnswers.Target(), dt: dt, beat: beat)
        let giveWay = max(
            direction.look.shape.takeover, direction.macro.weight, direction.field.weight,
            dropMoves.closing, leadIn.build.value, leadIn.stop.value)
        layers.apply(to: &direction, giveWay: giveWay)
    }
}
