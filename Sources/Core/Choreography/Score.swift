import Analysis
import Foundation

/// The score (99v0e, ADR 0313): the whole track laid out before it plays, from its map, what
/// kind of music it is and the track's seed. Where each section starts and changes its look,
/// the stream its look is drawn from, the earlier section it returns to, and the events
/// planned and the fakes that fire nothing, each section's role and leads, and the ending.
/// Laid once per map, a value: the same map, reading and seed lay the same score, on any
/// machine and whatever was played or sought before. A section's look itself is drawn from its
/// stream at its look time, since it reads the look on screen then (the formation it avoids,
/// the free flock's band, the cast).
struct Score: Equatable {
    /// Each section's beat-aligned start: its first beat on or after its start, never early.
    let starts: [Double]
    /// Where each section's look changes on sure bars (`SongPlan.looks(at:deep:)`); nil where
    /// the deep map's bars aren't sure, and a look changes where a section is entered.
    let looks: [Double]?
    /// Each section's root, the earlier section whose look it brings back
    /// (`SongPlan.roots(of:at:deep:)`).
    let roots: [Int?]
    /// The seed of each section's stream: the track's and the section's start alone (ADR 0312).
    let streams: [UInt32]
    /// The planned events, in order, sized by the gesture budget (`budget(_:map:reading:)`),
    /// and the drops the deep map reads as fakes.
    let events: [SongPlan.Event]
    let fakes: [SongPlan.Event]
    /// The bass returns the director answers (ADR 0437), none at a planned event or a fake.
    let bassReturns: [SongPlan.BassReturn]
    /// Each section's role in the arc and what the track's kind calls it (`roles(of:…)`).
    let roles: [Role]
    /// How the track ends (`ending(of:)`).
    let ending: Ending
    /// Who each section asks to lead each channel (`leads(of:roles:roots:streams:reading:)`).
    let leads: [LeadVoice.Picks]

    /// The salt of a section's stream (ADR 0312).
    static let sectionSalt: UInt32 = 0x0312_5EC7

    /// The seed of the stream of the section starting at `start`, of a track seeded `seed`.
    static func stream(seed: UInt32, start: Double) -> UInt32 {
        let key = UInt32(truncatingIfNeeded: Int((start * 1000).rounded())) &* 0x9E37_79B9
        return seed ^ sectionSalt ^ key
    }

    /// The score of `map`, read as `reading`, for a track seeded `seed`, whose drops lead
    /// where `dropLed` (`SongPlan.leadsWithDrops`).
    static func lay(
        map: SongMap, reading: TrackReading, dropLed: Bool, seed: UInt32,
        findsDrops: Bool = true
    ) -> Score {
        let sections = map.sections
        let beat = map.beat
        let starts = sections.indices.map { index in
            index == 0
                ? sections[index].startSeconds
                : SongPlan.beatOnOrAfter(sections[index].startSeconds, in: beat)
        }
        let looks =
            SongPlan.Phrases.every(of: beat).isEmpty
            ? nil : SongPlan.looks(at: starts, deep: map.deep)
        let (planned, read) = Self.events(of: map, dropLed: dropLed)
        // The arrival after a breakdown joins after the budget, which sizes the drops alone.
        let mapped =
            (budget(planned, map: map, reading: reading)
            + arrivalAfterBreakdown(of: map, planned: planned)).sorted { $0.seconds < $1.seconds }
        let (events, fakes) =
            findsDrops
            ? FoundDrops(map: map).joined(mapped, fakes: read, seed: seed) : (mapped, read)
        let roots = SongPlan.roots(of: sections, at: looks ?? starts, deep: map.deep)
        let streams = sections.map { stream(seed: seed, start: $0.startSeconds) }
        let returns = SongPlan.returns(of: map, events: events + fakes)
        // A part that others come into is nothing to calm down in: its role and its leads
        // are read from the map that says so, as the plan's is (`SongPlan.init`).
        let heard = map.heardAsMain(SongPlan.entered(map, returns: returns))
        let roles = roles(
            of: heard.sections, roots: roots, top: events.first { $0.size == 1 }?.section,
            reading: reading)
        return Score(
            starts: starts, looks: looks, roots: roots, streams: streams, events: events,
            fakes: fakes,
            bassReturns: returns, roles: roles,
            ending: ending(of: map),
            leads: leads(
                of: heard, roles: roles, roots: roots, streams: streams, reading: reading))
    }

