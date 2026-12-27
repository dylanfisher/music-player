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
        /// For a drop, the riser, roll or filter sweep its preparation starts from, where the
        /// deep map hears one before it (`Score.cue(before:after:in:)`).
        var cue: Double? = nil
        /// How a drop the map's sections miss was found (`FoundDrops`), nil for the map's own,
        /// and where its build starts.
        var found: Found? = nil
        var from: Double? = nil
        /// How much the music round a found swell swells, 0 to 1 (`FoundDrops.swelling`).
        var swelling: Float = 0
        /// How intense it is in itself, 0 to 1 (`DropStature`).
        var stature: Float = 1
        /// Whether it waits for its cycle's turn (`TurnHold`), so it is answered small.
        var isHeld = false

        var isDrop: Bool { if case .drop = kind { true } else { false } }

        package var description: String {
            switch kind {
            case .drop(let rank): "\(found?.rawValue ?? "drop") #\(rank)"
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
        /// A bass return whose beat the position reached this step (ADR 0437).
        var bassReturn: BassReturn?
        /// Whether a phrase of the deep map's began this step (`Phrases`).
        var phrase = false
        /// A section whose look the position reached this step, where the deep map's bars
        /// are sure (`sectionLooks`).
        var sectionLook: Int?
        /// How far into the preparation for the next event the position is, 0 to 1, times
        /// its size.
        package var prepare: Float = 0
        /// The seconds to the planned drop the preparation is for; nil while none prepares,
        /// or for an arrival.
        var toDrop: Double?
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
    /// The last seconds of a partial map the director doesn't plan from (ADR 0427): sections
    /// and beats found near where the decode stopped are read from audio cut short.
    static let partialMarginSeconds = 10.0

    package let map: SongMap
    /// The whole track laid out from the map, the reading and the track's seed (ADR 0313).
    let score: Score
    /// The camera's plan, laid with the score (99v2e, ADR 0343), and as before Praised
    /// Leanings, for the lever off (ADR 0502).
    let camera: CameraPlan
    let evenCamera: CameraPlan
    package var events: [Event] { score.events }
    /// The drops the deep map reads as fakes, sure from `leastFake`, which fire nothing of a
    /// drop's (99v-a): not in `events`, so nothing prepares for them, gathers into them or
    /// counts them as the next drop.
    var fakes: [Event] { score.fakes }
    /// The section the strongest material is held for: the largest drop's, or the largest
    /// arrival's.
    let topSection: Int?
    /// What kind of music the track is (99v0d), from the tags and the map.
    package let reading: TrackReading
    /// Whether the tags name a genre known for its drops, or the reading is mostly of kinds
    /// whose drops lead: they are prepared longer and hit harder.
    let dropLed: Bool
    package let range: (lowest: Float, highest: Float)
    package let traits: TrackCharacter.Traits
    /// The drums' usual strength, which a part is read against (`PartReading.usualDrums`).
    let usualDrums: Float?
    /// The bass's, 0 with no such layer, which a drum solo is without (`BreakIntensity.solo`).
    let usualBass: Float
    /// How far each second is speech alone (`SpokenWord`, ADR 0598), and the mean of it; none for
    /// a map without names.
    let spoken: [Float]
    let spokenMean: Float
    /// The turns inside a section the director answers (`SectionTurns`, ADR 0472).
    let turns: [SectionTurns.Turn]
    /// The instruments coming in the director answers (`InstrumentEntrances`, ADR 0479).
    let entrances: [InstrumentEntrances.Entrance]
    /// Where the kick thins or drops out and comes back (`KickPattern`, ADR 0504).
    let kick: KickPattern
    /// Where the drums come in after bars without them (`DrumEntrance`, ADR 0479), nil for a map
    /// without the drums' courses.
    let kits: [DrumEntrance.Entrance]?
    /// Where the music comes back after a breakdown (`Comeback`, ADR 0527), and `kits`, one of
    /// them where they share a bar.
    let entering: [DrumEntrance.Entrance]
    /// The bar the track's densest break reaches its top on (`BreakIntensity.peak`, ADR 0504).
    let breakPeak: Double?
    /// When the track first peaks (`QuietBuild.firstPeak`, ADR 0482), nil for one that doesn't.
    let firstPeak: Double?
    /// How strongly each reading with a course stands in each section (`CourseLeads`, ADR
    /// 0504), nil for a map with none.
    let courseLeads: [[Float?]]?
    /// How far each part asks to lead, bar by bar, and which does (`PartClaims`, ADR 0635); nil
    /// before the deep map.
    let partClaims: PartClaims?
    /// How far each drum hit is out of the figure it falls in (`HitFigures`, ADR 0637); nil for a map
    /// without its hits or bars.
    let hitFigures: HitFigures?
    /// How far each is in a roll or a fill (`HitRuns`, ADR 0637).
    let hitRuns: HitRuns?
    /// The rests before its heavy hits (`HitRests`, ADR 0637).
    let hitRests: HitRests?
    /// The bars that bring back one from longer ago than a loop (`RiffReturns`, ADR 0641); nil for a
    /// map without its hits and figures.
    let riffReturns: RiffReturns?
    /// The chords its map holds (`MapChords`, ADR 0641); nil without its beats.
    let chords: MapChords?
    /// Each section's traits as a shift from the track's (`PartReading.shifts(in:)`, ADR 0461).
    let partShifts: [TrackCharacter.Traits]
    /// The map's beat, its one grid or its spans (ADR 0529).
    let beat: TrackBeat
    /// The steady cycle of a track with no beat (`SongCycle`, ADR 0545), nil with none.
    let cycle: SongCycle?
    /// How loud the track gets: the level only a twentieth of it is over.
    let loudest: Float
    /// Where it is loud and its intensity reads quiet, and the lever that counts by.
    let fierce: FierceParts
    var fierceLever: Float = 0
    /// Where a loud part is led by its drums, or strains with none (`LoudLead`).
    let loudLeads: LoudLeads
    /// The deep map's phrases, where its bars are sure, one for each span on a track of spans;
    /// empty where the director counts its own (`phrases(at:)`).
    let everyPhrases: [Phrases]
    /// The beat count each span starts at (`counts(of:phraseBeats:top:)`).
    private let spanCounts: [Int]
    /// Where each section's look changes on sure bars: its start, or the deep map's change
    /// of letter within `snapSeconds` of it, which is the bar the change falls in.
    var sectionLooks: [Double]? { score.looks }
    /// Each section's root, the earlier section whose look it brings back (`roots(of:at:deep:)`).
    var roots: [Int?] { score.roots }
    /// Each section's beat-aligned start (first beat on or after `startSeconds`, never early).
    private var sectionStarts: [Double] { score.starts }
    /// Added to the grid's beat index, so the largest event's beat starts a phrase.
    let beatOffset: Int
    private let phraseBeats: Int
    private(set) var position: Double?
    /// The furthest the position has been since the last jump; events up to it have fired.
    private(set) var reached: Double?
    private(set) var section = 0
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

    /// The first beat of `beat` on or after `seconds`, never rounding backward ahead of the
    /// change; falls back to `seconds` where no beat plays then or past its grid's end.
    static func beatOnOrAfter(_ seconds: Double, in beat: TrackBeat) -> Double {
        guard let grid = beat.grid(at: seconds) else { return seconds }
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
    /// time doesn't fire again at its new one. `seed` is the track's, which the score's
    /// sections draw their looks from.
    init(
        map: SongMap, families: [GenreFamily], phraseBeats: Int, seed: UInt32 = 1,
        findsDrops: Bool = true, following old: SongPlan? = nil
    ) {
        self.phraseBeats = phraseBeats
        let beat = map.beat
        self.beat = beat
        everyPhrases = Phrases.every(of: beat)
        cycle = beat.isKnown ? nil : SongCycle.find(in: map)
        let levels = (0..<map.frameCount).map { map.frame($0).level }.sorted()
        loudest = levels.isEmpty ? 0 : levels[levels.count * 19 / 20]
        fierce = FierceParts(map: map)
        let grid = beat.grid
        reading = TrackReading(map: map, families: families)
        dropLed = Self.leadsWithDrops(families: families, reading: reading)
        score = Score.lay(
            map: map, reading: reading, dropLed: dropLed, seed: seed, findsDrops: findsDrops)
        // From here a section that parts come into is a main part, not a breakdown. The
        // events and their build-ups are laid from the map as analyzed.
        let map = map.heardAsMain(Self.entered(map, returns: score.bassReturns))
        self.map = map
        camera = CameraPlan.lay(score: score, beatSeconds: beat.beatSeconds ?? 0.5)
        evenCamera = CameraPlan.lay(
            score: score, beatSeconds: beat.beatSeconds ?? 0.5, leanings: false)
        let events = score.events
        let top = events.first { $0.size == 1 }
        topSection = top?.section
        if let old {
            beatOffset = Self.offset(of: grid, phraseBeats: phraseBeats, following: old)
            (position, reached, section) = (old.position, old.reached, old.section)
            announcedSection = old.announcedSection
            firedBefore = old.firedBefore
            lookedSection =
                old.sectionLooks == nil ? old.enteredSection ?? 0 : old.lookedSection
        } else if let grid, let top {
            let beat = Int(((top.seconds - grid.firstSeconds) / grid.beatSeconds).rounded())
            beatOffset =
                ((phraseBeats - beat % phraseBeats) % phraseBeats + phraseBeats)
                % phraseBeats
        } else {
            beatOffset = 0
        }
        spanCounts = Self.counts(
            of: beat, phraseBeats: phraseBeats, top: top?.seconds,
            following: old.flatMap { old in
                old.position.flatMap { at in old.beat(at: at).map { (at, $0) } }
            })
        range = map.mixRange
        usualDrums = PartReading.usualDrums(in: map)
        loudLeads = LoudLeads(map: map, fierce: fierce, usualDrums: usualDrums)
        usualBass =
            map.layers?.bass.map { PartReading.usual($0, over: map.durationSeconds) } ?? 0
        let bar = beat.barSeconds
        turns = SectionTurns.answered(
            SectionTurns.turns(in: map), events: events + score.fakes,
            returns: score.bassReturns, bar: bar)
        let bars = SectionTurns.bars(of: map)
        entrances = InstrumentEntrances.answered(
            InstrumentEntrances.entrances(in: map),
            near: map.sections.map(\.startSeconds) + (events + score.fakes).map(\.seconds)
                + LayerEvents(map: map).events.map(\.seconds)
                + score.bassReturns.map(\.seconds) + turns.map(\.seconds),
            bar: bars.count > 1 ? bar : InstrumentEntrances.barSeconds(of: map, bars: bars))
        kick = KickPattern(map: map)
        kits = DrumEntrance.entrances(in: map, events: events + score.fakes)
        entering = Self.entering(
            Self.comebacks(
                of: map, events: FoundDrops.opening(events, in: map), fakes: score.fakes),
            kits: kits ?? [], bar: bar)
        courseLeads = CourseLeads.strengths(in: map)
        partClaims = PartClaims(map: map)
        hitFigures = HitFigures(map.deep?.hits, loops: map.deep?.loops)
        let beatSeconds = { (seconds: Double) in
            beat.grid(at: seconds)?.beatSeconds ?? beat.beatSeconds ?? 0.5
        }
        hitRuns = HitRuns(map.deep?.hits, beatSeconds: beatSeconds)
        hitRests = HitRests(map.deep?.hits, beatSeconds: beatSeconds)
        riffReturns = RiffReturns(map.deep)
        chords = MapChords(map.deep)
        breakPeak = BreakIntensity.peak(in: map, events: events + score.fakes)
        firstPeak = QuietBuild.firstPeak(in: map, events: events)
        partShifts = PartReading.shifts(in: map)
        spoken = SpokenWord.course(of: map)
        spokenMean = spoken.reduce(0, +) / Float(max(spoken.count, 1))
        let character = map.character
        traits = TrackCharacter.Traits(
            hardness: character.hardness, pace: character.pace, drops: character.drops,
            calm: character.calm)
    }

    /// Whether the tags name a genre known for its drops, or the reading is mostly of kinds
    /// whose drops lead.
    static func leadsWithDrops(families: [GenreFamily], reading: TrackReading) -> Bool {
        families.contains { $0.prior.drops >= GenreFamily.dropLedPrior } || reading.dropLed
    }

    /// What the map gives the intensity at `seconds`: the track's range and its averages there.
    func intensity(at seconds: Double) -> Intensity.Mapped {
        Intensity.Mapped(
            range: range, heard: map.heard(at: seconds),
            lift: fierce.lift(at: seconds, lever: fierceLever))
    }

    /// "127 BPM, 6 sections, 2 drops", for the log.
    package var summary: String {
        let tempo =
            beat.bpm.map { String(format: beat.grid == nil ? "about %.0f BPM" : "%.0f BPM", $0) }
            ?? "no steady beat"
        let drops = events.filter(\.isDrop).count
        let arrivals = events.count - drops
        let planned =
            drops > 0
            ? "\(drops) drop\(drops == 1 ? "" : "s")"
            : "\(arrivals) swell\(arrivals == 1 ? "" : "s")"
        let phrased =
            everyPhrases.isEmpty ? "" : ", phrases of \(Phrases.bars) bars from the map"
        let faked = fakes.isEmpty ? "" : " and \(fakes.count) fake\(fakes.count == 1 ? "" : "s")"
        let cycled = cycle.map { ", \($0.summary)" } ?? ""
        return "\(tempo), \(map.sections.count) sections, \(planned)\(faked)\(phrased)\(cycled)"
    }

    /// The grid the beat follows at `seconds`: the map's, else its span then (ADR 0301,
    /// ADR 0529); nil with neither, where the beat clock counts on its own.
    package func grid(at seconds: Double) -> BeatGrid? { beat.grid(at: seconds) }

    /// The beat count at `seconds`, its fraction the phase, nil with no grid; under 0 before
    /// the grid's first beat.
    package func beat(at seconds: Double) -> Double? {
        guard let grid = beat.grid(at: seconds) else { return nil }
        let before = beat.spans?.index(at: seconds).map { spanCounts[$0] } ?? beatOffset
        return (seconds - grid.firstSeconds) / grid.beatSeconds + Double(before)
    }

    /// The grid and the phrases at the position last played, a track of one grid's at any.
    var gridNow: BeatGrid? { beat.grid ?? position.flatMap(beat.grid(at:)) }
    var phrasesNow: Phrases? { phrases(at: position) }

    /// The seconds of `beats` beats at the track's tempo, or `beats` seconds with no beat.
    package func seconds(ofBeats beats: Double) -> Double {
        beats * (beat.beatSeconds ?? 1)
    }

    /// The preparation's length before `event`, for a lead of `leadBeats`, or from its tension
    /// cue where that comes earlier: the build rises from the cue to the drop. A found drop's is
    /// its stop, or its swell from where it begins.
    func lead(_ event: Event, leadBeats: Float) -> Double {
        if let from = event.from { return event.seconds - from }
        return max(
            seconds(ofBeats: Double(leadBeats) * (dropLed && event.isDrop ? 2 : 1)),
            event.cue.map { event.seconds - $0 } ?? 0)
    }

    /// The seconds from `seconds` to where the preparation for the next event starts, 0 in it,
    /// where that event is a drop; nil where it isn't.
    func secondsToPreparation(at seconds: Double, leadBeats: Float) -> Float? {
        guard events.first(where: { $0.seconds > seconds })?.isDrop == true else { return nil }
        return secondsToAnyPreparation(at: seconds, leadBeats: leadBeats)
    }

    /// The same whatever the next event is; nil with none ahead.
    func secondsToAnyPreparation(at seconds: Double, leadBeats: Float) -> Float? {
        guard let next = events.first(where: { $0.seconds > seconds }) else { return nil }
        return Float(max(next.seconds - lead(next, leadBeats: leadBeats) - seconds, 0))
    }

    /// Whether the section `index` opens with a drop, a fake one too, whose look it keeps.
    func opensWithDrop(_ index: Int) -> Bool {
        (events + fakes).contains { $0.section == index && $0.isDrop && $0.found == nil }
    }

    func sectionIndex(at seconds: Double) -> Int {
        sectionStarts.lastIndex { $0 <= seconds } ?? 0
    }

    /// What the log calls `map` when it is planned from after `old`'s map.
    static func news(_ map: SongMap, after old: SongPlan?) -> String {
        if map.partial { return String(format: "map so far, to %.0f s: ", map.durationSeconds) }
        if map.stale { return "map of an older analysis: " }
        if old?.map.stale == true { return "map of this analysis: " }
        return old == nil || old?.map.partial == true
            ? "map: " : old?.map.deep == nil ? "deep map: " : "names: "
    }

    /// What the log says when the director stops planning: past a partial map's cover when
    /// `uncovered` (ADR 0427), else without a map.
    static func live(uncovered: Bool) -> String {
        uncovered ? "live, past the map so far" : "live, without the map"
    }

    /// Whether the map vouches for `seconds`: all of a whole map, a partial one to
    /// `partialMarginSeconds` before where it ends (ADR 0427).
    package func covers(_ seconds: Double) -> Bool {
        !map.partial || seconds < map.durationSeconds - Self.partialMarginSeconds
    }

    /// Forgets the position, so the next `advance` is the plan's first step, which joins the
    /// music as a plan arriving mid-song does: after a time the director played live past
    /// where a partial map ended (ADR 0427).
    mutating func rejoin() {
        position = nil
    }

    /// Follows the position to `seconds` after a step of `dt`, preparing `leadBeats` before
    /// each event. `sought` says the position jumped; so does one that went back further than
    /// `jumpSeconds` or on further than `longestHitch`: a frame that stalled less than that
    /// still fires what it passed. An event fires once, when the position first
    /// passes it since the last jump, however the position wavers. The densest break's peak is
    /// prepared as an event of `lesserSize` is, times `breaks`, Break Intensity.
    package mutating func advance(
        to seconds: Double, dt: Float, leadBeats: Float, breaks: Float = 0, sought: Bool = false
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
                $0.seconds > reached && $0.seconds <= seconds && !hasFired($0)
            }
            if let fired = step.fired { firedBefore.insert(start(of: fired)) }
            step.fake = fakes.last {
                $0.seconds > reached && $0.seconds <= seconds
                    && !firedBefore.contains(start(of: $0))
            }
            if let fake = step.fake { firedBefore.insert(start(of: fake)) }
            step.bassReturn = bassReturn(from: reached, to: seconds)
            step.phrase = phrases(at: seconds)?.began(from: reached, to: seconds) ?? false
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
                if next.isDrop { step.toDrop = next.seconds - seconds }
                if announcedSection != start(of: next) {
                    announcedSection = start(of: next)
                    step.announced = next
                }
            }
        }
        if let breakPeak, breakPeak > seconds {
            let into = 1 - (breakPeak - seconds) / self.seconds(ofBeats: Double(leadBeats))
            step.prepare = max(step.prepare, breaks * Self.lesserSize * Float(max(into, 0)))
        }
        return step
    }

    /// Whether a live burst at `seconds`, with the fast intensity at `fast`, is one the map
    /// vouches for: in a track with drops, in an intense drop or main part, away from every
    /// planned event and fake drop. In a track with none, the map may have missed one, so a
    /// return that comes near the top, in an intense part of a track the map doesn't call
    /// calm, still bursts: the calm of the part, `part` of the way from the track's (ADR 0461).
    /// The director logs one it holds back, at most once a burst's spacing.
    func allowsLiveBurst(at seconds: Double, fast: Float, part: Float = 0) -> Bool {
        let index = sectionIndex(at: seconds)
        let section = map.sections[index]
        let away = self.seconds(ofBeats: Self.liveBurstBeats)
        guard section.intensity >= Self.liveBurstIntensity,
            !(events + fakes).contains(where: { abs($0.seconds - seconds) < away })
        else { return false }
        guard events.contains(where: { $0.isDrop && $0.found == nil }) else {
            let calm = traits.mixed(with: traits.shifted(partShifts[index]), part).calm
            return calm < LookDirector.calmLooks && fast >= Self.strongReturn
        }
        return [.drop, .main].contains(section.kind)
    }

    /// Whether `seconds` is in the first phrase of its section, where a phrase's comet lands.
    func opensSection(at seconds: Double) -> Bool {
        let start = sectionStarts[sectionIndex(at: seconds)]
        return seconds - start
            < phrases(at: seconds)?.seconds ?? self.seconds(ofBeats: Double(phraseBeats))
    }

    /// Whether `seconds` is on a section's first beat, within half a beat of it.
    func isFirstBeat(at seconds: Double) -> Bool {
        sectionStarts.contains { abs($0 - seconds) <= self.seconds(ofBeats: 0.5) }
    }

    /// The section whose look changes from `from` up to `to`, the last such, nil with none; not
    /// the track's first, nor one a drop opens, whose look is the drop's.
    func sectionLook(from: Double, to: Double) -> Int? {
        let times = sectionLooks ?? sectionStarts
        return times.indices.last {
            $0 > 0 && times[$0] >= from && times[$0] < to && !opensWithDrop($0)
        }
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

    /// How far into the ending `seconds` is, 0 to 1, from the fade's start or the last chord
    /// to the track's end (`Score.Ending`); 0 before it and for a track that ends by a cut.
    func windDown(at seconds: Double) -> Float {
        guard let from = score.ending.start, let last = map.sections.last else { return 0 }
        return Float(min(max((seconds - from) / max(last.endSeconds - from, 0.001), 0), 1))
    }
}
