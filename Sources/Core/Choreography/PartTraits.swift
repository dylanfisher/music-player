import Analysis
import Foundation

/// The traits of the part playing, mixed with the whole track's (ADR 0461, plan item 31): how
/// hard, fast and calm the music is now, where `TrackCharacter` says how the whole track is.
/// With the map each section's traits are made once, in the plan, as its shift from the
/// track's (`PartReading.shifts(in:)`); with none, the sound's own traits over about the last
/// `liveBars`. The part eases to its traits over `easeBars` at a section's start, and the mix
/// is the track's moved by Part Share toward the part's. The drops stay the track's: they are
/// its event budget. At Part Share 0 the mix is the track's traits exactly. Values in, values
/// out.
struct PartTraits {
    /// The bars the live part is read over, with no map, and those a part eases in over.
    static let liveBars: Float = 8
    static let easeBars: Float = 1

    /// The part's traits, eased; nil before a track's first step.
    private(set) var part: TrackCharacter.Traits?
    /// What the sound alone said over the last `liveBars`, nil before it's been heard.
    private var heard: TrackCharacter.Traits?
    /// The part's share of the mix, Part Share as last stepped.
    private(set) var share: Float = 0

    /// `track`, the whole track's traits, moved `share` of the way to the part's, its drops
    /// the track's.
    func mixed(_ track: TrackCharacter.Traits) -> TrackCharacter.Traits {
        guard share > 0, let part else { return track }
        var mixed = track.mixed(with: part, share)
        mixed.drops = track.drops
        return mixed
    }

    /// Steps `dt` at a beat `beat` long: the part eases toward the `track`'s traits moved by
    /// the map's `shift` for the section playing, or, with no map, toward what the `sound` has
    /// said lately. While `isIdle` the live reading holds.
    mutating func advance(
        track: TrackCharacter.Traits, shift: TrackCharacter.Traits?, sound: TrackCharacter.Traits,
        share: Float, isIdle: Bool, beat: Float, dt: Float
    ) {
        self.share = share
        let bar = Float(Director.barBeats) * beat
        if !isIdle, dt > 0 {
            heard = heard?.mixed(with: sound, SongCues.share(dt, Self.liveBars * bar)) ?? sound
        }
        var target = shift.map(track.shifted) ?? heard ?? track
        target.drops = track.drops
        part = (part ?? track).mixed(with: target, SongCues.share(dt, Self.easeBars * bar))
    }
}

extension TrackCharacter.Traits {
    /// Each trait moved by `shift`'s, held from 0 to 1; the drops as they are.
    func shifted(_ shift: Self) -> Self {
        func held(_ value: Float) -> Float { min(max(value, 0), 1) }
        return Self(
            hardness: held(hardness + shift.hardness), pace: held(pace + shift.pace),
            drops: drops, calm: held(calm + shift.calm))
    }
}

extension PartReading {
    /// Each of `map`'s sections' shift from the whole track's traits: the traits the sound
    /// gives of its own frames' onsets, level and low bands, less those of all the track's
    /// frames, so a section like the rest of the track shifts nothing, whatever the scale of
    /// the map's measures. Silent frames are left out; a silent section shifts nothing.
    static func shifts(in map: SongMap) -> [TrackCharacter.Traits] {
        let none = TrackCharacter.Traits(hardness: 0, pace: 0, drops: 0, calm: 0)
        func traits(_ start: Double, _ end: Double) -> TrackCharacter.Traits? {
            let frames = stride(from: start, to: end, by: 1 / SongMap.framesPerSecond)
                .map(map.frame(at:)).filter { $0.level >= SongCues.silentLevel }
            guard !frames.isEmpty else { return nil }
            func mean(_ path: KeyPath<SongMap.Frame, Float>) -> Float {
                frames.reduce(0) { $0 + $1[keyPath: path] } / Float(frames.count)
            }
            return TrackCharacter.traits(
                of: TrackCharacter.Heard(
                    onsetRate: mean(\.onsetRate), isLocked: map.beats != nil,
                    bpm: Float(map.beats?.bpm ?? 0), level: mean(\.level), low: mean(\.low),
                    span: nil, drops: 0))
        }
        guard let whole = traits(0, map.durationSeconds) else {
            return map.sections.map { _ in none }
        }
        return map.sections.map { section in
            guard let own = traits(section.startSeconds, section.endSeconds) else { return none }
            return TrackCharacter.Traits(
                hardness: own.hardness - whole.hardness, pace: own.pace - whole.pace, drops: 0,
                calm: own.calm - whole.calm)
        }
    }
}

extension Director {
    /// Steps the part's traits (`PartTraits`) at the map's `position`, nil with none, and
    /// gives the mix the director's behaviour reads. The hold of a slow build (`QuietBuild`)
    /// and the drums coming in (`DrumEntrance`) step with them.
    @inline(never) mutating func stepPart(
        at position: Double?, base: TuningValues, beat: Float, dt: Float
    ) -> TrackCharacter.Traits {
        stepQuiet(at: position, base: base, beat: beat, dt: dt)
        followDrums(at: position, base: base, beat: beat, dt: dt)
        let shift = position.flatMap { position in
            plan.flatMap { plan in
                let index = plan.map.section(at: position)
                return plan.partShifts.indices.contains(index) ? plan.partShifts[index] : nil
            }
        }
        part.advance(
            track: character.traits, shift: shift, sound: character.sound,
            share: base.float(.partShare), isIdle: isIdle, beat: beat, dt: dt)
        return part.mixed(character.traits)
    }
}
