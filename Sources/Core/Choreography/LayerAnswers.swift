import Analysis
import Foundation

/// What the flock does when the map's sound layers change (ADR 0279): with the drums out, the
/// pulse leaves the picture and the flock opens and loosens; when they come back it gathers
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

    /// The answers move only the values a sweep of single values pushed to an extreme showed
    /// changing the picture (ADR 0279): the spread, the orbs' pull and the swarm's noise.
    /// With the drums out: the kick, the shocks, the beat's pulse and its pump taken off, and
    /// the spread and the noise added, so the flock opens and loosens.
    static let drumsPulse: Float = 0.9
    static let drumsSpread: Float = 0.4
    static let drumsNoise: Float = 1
    /// The drums' return: the spread taken off and the orbs' pull added, so the flock
    /// gathers and tightens.
    static let backSpread: Float = 0.6
    static let backPull: Float = 3
    /// With the bass out: the spread added and the orbs' pull taken off, so the flock thins
    /// and lifts away from its centres.
    static let bassSpread: Float = 0.3
    static let bassPull: Float = 0.6
    /// While the voice sings: the orbs' pull added and the spread taken off, so the flock
    /// gathers into one figure; at four times the pull it closed into a ball.
    static let voicePull: Float = 1
    static let voiceSpread: Float = 0.2

    /// How far each answer is in, 0 to 1.
    struct Target: Equatable {
        var drums: Float = 0
        var back: Float = 0
        var bass: Float = 0
        var voice: Float = 0
    }

    /// What of a track's events and plan doesn't depend on the played position, worked out
    /// once when either arrives, so a step allocates nothing.
    struct Schedule {
        /// A state from `start`, held for `hold` seconds.
        struct Span {
            var start: Double
            var hold: Double
        }

        /// The drums' return at `seconds`, after a dropout `after` seconds long.
        struct Return {
            var seconds: Double
            var after: Double
        }

        let beat: Double
        let bar: Double
        let dropouts: [Span]
        let returns: [Return]
        /// The bass dropouts of `bassLeastSeconds` or more.
        let bass: [Span]
        /// The voice's stretches answered (`voiced(_:)`).
        let voiced: [Span]
        /// The plan's events and fakes, in time order.
        let planned: [Double]

        init(events: LayerEvents, plan: SongPlan) {
            let map = plan.map
            beat = map.deep?.bars?.grid.beatSeconds ?? map.beats?.beatSeconds ?? 0.5
            bar = beat * Double(map.deep?.bars?.beatsPerBar ?? 4)
            var dropouts: [Span] = []
            var returns: [Return] = []
            var bass: [Span] = []
            for event in events.events {
                switch event.kind {
                case .drumsOut: dropouts.append(Span(start: event.seconds, hold: event.holdSeconds))
                case .drumsBack:
                    let out = dropouts.last { $0.start < event.seconds }
                    returns.append(
                        Return(
                            seconds: event.seconds, after: out.map { event.seconds - $0.start } ?? 0
                        ))
                case .bassOut where event.holdSeconds >= bassLeastSeconds:
                    bass.append(Span(start: event.seconds, hold: event.holdSeconds))
                default: break
                }
            }
            (self.dropouts, self.returns, self.bass) = (dropouts, returns, bass)
            voiced = LayerAnswers.voiced(events)
            planned = (plan.events + plan.fakes).map(\.seconds).sorted()
        }

        /// The beats from `seconds` to the nearest of the plan's events and fakes.
        func beatsToPlanned(_ seconds: Double) -> Double {
            var (low, high) = (0, planned.count)
            while low < high {
                let middle = (low + high) / 2
                if planned[middle] < seconds { low = middle + 1 } else { high = middle }
            }
            var nearest = Double.infinity
            if low < planned.count { nearest = planned[low] - seconds }
            if low > 0 { nearest = min(nearest, seconds - planned[low - 1]) }
            return nearest / beat
        }

        /// How far into each answer `seconds` is, none within `giveWayBeats` of the plan's
        /// events and fakes.
        func target(at seconds: Double) -> Target {
            let open = smooth(beatsToPlanned(seconds) / giveWayBeats - 1)
            guard open > 0 else { return Target() }
            var target = Target()
            for dropout in dropouts {
                let since = seconds - dropout.start
                if since >= 0 && since < dropout.hold {
                    target.drums = smooth(since / (drumsInBars * bar))
                }
            }
            for back in returns {
                let since = seconds - back.seconds
                guard since >= 0 && since < backBeats * beat else { continue }
                // A return after a dropout too short to have eased in is as small.
                let fall = 1 - Float(since / (backBeats * beat))
                target.back = fall * fall * smooth(back.after / (drumsInBars * bar))
            }
            for dropout in bass {
                target.bass = max(
                    target.bass,
                    held(seconds - dropout.start, hold: dropout.hold, easing: bassEaseBars * bar))
            }
            for stretch in voiced {
                target.voice = max(
                    target.voice,
                    held(seconds - stretch.start, hold: stretch.hold, easing: voiceEaseBars * bar))
            }
            target.drums *= open
            target.back *= open
            target.bass *= open
            target.voice *= open
            return target
        }
    }

    /// The track's events, nil until its map has layers, and what the answers read of them
    /// and the plan, nil until both are there.
    var events: LayerEvents?
    var schedule: Schedule?
    var drums = Director.Eased(0)
    var back = Director.Eased(0)
    var bass = Director.Eased(0)
    var voice = Director.Eased(0)
    /// The layers' presence the populations read (ADR 0457).
    var population = Populations.Presence()
    /// Whether it acts on the flock: false only for the stills that show a moment without it
    /// (`LayerStills`), as the app always has it true.
    var shown = true
    /// A change pushed onto every step's direction after the answers, only for the stills
    /// that measure which values change the picture (`LayerStills`); nil in the app.
    var sweep: (@Sendable (inout Direction) -> Void)?

    /// A new track has no events until its map's layers arrive; what is shown eases out.
    mutating func startTrack() {
        (events, schedule) = (nil, nil)
        (drums.target, back.target, bass.target, voice.target) = (0, 0, 0, 0)
    }

    /// The voice's stretches answered: those that start after `voiceQuietSeconds` without a
    /// voice, each running on over gaps shorter than that.
    static func voiced(_ events: LayerEvents) -> [Schedule.Span] {
        var stretches: [Schedule.Span] = []
        var left: Double?
        var answering = false
        for event in events.events {
            switch event.kind {
            case .voiceEnters:
                if event.seconds - (left ?? 0) >= voiceQuietSeconds {
                    stretches.append(Schedule.Span(start: event.seconds, hold: event.holdSeconds))
                    answering = true
                } else if answering {
                    let last = stretches[stretches.count - 1]
                    stretches[stretches.count - 1].hold =
                        event.seconds + event.holdSeconds - last.start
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
        drums.step(share)
        back.step(share)
        bass.step(share)
        voice.step(share)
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
        direction.spread = min(
            max(
                direction.spread + Self.drumsSpread * out - Self.backSpread * tight
                    + Self.bassSpread * light - Self.voiceSpread * sung, 0), 1)
        scale(&direction.swarmJitter, .swarmJitter, 1 + Self.drumsNoise * out)
        scale(
            &direction.orbAttraction, .orbAttraction,
            (1 + Self.backPull * tight) * (1 - Self.bassPull * light) * (1 + Self.voicePull * sung))
    }
}

extension Director {
    /// The sound layers of `map` for the track now (ADR 0279), which the director answers from
    /// the next step with a position; a map without layers keeps the ones it has. What the
    /// answers read of them and the plan is worked out again, as the plan may be new.
    package mutating func useLayers(_ map: SongMap) {
        // The names read the track again; planning from the map answers its layers too.
        if let plan, plan.map.sounds == nil, map.sounds != nil, map.deep != nil {
            return useMap(map)
        }
        if map.layers != nil {
            let made = LayerEvents(map: map)
            if made != layers.events {
                layers.events = made
                note("layers: \(made.events.count) events")
            }
        }
        layers.schedule = layers.events.flatMap { events in
            plan.map { LayerAnswers.Schedule(events: events, plan: $0) }
        }
    }

    /// The answers to the layers at the map's `position`, on `direction` after the drop's
    /// lead-in (`LayerAnswers`).
    mutating func stepLayers(
        _ direction: inout Direction, position: Double?, dt: Float, beat: Float
    ) {
        let target = layers.schedule.flatMap { schedule in position.map(schedule.target(at:)) }
        layers.step(target ?? LayerAnswers.Target(), dt: dt, beat: beat)
        layers.population.step(
            position.flatMap { at in layers.events?.presence(at: at) }, dt: dt)
        let giveWay = max(
            direction.look.shape.takeover, direction.macro.weight, direction.field.weight,
            dropMoves.closing, leadIn.build.value, leadIn.stop.value)
        layers.apply(to: &direction, giveWay: giveWay)
        layers.sweep?(&direction)
    }
}
