import Foundation

/// The lead voice on the shape, the orbs and the place (99u2, ADR 0271), as `HueLead` is on
/// the hue: each channel follows its lead's value, and the lead takes the values the channel
/// owns by its pull, the panel's Lead voice times the channel's owned share, so the
/// director's wanderers of those values act only by the rest (rule 13).
///
/// - The shape follows its lead's key: the form's cover leans toward the end of its axis
///   the note sits at on `PitchMap`'s diagonal, cymatics shows the note's mode, and the
///   formation's pull stops wandering.
/// - The orbs follow the element layers: the orbs' paths open as the layers stack up, and
///   their radius at rest stops wandering.
/// - The place follows its lead's key: the form's aim on the frame goes to the key's place
///   on `PitchMap`'s diagonal, a higher note higher and to the right, in place of its drift,
///   across the notes the place's lead has played lately (`notes`), so their lowest and
///   highest are `placeReach` either side of the middle; while the melody leads it, against
///   the track's own range of it where the map has one (`LeadRegister`).
///
/// One channel follows its lead's events one by one where they come fast, two where they come
/// slowly (`capacity`); the rest glide to the region of the notes over
/// `LeadVoice.easeSeconds`. While a takeover, a drop's move or a burst holds the picture the
/// pulls stand down, eased, and come back after. At a Lead voice of 0 every pull is 0 and
/// every value the old one. Values in, values out.
struct LeadChannels: Equatable, Sendable {
    /// One channel's follow of its lead.
    struct Follow: Equatable, Sendable {
        /// The lead's value as shown: a MIDI key for the shape and the place, the layers'
        /// share for the orbs. Kept when the lead goes, so the pull eases out from it.
        private(set) var value: Float = 0
        /// How far the lead takes the channel's owned values, 0 to 1.
        private(set) var pull: Float = 0
        /// Whether it follows its lead's events one by one.
        private(set) var fast = false
        /// How far the pull may act, 0 to 1: 0 until a lead's first value is heard, then
        /// eased to 1 over `LeadVoice.easeSeconds`, so a lead with nothing heard yet takes
        /// nothing toward a value that isn't its own.
        private var heard: Float = 0
        private var started = false

        /// A frame of `dt` toward `target`, the lead's value now, nil with none heard.
        mutating func step(target: Float?, pull: Float, fast: Bool, dt: Float) {
            defer { self.pull = pull * heard }
            self.fast = fast
            if started { heard += (1 - heard) * SongCues.share(dt, LeadVoice.easeSeconds) }
            guard let target else { return }
            guard started else {
                (value, started) = (target, true)
                return
            }
            let seconds = fast ? LeadChannels.fastSeconds : LeadVoice.easeSeconds
            value += (target - value) * SongCues.share(dt, seconds)
        }

        /// `own`, the director's value, taken toward `led` by the pull: `own` to the bit at a
        /// pull of 0.
        func mixed<Value: SIMD>(_ own: Value, _ led: Value) -> Value where Value.Scalar == Float {
            own + (led - own) * pull
        }
    }

    /// The channels that may follow their lead's events one by one, the first first: the
    /// form breathing with each note reads before the frame moving with it. The hue never
    /// does: its 2 s glide keeps a run of notes from flashing it (`HueLead`).
    static let eventOrder: [LeadVoice.Channel] = [.shape, .place, .orbs]
    /// How long a channel that follows events takes to reach a new note, to about two thirds.
    static let fastSeconds: Float = 0.15
    /// The seconds between events from which two channels may follow them: viewers bind about
    /// one audiovisual event at a time, a little more at 700 ms apart than at 200 (Wilbiks and
    /// Dyson 2016).
    static let slowGap: Float = 0.7
    /// How long the pulls take to stand down as the director's own event takes the picture.
    static let standSeconds: Float = 0.5
    /// How far the place's lead takes the form's aim from the middle, in frame halves, at the
    /// lowest and highest notes it has played lately: a fifth of the frame's width between them and a
    /// tenth of its height, so the form stays mostly in frame.
    static let placeReach = SIMD2<Float>(0.2, 0.1)
    /// The fewest semitones the place's notes span, so a line of two near notes doesn't cross
    /// the frame.
    static let leastSpan: Float = 12
    /// How long the place's notes take to draw in toward the notes played, to about two
    /// thirds: the register of the last half minute or so, so one stray low or high note
    /// doesn't squeeze every other note into the middle of the frame for the rest of the
    /// track.
    static let registerSeconds: Float = 30

    /// How many channels follow events at `onsetRate` onsets a second.
    static func capacity(onsetRate: Float) -> Int {
        onsetRate * slowGap <= 1 ? 2 : 1
    }

