import Analysis
import Foundation

/// The track's character (ADR 0247, ADR 0248): how hard, how fast, how much its drops matter and
/// how calm it is, each 0 to 1, absolutely and not scaled to the track, from two sources. The
/// tags give a prior: the genre and styles matched against `GenreFamily`'s table, nothing for
/// a genre it doesn't know. The sound, since tags are messy or missing, takes over as it's
/// heard: the onset rate, the tempo lock and where it locks, the level and the low bands, the
/// span between the track's quietest and loudest, and the drops heard. Each trait starts at the
/// prior, or a neutral guess with none, and follows what the sound says over `taggedSeconds`,
/// or `untaggedSeconds` with no prior or once the sound plainly contradicts the tag, so an
/// ambient track tagged gabber reads as ambient within a minute; and later over half as long as
/// it has been heard, so it is the whole track's and a section doesn't swing it.
///
/// The calm slows the picture: from 0.5 to 0.9 it scales the pace down by Calm Slows the
/// Motion; the pace eases down over seconds and comes back within a beat when the fast intensity
/// rises. The measure holds while nothing plays, since silence says nothing of the music;
/// `startOver` starts it again from the prior for sound after silence, `start(_:)` for a new
/// track. Values in, values out.
///
/// With the song's map (ADR 0249) the map's character, measured over the whole track, takes
/// the sound's place from the first second: the traits ease to `mapShare` of the map's and the
/// rest the tags', or the map's alone with no tag, over `mappedSeconds`.
package struct TrackCharacter {
    /// Each trait, 0 to 1.
    package struct Traits: Equatable {
        package var hardness: Float
        package var pace: Float
        package var drops: Float
        package var calm: Float

        /// What a track with no known genre starts at, until it's heard: middling, and not calm,
        /// so moderate music isn't slowed before it's been heard.
        package static let neutral = Traits(hardness: 0.4, pace: 0.5, drops: 0.3, calm: 0.15)

        /// The mean of `all`, or nil for none.
        package static func mean(_ all: [Traits]) -> Traits? {
            guard !all.isEmpty else { return nil }
            let count = Float(all.count)
            return Traits(
                hardness: all.map(\.hardness).reduce(0, +) / count,
                pace: all.map(\.pace).reduce(0, +) / count,
                drops: all.map(\.drops).reduce(0, +) / count,
                calm: all.map(\.calm).reduce(0, +) / count)
        }

        /// Each trait `share` of the way from this to `other`.
        package func mixed(with other: Traits, _ share: Float) -> Traits {
            Traits(
                hardness: hardness + (other.hardness - hardness) * share,
                pace: pace + (other.pace - pace) * share,
                drops: drops + (other.drops - drops) * share,
                calm: calm + (other.calm - calm) * share)
        }

        /// The largest difference of any trait from `other`'s.
        package func distance(to other: Traits) -> Float {
            max(
                abs(hardness - other.hardness), abs(pace - other.pace), abs(drops - other.drops),
                abs(calm - other.calm))
        }

        package var description: String {
            String(
                format: "hard %.2f pace %.2f drops %.2f calm %.2f", hardness, pace, drops, calm)
        }
    }

    /// What the sound gives each step.
    package struct Heard {
        /// Onsets a second, of all three groups.
        var onsetRate: Float
        var isLocked: Bool
        var bpm: Float
        package var level: Float
        /// The low bands' mean.
        package var low: Float
        /// The span of the intensity's mix between the track's quietest and loudest so far,
        /// nil before it has one.
        var span: Float?
        /// Drops heard on this track.
        package var drops: Int
    }

    /// How long a trait takes to follow the sound from a tag's prior, and with no prior or a
    /// prior the sound contradicts.
    static let taggedSeconds: Float = 40
    static let untaggedSeconds: Float = 12
    /// A trait the sound puts this far from the prior, after `contradictionSeconds` of sound,
    /// contradicts the tag.
    static let contradiction: Float = 0.35
    static let contradictionSeconds: Float = 15
    /// The share of the seconds heard over which the character follows the sound, past
    /// `untaggedSeconds` or `taggedSeconds`.
    static let heardShare: Float = 0.5
    /// The longest that following takes, so an hour-long mix still moves with what it plays.
    static let longestFollowSeconds: Float = 120
    /// The map's share of the character beside the tags' prior: the map is measured over the
    /// whole track, the tags are a guess, often wrong. How long the traits take to follow it.
    static let mapShare: Float = 0.75
    static let mappedSeconds: Float = 2
    /// How long the pace takes to slow, and, in beats, to come back.
    static let slowSeconds: Float = 4
    static let returnBeats: Float = 1
    /// Between these onsets a second the music goes from calm to busy. On the owner's tracks
    /// the onset rate is what tells ambient from the rest: the two ambient tracks are
    /// mastered as loud, with as much bass, as the swelling one (level 0.8 to 0.9, low bands 0.5 to
    /// 0.76), but give 1.7 and 2.4 onsets a second against its 6.7 and hard techno's 12.8.
    /// Busy music is what can be hard or fast at all; a locked tempo says nothing of calm,
    /// since a slow drone's pulse locks it too.
    static let busyOnsets = SongCharacter.busyOnsets
    /// Between these the level and the low bands go from calm to not.
    static let quietLevel = SongCharacter.quietLevel
    static let quietLow = SongCharacter.quietLow
    /// Between these the level, the low bands, the onset rate and a locked tempo go from soft
    /// to hard.
    static let hardLevel: ClosedRange<Float> = 0.6...0.9
    static let hardLow: ClosedRange<Float> = 0.45...0.8
    static let hardOnsets: ClosedRange<Float> = 4...12
    static let hardBPM: ClosedRange<Float> = 115...140
    /// Between these a locked tempo and the onset rate go from slow to fast.
    static let paceBPM = SongCharacter.paceBPM
    static let paceOnsets = SongCharacter.paceOnsets
    /// Between these the intensity's span, and up to `dropsHeard` drops, make drops matter.
    static let dropSpan: ClosedRange<Float> = 0.1...0.35
    static let dropsHeard: Float = 3
    /// The calm from which the motion starts to slow, and where it is fully slowed.
    package static let slowing: ClosedRange<Float> = 0.45...0.75
    /// The fast intensity over which the calm stops slowing the motion: the music came back.
    /// The calmer the track, the higher it must come, so an ambient track's louder minutes
    /// stay slow while a track that only leans calm still surges with its swells (ADR 0248).
    static let waking: ClosedRange<Float> = 0.5...0.8
    static let calmWaking: Float = 0.4

    /// What the tags said, nil for nothing known, and the families they named.
    private(set) var prior: Traits?
    package private(set) var families: [GenreFamily] = []
    /// The traits now.
    package private(set) var traits = Traits.neutral
    /// What the sound alone says now, for the log.
    private(set) var sound = Traits.neutral
    /// Seconds of sound heard since the start.
    private(set) var heardSeconds: Float = 0
    /// Whether the traits say something of this track yet: from the start when its tags
    /// give a prior, else once a map leads them or `untaggedSeconds` of sound is heard.
    /// Before, they are the neutral guess.
    private(set) var isMeasured = false
    /// What the pace is multiplied by, 1 down to 1 less the slowing.
    private(set) var paceScale: Float = 1

    package var calm: Float { traits.calm }

    /// A new track: the prior from its tags, and the measure started over from it.
    package mutating func start(_ track: VisualizedTrack?) {
        families = GenreFamily.families(genre: track?.genre, styles: track?.styles)
        prior = Traits.mean(families.map(\.prior))
        startOver()
    }

    /// Starts the measure again from the prior: what the pace is now eases to what the new
    /// measure gives.
    mutating func startOver() {
        traits = prior ?? .neutral
        sound = traits
        heardSeconds = 0
        isMeasured = prior != nil
    }

    /// Takes the map's character, `mapped`, at once, as `advance` would over
    /// `mappedSeconds`: for a map that comes before the track's first look (ADR 0300). What is
    /// shown of the character still eases to it.
    mutating func take(mapped: Traits) {
        traits = (prior ?? mapped).mixed(with: mapped, Self.mapShare)
        isMeasured = true
    }

    /// Steps `dt` with what the sound gave and the fast intensity, at a beat `beatSeconds`
    /// long, slowing the motion by up to `slowing` of its pace. While `isIdle` the measure
    /// holds. `mapped`, the map's character, leads the traits instead of the sound.
    package mutating func advance(
        _ heard: Heard, fast: Float, slowing: Float, beatSeconds: Float, isIdle: Bool = false,
        mapped: Traits? = nil, dt: Float
    ) {
        guard dt > 0 else { return }
        // A measure that isn't a number is none: one NaN would stay in the traits for good.
        var heard = heard
        for path in [\Heard.onsetRate, \.bpm, \.level, \.low] where !heard[keyPath: path].isFinite {
            heard[keyPath: path] = 0
        }
        if heard.span?.isFinite == false { heard.span = nil }
        if let mapped {
            let target = (prior ?? mapped).mixed(with: mapped, Self.mapShare)
            traits = traits.mixed(with: target, SongCues.share(dt, Self.mappedSeconds))
        }
        if !isIdle {
            heardSeconds += dt
            sound = Self.traits(of: heard)
        }
        if mapped != nil || heardSeconds >= Self.untaggedSeconds { isMeasured = true }
        if !isIdle && mapped == nil {
            // The drops trait can't contradict a tag before a drop is heard: until then the
            // sound says only the span.
            var known = sound
            if heard.drops == 0, let prior { known.drops = prior.drops }
            let contradicted =
                heardSeconds >= Self.contradictionSeconds
                && known.distance(to: prior ?? known) >= Self.contradiction
            // The character is the whole track's: past the first seconds it follows over half
            // as long as it has been heard, up to two minutes, so a long ambient track's
            // livelier minutes don't make it a hard one, its first, unsettled seconds fade,
            // and an hour-long mix still follows what it plays. With the map, the map leads.
            let seconds =
                prior == nil || contradicted ? Self.untaggedSeconds : Self.taggedSeconds
            let share = SongCues.share(
                dt, min(max(seconds, Self.heardShare * heardSeconds), Self.longestFollowSeconds))
            traits.hardness += (sound.hardness - traits.hardness) * share
            traits.pace += (sound.pace - traits.pace) * share
            // The drops the sound gives count the track's so far already.
            traits.drops += (sound.drops - traits.drops) * SongCues.share(dt, seconds)
            traits.calm += (sound.calm - traits.calm) * share
        }
        let raised = Self.calmWaking * Self.smooth(traits.calm, Self.slowing)
        let awake =
            1
            - Self.smooth(
                fast, (Self.waking.lowerBound + raised)...(Self.waking.upperBound + raised))
        let target = 1 - slowing * Self.smooth(traits.calm, Self.slowing) * awake
        let seconds = target > paceScale ? Self.returnBeats * beatSeconds : Self.slowSeconds
        paceScale += (target - paceScale) * SongCues.share(dt, seconds)
    }

    /// What the sound of one step says of each trait.
    package static func traits(of heard: Heard) -> Traits {
        let busy = smooth(heard.onsetRate, busyOnsets)
        let calm =
            0.8 * (1 - busy) + 0.1 * (1 - smooth(heard.level, quietLevel))
            + 0.1 * (1 - smooth(heard.low, quietLow))
        let hardness =
            busy
            * (0.3 * smooth(heard.level, hardLevel) + 0.3 * smooth(heard.low, hardLow)
                + 0.2 * (heard.isLocked ? smooth(heard.bpm, hardBPM) : 0))
            + 0.2 * smooth(heard.onsetRate, hardOnsets)
        let pace =
            (heard.isLocked
                ? 0.6 * smooth(heard.bpm, paceBPM) + 0.4 * smooth(heard.onsetRate, paceOnsets)
                : smooth(heard.onsetRate, paceOnsets)) * (0.3 + 0.7 * busy)
        let drops =
            0.5 * smooth(heard.span ?? 0, dropSpan)
            + 0.5 * min(Float(heard.drops) / dropsHeard, 1)
        return Traits(hardness: hardness, pace: pace, drops: drops, calm: calm)
    }

    /// 0 at the range's bottom, 1 at its top, smooth between.
    static func smooth(_ x: Float, _ range: ClosedRange<Float>) -> Float {
        let t = min(max((x - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
        return t * t * (3 - 2 * t)
    }
}
