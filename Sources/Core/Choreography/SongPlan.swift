import Analysis
import Foundation

/// What the director knows ahead from the song's map (ADR 0249): the events it plans, the
/// drops and a track's largest rises where it has no drops, each at its first beat; the
/// section of greatest weight, which it holds its strongest material for; whether the track
/// fades out; the beat count the grid gives; and the range and character to read the music
/// on. `advance(to:)` follows the played position, never a clock of its own, so a seek moves
/// it, and says what the position crossed. Values in, values out.
package struct SongPlan {
    /// A planned moment.
    package struct Event: Equatable {
        package enum Kind: Equatable {
            /// A drop, by its rank among the track's drops, 1 the largest: a burst.
            case drop(rank: Int)
            /// A rise of a track with no drops, by its rank: a swell of the whole field.
            case arrival(rank: Int)
        }

        package var kind: Kind
        /// Its first beat, or the section's start with no grid.
        package var seconds: Double
        package var section: Int
        /// Its size, 1 for the largest.
        package var size: Float
        /// For a drop, what built up to it, nil for none (`BuildUp`), and whether it may take
        /// the picture over (`takesOver(after:drop:deep:)`).
        var buildUp: BuildUp? = nil
        var takesOver = true
        /// Whether it fires where the music comes back after a rest (`dropSeconds(of:map:)`).
        var restTimed = false
        /// For a drop, what the deep map reads of it (`DeepMap.DropReading`): its build, its
        /// stop and how sure it is a fake.
        var reading: DeepMap.DropReading? = nil

        var isDrop: Bool { if case .drop = kind { true } else { false } }

        package var description: String {
            switch kind {
            case .drop(let rank): "drop #\(rank)"
            case .arrival(let rank): "arrival #\(rank)"
            }
        }
    }

    /// What one step of the position crossed.
    package struct Step {
        /// A section played into, not sought into.
        var entered: Int?
        /// An event whose first beat the position reached this step.
        var fired: Event?
        /// A fake drop whose hit the position reached this step (`fakes`).
        var fake: Event?
        /// An event whose preparation began this step.
        var announced: Event?
        /// Whether a phrase of the deep map's began this step (`Phrases`).
        var phrase = false
        /// A section whose look the position reached this step, where the deep map's bars
        /// are sure (`sectionLooks`).
        var sectionLook: Int?
        /// How far into the preparation for the next event the position is, 0 to 1, times
        /// its size.
        package var prepare: Float = 0
        /// Whether the position jumped, a seek or the plan's first step.
        package var sought = false
        /// Whether this is the plan's first step, which jumped from no position: the music
        /// didn't, so the beat clock hands over to the grid rather than jump to it (ADR 0299).
        var first = false
    }

    /// The arrivals that swell, by rank, in a track with no drops.
    static let swellRanks = 2
    /// The size of every drop or arrival but the largest.
    static let lesserSize: Float = 0.6
    /// A position that moves further than this past the step's time has jumped.
    static let jumpSeconds = 0.5
    static let longestHitch = 2.0
    /// A live burst needs a section the map calls a drop or main part at least this intense,
    /// and no planned event within `liveBurstBeats` beats, or seconds with no grid.
    static let liveBurstIntensity: Float = 0.6
    static let liveBurstBeats = 32.0
    /// How sure the deep map must be that a drop is a fake for it to fire nothing.
    static let leastFake: Float = 0.5
    /// The fast intensity a live return reaches to burst in a track whose map has no drop.
    static let strongReturn: Float = 0.9
    /// A track fades out when it ends on an outro and its last seconds are under this share of
    /// the part before.
    package static let fadeSeconds = 3.0
    static let fadeShare: Float = 0.5

    package let map: SongMap
    package let events: [Event]
    /// The drops the deep map reads as fakes, sure from `leastFake`, which fire nothing of a
    /// drop's (99v-a): not in `events`, so nothing prepares for them, gathers into them or
    /// counts them as the next drop.
    let fakes: [Event]
    /// The section the strongest material is held for: the largest drop's, or the largest
    /// arrival's.
    let topSection: Int?
    let fadesOut: Bool
    /// What kind of music the track is (99v0d), from the tags and the map.
    package let reading: TrackReading
    /// Whether the tags name a genre known for its drops, or the reading is mostly of kinds
    /// whose drops lead: they are prepared longer and hit harder.
    let dropLed: Bool
    package let range: (lowest: Float, highest: Float)
    package let traits: TrackCharacter.Traits
    /// The deep map's phrases, where its bars are sure; nil where the director counts its own.
    package let phrases: Phrases?
    /// Where each section's look changes on sure bars: its start, or the deep map's change
    /// of letter within `snapSeconds` of it, which is the bar the change falls in.
    let sectionLooks: [Double]?
    /// Each section's root, the earlier section whose look it brings back (`roots(of:at:deep:)`).
    let roots: [Int?]
    /// Each section's beat-aligned start (first beat on or after `startSeconds`, never early).
    private let sectionStarts: [Double]
    /// Added to the grid's beat index, so the largest event's beat starts a phrase.
    private let beatOffset: Int
    private let phraseBeats: Int
    private var position: Double?
    /// The furthest the position has been since the last jump; events up to it have fired.
    private(set) var reached: Double?
    private var section = 0
    /// The start of the section of the event last announced, which a plan made again carries
    /// over by section, as the events' order can change when a fake leaves them.
    private var announcedSection: Double?
    /// The starts of the sections of the events fired since the last jump, by start since a
    /// plan made again may have other sections (ADR 0312), by this plan or an earlier plan
    /// of the track at the times it gave them, which fire no more
    /// (`init(map:families:phraseBeats:following:)`). Only a firing counts: a position that
    /// jumped past an event fired nothing, so a later plan still fires it at its new time.
    private(set) var firedBefore: Set<Double> = []
    /// The last section played into since the last jump.
    private var enteredSection: Int?
    /// The last section an earlier plan of the track with no sure bars changed the look of at
    /// its start, since the last jump, which `sectionLooks` doesn't change again; 0 with none.
    private var lookedSection = 0

    /// The first beat of `grid` on or after `seconds`, never rounding backward ahead of the
    /// change; falls back to `seconds` with no grid or past the grid's end.
    static func beatOnOrAfter(_ seconds: Double, in grid: BeatGrid?) -> Double {
        guard let grid else { return seconds }
        var index = grid.nearestBeat(to: seconds)
        var at = grid.seconds(ofBeat: index)
        // A tiny epsilon keeps exact beat multiples from advancing to the following beat.
        if at < seconds - 1e-6 {
            index += 1
            guard index < grid.count else { return seconds }
            at = grid.seconds(ofBeat: index)
        }
        return max(at, seconds)
    }

    /// The plan of `map`, a track whose tags named `families`, with phrases of `phraseBeats`.
    /// Made again for the same track's map with its deep map, `following` the plan of its
    /// first part, it goes on from where that one played: the beat count keeps its offset, so
    /// nothing counted in beats jumps; a phrase or event begins where the position next
    /// crosses one, none fires for a time already passed, and an event that fired at its old
    /// time doesn't fire again at its new one.
    init(map: SongMap, families: [GenreFamily], phraseBeats: Int, following old: SongPlan? = nil) {
        self.phraseBeats = phraseBeats
        self.map = map
        phrases = Phrases(map.deep?.bars)
        let sections = map.sections
        let grid = map.beats
        let aligned = sections.indices.map { index in
            index == 0
                ? sections[index].startSeconds
                : Self.beatOnOrAfter(sections[index].startSeconds, in: grid)
        }
        sectionStarts = aligned
        sectionLooks = phrases.map { _ in Self.looks(at: aligned, deep: map.deep) }
        roots = Self.roots(of: sections, at: sectionLooks ?? aligned, deep: map.deep)
        let readings = map.deep?.drops ?? []
        func reading(_ index: Int) -> DeepMap.DropReading? {
            readings.first { $0.section == index }
        }
        func isFake(_ index: Int) -> Bool {
            sections[index].dropRank != nil && (reading(index)?.fake ?? 0) >= Self.leastFake
        }
        // A track whose drops are all fakes swells as one with none does.
        let hasDrops = sections.indices.contains { sections[$0].dropRank != nil && !isFake($0) }
        let planned = sections.indices.compactMap { index -> Event? in
            let section = sections[index]
            let at = Self.beatOnOrAfter(section.startSeconds, in: grid)
            if let rank = section.dropRank {
                let stop = Self.stop(at: at, in: map.deep)
                // A real drop after a fake builds up from what came before the fake: the track
                // pulled back into it.
                let before = (0..<index).last { !isFake($0) }.map { sections[$0] }
                let buildUp = BuildUp(before: before, drop: section, stop: stop)
                return Event(
                    kind: .drop(rank: rank), seconds: Self.dropSeconds(of: section, map: map),
                    section: index, size: rank == 1 ? 1 : Self.lesserSize, buildUp: buildUp,
                    takesOver: Self.takesOver(after: buildUp, drop: section, deep: map.deep),
                    restTimed: stop != nil, reading: reading(index))
            }
            if !hasDrops, let rank = section.arrivalRank, rank <= Self.swellRanks {
                return Event(
                    kind: .arrival(rank: rank), seconds: at,
                    section: index, size: rank == 1 ? 1 : Self.lesserSize)
            }
            return nil
        }
        events = planned.filter { !isFake($0.section) }
        fakes = planned.filter { isFake($0.section) }
        let top = events.first { $0.size == 1 }
        topSection = top?.section
        if let old {
            beatOffset = old.beatOffset
            (position, reached, section) = (old.position, old.reached, old.section)
            announcedSection = old.announcedSection
            firedBefore = old.firedBefore
            lookedSection = old.phrases == nil ? old.enteredSection ?? 0 : old.lookedSection
        } else if let grid, let top {
            let beat = Int(((top.seconds - grid.firstSeconds) / grid.beatSeconds).rounded())
            beatOffset =
                ((phraseBeats - beat % phraseBeats) % phraseBeats + phraseBeats)
                % phraseBeats
        } else {
            beatOffset = 0
        }
        if let last = sections.last {
            let end = map.durationSeconds
            let tail = stride(from: max(end - Self.fadeSeconds, 0), to: end, by: 0.1)
                .map { map.frame(at: $0).intensity }
            let mean = tail.reduce(0, +) / Float(max(tail.count, 1))
            // An outro quieter than the part before it, whose last seconds are quieter still:
            // a fade, not a cut.
            fadesOut =
                last.kind == .outro
                && mean < Self.fadeShare * (sections.dropLast().last?.intensity ?? 0)
        } else {
            fadesOut = false
        }
        self.reading = TrackReading(map: map, families: families)
        dropLed =
            families.contains { $0.prior.drops >= GenreFamily.dropLedPrior } || self.reading.dropLed
        range = map.mixRange
        let character = map.character
        traits = TrackCharacter.Traits(
            hardness: character.hardness, pace: character.pace, drops: character.drops,
            calm: character.calm)
    }

    /// "127 BPM, 6 sections, 2 drops", for the log.
    package var summary: String {
        let beat = map.beats.map { String(format: "%.0f BPM", $0.bpm) } ?? "no steady beat"
        let drops = events.filter(\.isDrop).count
        let arrivals = events.count - drops
        let planned =
            drops > 0
            ? "\(drops) drop\(drops == 1 ? "" : "s")"
            : "\(arrivals) swell\(arrivals == 1 ? "" : "s")"
        let phrased = phrases.map { _ in ", phrases of \(Phrases.bars) bars from the map" } ?? ""
        let faked = fakes.isEmpty ? "" : " and \(fakes.count) fake\(fakes.count == 1 ? "" : "s")"
        return "\(beat), \(map.sections.count) sections, \(planned)\(faked)\(phrased)"
    }

    /// The grid the beat follows at `seconds`: the map's, else the span of Music
    /// Understanding's beats stored for then (ADR 0301), with the beats of the spans before it;
    /// nil with neither, where the beat clock counts on its own.
    package func grid(at seconds: Double) -> (grid: BeatGrid, beatsBefore: Int)? {
        if let beats = map.beats { return (beats, 0) }
        return map.beatSpans?.grid(at: seconds)
    }

    /// The beat count at `seconds`, its fraction the phase, nil with no grid; under 0 before
    /// the grid's first beat.
    package func beat(at seconds: Double) -> Double? {
        guard let (grid, before) = grid(at: seconds) else { return nil }
        return (seconds - grid.firstSeconds) / grid.beatSeconds + Double(before + beatOffset)
    }

    /// The seconds of `beats` beats at the grid's tempo, or `beats` seconds with no grid.
    package func seconds(ofBeats beats: Double) -> Double {
        beats * (map.beats?.beatSeconds ?? 1)
    }

    /// The preparation's length before `event`, for a lead of `leadBeats`.
    func lead(_ event: Event, leadBeats: Float) -> Double {
        seconds(ofBeats: Double(leadBeats) * (dropLed && event.isDrop ? 2 : 1))
    }

    /// Whether the section `index` opens with a drop, a fake one too, whose look it keeps.
    func opensWithDrop(_ index: Int) -> Bool {
        (events + fakes).contains { $0.section == index && $0.isDrop }
    }

    func sectionIndex(at seconds: Double) -> Int {
        sectionStarts.lastIndex { $0 <= seconds } ?? 0
    }

    /// Follows the position to `seconds` after a step of `dt`, preparing `leadBeats` before
    /// each event. `sought` says the position jumped; so does one that went back further than
    /// `jumpSeconds` or on further than `longestHitch`: a frame that stalled less than that
    /// still fires what it passed. An event fires once, when the position first
    /// passes it since the last jump, however the position wavers.
    package mutating func advance(
        to seconds: Double, dt: Float, leadBeats: Float, sought: Bool = false
    ) -> Step {
        var step = Step()
        let last = position
        position = seconds
        let now = sectionIndex(at: seconds)
        defer { section = now }
        guard let last, let reached, !sought, seconds - last <= Self.longestHitch,
            seconds >= reached - Self.jumpSeconds
        else {
            step.sought = true
            step.first = last == nil
            announcedSection = nil
            firedBefore = []
            (enteredSection, lookedSection) = (nil, 0)
            reached = seconds
            return step
        }
        if seconds > reached {
            if now != section { (step.entered, enteredSection) = (now, now) }
            step.fired = events.last {
                $0.seconds > reached && $0.seconds <= seconds
                    && !firedBefore.contains(start(of: $0))
            }
            if let fired = step.fired { firedBefore.insert(start(of: fired)) }
            step.fake = fakes.last {
                $0.seconds > reached && $0.seconds <= seconds
                    && !firedBefore.contains(start(of: $0))
            }
            if let fake = step.fake { firedBefore.insert(start(of: fake)) }
            step.phrase = phrases?.began(from: reached, to: seconds) ?? false
            step.sectionLook = sectionLooks?.indices.last { index in
                index > lookedSection && sectionLooks![index] > reached
                    && sectionLooks![index] <= seconds
            }
            self.reached = seconds
        }
        if let next = events.first(where: { $0.seconds > seconds }) {
            let lead = lead(next, leadBeats: leadBeats)
            let into = 1 - (next.seconds - seconds) / lead
            if into > 0 {
                step.prepare = Float(into) * next.size
                if announcedSection != start(of: next) {
                    announcedSection = start(of: next)
                    step.announced = next
                }
            }
        }
        return step
    }

    /// Whether a live burst at `seconds`, with the fast intensity at `fast`, is one the map
    /// vouches for: in a track with drops, in an intense drop or main part, away from every
    /// planned event and fake drop. In a track with none, the map may have missed one, so a
    /// return that comes near the top, in an intense part of a track the map doesn't call
    /// calm, still bursts.
    func allowsLiveBurst(at seconds: Double, fast: Float) -> Bool {
        let section = map.sections[sectionIndex(at: seconds)]
        let away = self.seconds(ofBeats: Self.liveBurstBeats)
        guard section.intensity >= Self.liveBurstIntensity,
            !(events + fakes).contains(where: { abs($0.seconds - seconds) < away })
        else { return false }
        guard events.contains(where: \.isDrop) else {
            return traits.calm < LookDirector.calmLooks && fast >= Self.strongReturn
        }
        return [.drop, .main].contains(section.kind)
    }

    /// Whether `seconds` is in the first phrase of its section, where a phrase's comet lands.
    func opensSection(at seconds: Double) -> Bool {
        let start = sectionStarts[sectionIndex(at: seconds)]
        return seconds - start < phrases?.seconds ?? self.seconds(ofBeats: Double(phraseBeats))
    }

    /// Whether a section starts after `seconds` and within `span` seconds of it.
    func sectionStarts(after seconds: Double, within span: Double) -> Bool {
        sectionStarts.contains { $0 > seconds && $0 - seconds <= span }
    }

    /// Whether `seconds` is before the section the strongest material is held for.
    func holdsBack(at seconds: Double) -> Bool {
        guard let topSection else { return false }
        return seconds < sectionStarts[topSection]
    }

    /// How far into a faded ending `seconds` is, 0 to 1; 0 outside it or for a track that
    /// ends by a cut.
    func windDown(at seconds: Double) -> Float {
        guard fadesOut, let last = map.sections.last else { return 0 }
        return Float(
            min(max((seconds - last.startSeconds) / (last.endSeconds - last.startSeconds), 0), 1))
    }
}
