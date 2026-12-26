import Foundation

/// A field takeover (ADR 0257): for medium and fast music, a phrase's downbeat sometimes brings
/// in the calm's pixel field, a sand, a cloud, a fog or a haze, for one to three phrases, or up to
/// six round a hard form (Praised Leanings, ADR 0502's amendment), using the haze forces
/// `Ambience` gives calm music. Inside it the beat excites the field: each beat
/// pulses the orbs' cores, each kick, or bar's downbeat, parts the particles with a shock at a random place, each
/// bar's downbeat shakes them with a burst (none on or just after a director's burst), and the takeover's first beat opens with a larger
/// one. The events go through `FlockEvents`. Values in, values out: the director gives it each
/// step's beat and the seed's random.
package struct FieldTakeover {
    package enum Kind: Int, CaseIterable {
        case sand, cloud, fog, haze

        package var name: String {
            switch self {
            case .sand: "sand"
            case .cloud: "cloud"
            case .fog: "fog"
            case .haze: "haze"
            }
        }

        /// How the field's forces differ, as `Ambience` reads them.
        package var profile: Profile {
            switch self {
            case .sand:
                Profile(
                    steer: 1.2, bank: 1.6, bankScale: 1.6, cloud: 0.1, layers: 1.5, white: 0.2,
                    part: 0.5, shake: 0.9, pulse: 0.5)
            case .cloud:
                Profile(
                    steer: 1, bank: 0.5, bankScale: 0.6, cloud: 1, layers: 0.7, white: 0.5,
                    part: 1, shake: 0.4, pulse: 0.6)
            case .fog:
                Profile(
                    steer: 0.8, bank: 0.8, bankScale: 0.8, cloud: 0.6, layers: 1, white: 0.9,
                    part: 0.6, shake: 0.5, pulse: 1)
            case .haze:
                Profile(
                    steer: 1, bank: 1, bankScale: 1, cloud: 0.5, layers: 1, white: 0.6,
                    part: 0.8, shake: 0.6, pulse: 0.7)
            }
        }
    }

    /// What a kind multiplies in the haze (the steer, the banks and their scale, the layers),
    /// the cloud's share and how white it goes, and how strongly its excitement acts.
    package struct Profile: Equatable {
        package var steer: Float = 1
        package var bank: Float = 1
        package var bankScale: Float = 1
        package var cloud: Float = 0.5
        package var layers: Float = 1
        package var white: Float = 0
        package var part: Float = 0
        package var shake: Float = 0
        package var pulse: Float = 0
    }

    /// One step's values, which `Direction` carries.
    package struct Frame: Equatable {
        /// How far the field has come in, 0 to 1, eased, and which one.
        package var weight: Float = 0
        package var kind = Kind.haze
        /// The cores' pulse, 1 on a beat and falling; the size of the shock that parts the
        /// field this step and of the burst that shakes it, 0 for none.
        package var pulse: Float = 0
        package var part: Float = 0
        package var shake: Float = 0

        package static let none = Frame()
        package var profile: Profile { kind.profile }
    }

    /// What one step knows of the music.
    package struct Moment {
        var beatBegan: Bool
        package var beats: Int
        var phraseBeats: Int
        package var beatSeconds: Float
        /// Whether a kick was heard on this beat.
        var kicked: Bool
        package var calm: Float
        /// The intensity driving the dynamics, 0 to 1, and the kick's hardness.
        var drive: Float
        package var hardness: Float
        package var isIdle: Bool
        /// Rule 8: a burst or comet this step, a burst within `CameraCuts.afterBurstBeats`, or
        /// the flock gathering for a planned event. No takeover starts and no bar shakes then.
        package var blocked: Bool
        package var dt: Float
        /// Whether a phrase's downbeat began this step, where the director's phrases are the
        /// deep map's; nil to count it from `beats`.
        var phraseDownbeat: Bool? = nil
        /// Whether a hard form stands in music that isn't calm, which the field is given time
        /// to mingle with.
        var hardForm = false
        /// How near a hit that strikes now is to the track's hardest (`Impacts.struck`), 0 for none.
        var struck: Float = 0
    }

    /// The chance a phrase starts a takeover, at the panel's value 1, at no drive and at full
    /// drive, for music that isn't calm at all.
    package static let chance: ClosedRange<Float> = 0.1...0.3
    /// How many phrases it lasts at most, and the phrases it rests after one.
    static let longest = 3
    package static let rest = 2
    /// The same round a hard form. The owner, round 9, at Lover's Acid 3:05: "how much time the
    /// hard edged rods/columns/pillars have to mingle with the rest of the flock".
    static let longestHard = 6
    static let restHard = 1
    /// The beats the field comes in over and goes out over.
    static let comeInBeats: Float = 2
    static let goOutBeats: Float = 4
    /// The least drive a takeover starts at, so a quiet part gets none.
    static let leastDrive: Float = 0.25
    /// How long a beat's pulse takes to fall, in beats, then the sizes of the kick's parting shock, the bar's burst and the opening burst at full
    /// excitement.
    static let pulseBeats: Float = 0.6
    static let partSize: Float = 0.7
    static let shakeSize: Float = 0.5
    static let openSize: Float = 0.9
    /// The weight from which the field, and no impact, has the flock (`Director.hasFreeFlock`).
    static let answers: Float = 0.2

    package private(set) var frame = Frame()
    private var random: SeededRandom
    private var active = false
    private var startBeat = 0
    private var phrases = 1
    private var resting = 0
    /// A takeover the phrase's roll won while the cadence held it: its kind and phrases, to
    /// start on the phrase's first bar downbeat the cadence allows.
    private var held: (kind: Kind, phrases: Int)?

    package init(seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0x0257_F1E1)
    }

    /// Ends it and starts a new seed's run. A field that's in doesn't vanish with the track: it
    /// goes out over its usual beats, by time while the new track has no beat yet, and the new
    /// run rests the usual phrases before it may start another.
    mutating func reseed(_ seed: UInt32) {
        var next = FieldTakeover(seed: seed)
        next.frame = frame
        next.frame.part = 0
        next.frame.shake = 0
        if frame.weight > 0 { next.resting = Self.rest }
        self = next
    }

    package var isActive: Bool { active }

    /// A seek: the music under a takeover has gone, so the field goes out over its usual
    /// beats and the run rests the usual phrases, and one the cadence held is dropped.
    package mutating func sought() {
        held = nil
        guard active else { return }
        active = false
        resting = Self.rest
    }

    /// The frame for `moment`, the panel's `chance` multiplier and `excitement` multiplier of the
    /// beat's events, and a note of what began or ended.
    package mutating func step(
        _ moment: Moment, chance multiplier: Float, excitement: Float
    ) -> (frame: Frame, note: String?) {
        var note: String?
        let eligible = 1 - TrackCharacter.smooth(moment.calm, Ambience.calmRange)
        let downbeat =
            (moment.phraseDownbeat
                ?? (moment.beatBegan && moment.beats % moment.phraseBeats == 0)) && moment.dt > 0
        let (longest, rest) =
            moment.hardForm ? (Self.longestHard, Self.restHard) : (Self.longest, Self.rest)
        var opened = false
        // A seek back with the map puts the beat before the start, where the phrases counted
        // would hold the field until the beat came round again.
        if active && moment.beats < startBeat {
            active = false
            resting = Self.rest
            note = "field takeover ends"
        }
        if downbeat {
            held = nil
            if active {
                // A form that has given way to a softer one leaves the field its usual time.
                if moment.beats - startBeat >= min(phrases, longest) * moment.phraseBeats
                    || eligible < 0.5
                {
                    active = false
                    resting = rest
                    note = "field takeover ends"
                }
            } else if resting > 0 {
                resting -= 1
            } else {
                let drive = TrackCharacter.smooth(moment.drive, Self.leastDrive...1)
                let odds =
                    multiplier * eligible
                    * (Self.chance.lowerBound
                        + (Self.chance.upperBound - Self.chance.lowerBound) * drive)
                // The roll is drawn whether or not it can win, so a run repeats from its seed.
                let roll = random.next()
                let kind = pick(moment)
                let phrases = 1 + min(Int(random.next() * Float(longest)), longest - 1)
                if roll < odds && moment.drive >= Self.leastDrive && !moment.isIdle {
                    held = (kind, phrases)
                }
            }
        }
        // Rule 8: a phrase's takeover held by the director's burst, comet or gathering starts
        // on the first bar downbeat after, inside the phrase, so the takeovers keep their rate,
        // if the music is still one a takeover is for.
        let bar = moment.beatBegan && moment.beats % Director.barBeats == 0 && moment.dt > 0
        if let won = held, bar, !moment.blocked, !moment.isIdle,
            moment.drive >= Self.leastDrive, eligible >= 0.5
        {
            held = nil
            active = true
            opened = true
            startBeat = moment.beats
            phrases = won.phrases
            frame.kind = won.kind
            note = "field takeover: \(won.kind.name), \(won.phrases) phrases"
        }
        if moment.isIdle && active { active = false }
        let seconds =
            (active ? Self.comeInBeats : Self.goOutBeats) * max(moment.beatSeconds, 0.1)
        frame.weight += ((active ? 1 : 0) - frame.weight) * SongCues.share(moment.dt, seconds)
        if !active && frame.weight < 0.002 { frame.weight = 0 }

        frame.part = 0
        frame.shake = 0
        // A field that has the flock answers the track's hardest hit itself, as no impact may.
        if moment.struck > 0, frame.weight >= Self.answers {
            frame.shake = Self.openSize * excitement * frame.weight * moment.struck
        }
        frame.pulse *= exp(-moment.dt / (Self.pulseBeats * max(moment.beatSeconds, 0.1)))
        if active, moment.beatBegan, moment.dt > 0 {
            let profile = frame.kind.profile
            let hard = 0.6 + 0.4 * moment.hardness
            let strength = excitement * frame.weight
            frame.pulse = max(frame.pulse, min(profile.pulse * strength * 1.5, 1))
            // A kick parts the field, and so does a bar's downbeat, an accent without one.
            if moment.kicked || moment.beats % Director.barBeats == 0 {
                frame.part = Self.partSize * profile.part * strength * hard
            }
            if moment.beats % Director.barBeats == 0 && !moment.blocked {
                frame.shake = max(
                    frame.shake, Self.shakeSize * profile.shake * strength * hard)
            }
            if opened { frame.shake = max(frame.shake, Self.openSize * excitement) }
        }
        return (frame, note)
    }

    /// A kind by the music: sand and cloud for the harder and faster, fog and haze for the softer.
    private mutating func pick(_ moment: Moment) -> Kind {
        let weights: [Float] = [
            0.5 + moment.hardness, 0.8 + moment.drive, 1.2 - moment.hardness, 1,
        ]
        var left = random.next() * weights.reduce(0, +)
        for (kind, weight) in zip(Kind.allCases, weights) {
            if left < weight { return kind }
            left -= weight
        }
        return .haze
    }
}