    private(set) var shape = Follow()
    private(set) var orbs = Follow()
    private(set) var place = Follow()
    /// How far the pulls have stood down for the director's own event, 0 to 1.
    private(set) var standing: Float = 0
    /// The lowest and highest keys the place's lead has played lately, eased out to each new
    /// extreme over `LeadVoice.easeSeconds`, so a new extreme moves no aim in a step, and in
    /// toward the notes played over `registerSeconds`; nil before the first.
    private(set) var notes: ClosedRange<Float>?
    private var reached: ClosedRange<Float>?
    /// Where the melody stands in the track's own range of it.
    var register = LeadRegister()

    /// A new track or a seek: its notes say nothing of the last one's. The notes shown ease
    /// from the old ones to the new track's first over `LeadVoice.easeSeconds`, while the
    /// pulls ease out, so the aim takes no step.
    mutating func restart() { reached = nil }

    subscript(channel: LeadVoice.Channel) -> Follow {
        get {
            switch channel {
            case .shape: shape
            case .orbs: orbs
            case .place: place
            case .hue: preconditionFailure("the hue's lead is HueLead's")
            }
        }
        set {
            switch channel {
            case .shape: shape = newValue
            case .orbs: orbs = newValue
            case .place: place = newValue
            case .hue: preconditionFailure("the hue's lead is HueLead's")
            }
        }
    }

    /// A frame of `dt`: `voice` who leads, `targets` each channel's lead's value now (nil
    /// with no lead or none heard), `strength` the Lead voice as the hue takes it, `busy`
    /// whether the director's own event holds the picture, at `onsetRate` onsets a second.
    mutating func step(
        voice: LeadVoice, targets: (shape: Float?, orbs: Float?, place: Float?), strength: Float,
        busy: Bool, onsetRate: Float, dt: Float
    ) {
        let back = busy ? Self.standSeconds : LeadVoice.easeSeconds
        standing += ((busy ? 1 : 0) - standing) * SongCues.share(dt, back)
        let capacity = Self.capacity(onsetRate: onsetRate)
        var granted = 0
        for channel in Self.eventOrder {
            let fast = voice.lead(of: channel)?.isFast == true && granted < capacity
            if fast { granted += 1 }
            let target =
                switch channel {
                case .shape: targets.shape
                case .orbs: targets.orbs
                default: targets.place
                }
            self[channel].step(
                target: target, pull: strength * voice.owned(channel) * (1 - standing),
                fast: fast, dt: dt)
        }
        if let key = targets.place {
            let inward = SongCues.share(dt, Self.registerSeconds)
            reached =
                reached.map {
                    let low = min($0.lowerBound + (key - $0.lowerBound) * inward, key)
                    return low...max($0.upperBound + (key - $0.upperBound) * inward, key)
                } ?? key...key
        }
        if let reached {
            let ease = SongCues.share(dt, LeadVoice.easeSeconds)
            let from = notes ?? reached
            let low = from.lowerBound + (reached.lowerBound - from.lowerBound) * ease
            let high = from.upperBound + (reached.upperBound - from.upperBound) * ease
            notes = low...high
        }
    }

    /// Where `key` sits between the place's notes, -1 to 1, on `PitchMap`'s side: the middle
    /// of the notes 0, their ends, at least `leastSpan` apart, -1 and 1.
    func side(of key: Float) -> Float {
        guard let notes else { return register.side(PitchMap.side(of: key), key: key) }
        let middle = (notes.lowerBound + notes.upperBound) / 2
        let half = max(notes.upperBound - notes.lowerBound, Self.leastSpan) / 2
        return register.side(min(max((key - middle) / half, -1), 1), key: key)
    }

    /// The form's cover's lean along its axis the shape's lead gives, -1 to 1.
    var lean: Float { PitchMap.side(of: shape.value) }

    /// The form's aim on the frame the place's lead gives, in frame halves: the key's side
    /// among the place's notes, `placeReach` at their ends.
    var aim: SIMD2<Float> { Self.placeReach * side(of: place.value) }

    /// The orchestrator's values the leads hold: the formation's pull while a voice leads the
    /// shape, the orbs' radius at rest held and their paths' radius taken to the layers'
    /// share while the layers lead the orbs.
    var holds: ParameterOrchestrator.Holds {
        var holds = ParameterOrchestrator.Holds()
        holds.hold(.formationPull, by: shape.pull)
        holds.hold(.orbRadius, by: orbs.pull)
        holds.hold(.pathRadius, by: orbs.pull, toward: orbs.value)
        return holds
    }
}