    /// The events of `map`: its drops by rank, or a track's largest rises where it has no drop
    /// the deep map doesn't read as a fake; and apart, the fakes, sure from `leastFake`. A
    /// section the map names a drop is one only where the map has a beat grid or the track's
    /// drops lead (`dropLed`, ADR 0414): the map names drops on loudness alone, and on a track
    /// with no steady beat a loud crash after a lull is no drop. There it is an arrival, ranked
    /// with the map's arrivals by its rise, as on a track whose drops are all fakes.
    static func events(
        of map: SongMap, dropLed: Bool
    ) -> (events: [SongPlan.Event], fakes: [SongPlan.Event]) {
        typealias Event = SongPlan.Event
        let sections = map.sections
        let dropsCount = map.beat.isKnown || dropLed
        func dropRank(_ index: Int) -> Int? { dropsCount ? sections[index].dropRank : nil }
        let arrivalRanks: [Int: Int] =
            dropsCount
            ? sections.indices.reduce(into: [:]) { $0[$1] = sections[$1].arrivalRank }
            : Dictionary(
                uniqueKeysWithValues: sections.indices.filter {
                    sections[$0].dropRank != nil || sections[$0].arrivalRank != nil
                }.sorted {
                    sections[$0].rise != sections[$1].rise
                        ? sections[$0].rise > sections[$1].rise : $0 < $1
                }.enumerated().map { ($1, $0 + 1) })
        let readings = map.deep?.drops ?? []
        func reading(_ index: Int) -> DeepMap.DropReading? {
            readings.first { $0.section == index }
        }
        func isFake(_ index: Int) -> Bool {
            dropRank(index) != nil && (reading(index)?.fake ?? 0) >= SongPlan.leastFake
        }
        // A track whose drops are all fakes swells as one with none does.
        let hasDrops = sections.indices.contains { dropRank($0) != nil && !isFake($0) }
        let planned = sections.indices.compactMap { index -> Event? in
            let section = sections[index]
            let at = SongPlan.beatOnOrAfter(section.startSeconds, in: map.beat)
            if let rank = dropRank(index) {
                let stop = SongPlan.stop(at: at, in: map.deep)
                // A real drop after a fake builds up from what came before the fake: the track
                // pulled back into it.
                let before = (0..<index).last { !isFake($0) }.map { sections[$0] }
                let buildUp = SongPlan.BuildUp(before: before, drop: section, stop: stop)
                return Event(
                    kind: .drop(rank: rank), seconds: SongPlan.dropSeconds(of: section, map: map),
                    section: index, size: rank == 1 ? 1 : SongPlan.lesserSize, buildUp: buildUp,
                    takesOver: SongPlan.takesOver(
                        after: buildUp, drop: section, deep: map.deep, bars: map.beat.bars(at: at)),
                    restTimed: stop != nil, reading: reading(index),
                    cue: cue(
                        before: SongPlan.dropSeconds(of: section, map: map),
                        after: index > 0 ? sections[index - 1].startSeconds : 0, in: map))
            }
            if !hasDrops, let rank = arrivalRanks[index], rank <= SongPlan.swellRanks {
                return Event(
                    kind: .arrival(rank: rank), seconds: at,
                    section: index, size: rank == 1 ? 1 : SongPlan.lesserSize)
            }
            return nil
        }
        return (planned.filter { !isFake($0.section) }, planned.filter { isFake($0.section) })
    }

    /// The map's rank-1 arrival where it follows a breakdown, on a track whose `planned`
    /// events have a drop, where `events(of:dropLed:)` plans none: the whole band coming back
    /// after a breakdown into a part that isn't a drop (Shiva "Cosmic Dance Of Shiva" at
    /// 1:50). It swells as an arrival does, at `SongPlan.lesserSize`, so the largest drop
    /// stays the event the strongest material is held for. None on a track with no drop,
    /// whose arrivals are planned already.
    static func arrivalAfterBreakdown(of map: SongMap, planned: [SongPlan.Event]) -> [SongPlan
        .Event]
    {
        let sections = map.sections
        guard planned.contains(where: \.isDrop),
            let index = sections.indices.first(where: {
                $0 > 0 && sections[$0].arrivalRank == 1 && sections[$0 - 1].kind == .breakdown
            }),
            !planned.contains(where: { $0.section == index })
        else { return [] }
        return [
            SongPlan.Event(
                kind: .arrival(rank: 1),
                seconds: SongPlan.beatOnOrAfter(sections[index].startSeconds, in: map.beat),
                section: index, size: SongPlan.lesserSize)
        ]
    }

    /// The kinds of moment a build's tension is heard in.
    static let tensions: [DeepMap.Moment.Kind] = [.riser, .roll, .filterSweep]
    /// How sure the deep map must be of a tension cue, and how far before its drop one may
    /// start the build.
    static let leastCue: Float = 0.5
    static let longestBuildBeats = 32.0

    /// The earliest riser, roll or filter sweep of `map`'s deep map, sure from `leastCue`,
    /// before the drop at `seconds`, after `after` (the start of the section before it) and
    /// within `longestBuildBeats`; nil with none.
    static func cue(before seconds: Double, after: Double, in map: SongMap) -> Double? {
        let longest = longestBuildBeats * (map.beat.beatSeconds ?? 1)
        return (map.deep?.moments ?? []).filter { moment in
            tensions.contains(moment.kind) && moment.confidence >= leastCue
                && moment.seconds >= max(after, seconds - longest) && moment.seconds < seconds
        }.map(\.seconds).min()
    }
}
