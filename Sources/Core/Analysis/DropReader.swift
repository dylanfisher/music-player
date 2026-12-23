import Foundation
import StrictKeys

extension DeepMap {
    /// What the deep map reads of one of the map's drops (99v-a): how sure it is a fake, one
    /// whose energy, low end and density don't hold up a bar or two past its hit, the track
    /// pulling back into its build; the build of rising tension before it, from where, and how
    /// tense; and the stop just before the hit, from where and how many beats long.
    package struct DropReading: Sendable, Equatable, Codable {
        /// The drop's index among the map's own sections (`SongMap.sections`), which the
        /// director plans from, not among the deep map's.
        package var section: Int
        /// Where it hits: where the music comes back after its stop, else the section's start.
        package var seconds: Double
        /// How sure it is a fake, 0 to 1.
        package var fake: Float
        /// Where the build before it starts, nil with none, and its tension, 0 to 1: from the
        /// risers, rolls and filter sweeps that lead into the drop, more sure and more of them
        /// the more tense; or a share for the map's build part alone with none.
        package var buildStart: Double?
        package var tension: Float
        /// Where its stop starts, nil with none, and how many beats it lasts.
        package var stopStart: Double?
        package var stopBeats: Double?

        enum CodingKeys: String, CodingKey, CaseIterable {
            case section, seconds, fake, buildStart, tension, stopStart, stopBeats
        }

        init(
            section: Int, seconds: Double, fake: Float, buildStart: Double? = nil,
            tension: Float = 0, stopStart: Double? = nil, stopBeats: Double? = nil
        ) {
            self.section = section
            self.seconds = seconds
            self.fake = fake
            self.buildStart = buildStart
            self.tension = tension
            self.stopStart = stopStart
            self.stopBeats = stopBeats
        }

        package init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            section = try container.decode(Int.self, forKey: .section)
            seconds = try container.decode(Double.self, forKey: .seconds)
            fake = try container.decode(Float.self, forKey: .fake)
            buildStart = try container.decodeIfPresent(Double.self, forKey: .buildStart)
            tension = try container.decode(Float.self, forKey: .tension)
            stopStart = try container.decodeIfPresent(Double.self, forKey: .stopStart)
            stopBeats = try container.decodeIfPresent(Double.self, forKey: .stopBeats)
            guard section >= 0, seconds.isFinite, seconds >= 0, (0...1).contains(fake),
                (0...1).contains(tension), buildStart.map({ $0 >= 0 && $0 < seconds }) ?? true,
                (stopStart == nil) == (stopBeats == nil),
                stopStart.map({ $0 >= 0 && $0 < seconds }) ?? true,
                stopBeats.map({ $0 > 0 && $0.isFinite }) ?? true
            else { throw invalidMap(decoder, "a drop's reading out of range") }
        }
    }

    /// How near a drop's start a stop must start, and how sure it must be, to be the rest the
    /// drop hits out of.
    static let restReach = 4.0
    static let leastRest: Float = 0.5

    /// The stop that starts within `restReach` of a drop's start `seconds` and ends after it,
    /// sure from `leastRest`: the rest the drop hits out of. A drop's boundary can fall before
    /// its rest (ADR 0274), as Chubrub's does, 1.75 s before a 2.5 s rest.
    package func rest(at seconds: Double) -> Moment? { Self.rest(at: seconds, in: moments) }

    static func rest(at seconds: Double, in moments: [Moment]) -> Moment? {
        moments.first { moment in
            moment.kind == .stop && moment.confidence >= Self.leastRest
                && abs(moment.seconds - seconds) <= Self.restReach
                && (moment.endSeconds ?? 0) > seconds
        }
    }
}

/// Reads each drop of a map against what follows and what precedes it (99v-a): a fake, a
/// build, a stop (`DeepMap.DropReading`).
enum DropReader {
    /// The bar from which, to the bar after, what follows a hit must hold up: past the first
    /// bar, which a fake fills too.
    static let heldFromBars = 1.0
    static let heldToBars = 2.0
    /// How far the energy and the low bands, on the level's scale, and the onsets a second
    /// must rise from the build into the hit's first half bar to be read for holding up. A
    /// drop whose energy and low bands don't rise isn't read: a mastered drum and bass track's
    /// build is as loud as its drop, and its onsets alone rise with the roll ending the build,
    /// which a real drop doesn't keep (Chubrub's at 1:11, ADR 0249).
    static let leastRise: Float = 0.06
    static let leastDensityRise: Float = 1
    /// The share of its rise a measure keeps a bar on that reads as holding up, sure of a
    /// fake at the bottom and of a real drop at the top.
    static let held: ClosedRange<Float> = 0.1...0.6
    /// A real drop follows a fake within this many bars, its energy back near the hit's
    /// within `returnShare` of the rise; a fake none follows is less sure, by `unfollowed`.
    static let returnBars = 8.0
    static let returnShare: Float = 0.3
    static let unfollowed: Float = 0.7
    /// A riser, roll or sweep ending within this many bars of the build's end leads into the
    /// drop, and one ending within as many of the start of one that does leads on into it.
    static let tensionReachBars = 2.0
    /// The furthest back a build is read, in bars.
    static let buildBars = 16.0
    /// Each kind's share of the tension, at its least sure and its most.
    static let tensionShare: ClosedRange<Float> = 0.4...0.8
    /// The tension of the map's build part before a drop with none of those.
    static let buildPart: Float = 0.35
    /// A stop with no low end: the low bands under the hit's by the rest's fall, from at
    /// least half a beat to at most two bars before the hit, ending within a quarter beat of
    /// it. Longer is a build without its bass, not a stop.
    static let leastStopBeats = 0.5
    static let longestStopBars = 2.0

    /// The readings of the drops of `sections` (the map's own) from `frames`, `moments` the
    /// deep map's, on `beat`; none where no beat plays, as there is no drop without a
    /// beat.
    static func read(
        _ frames: MomentFinder.Frames, sections: [SongSection], deep moments: [DeepMap.Moment],
        beat track: TrackBeat
    ) -> [DeepMap.DropReading] {
        guard track.isKnown, frames.count > 0 else { return [] }
        let energy = (0..<frames.count).map { (frames.level[$0] + frames.low[$0]) / 2 }
        var readings: [DeepMap.DropReading] = []
        var lastHit = 0.0
        for (index, section) in sections.enumerated() where section.kind == .drop {
            let start = section.startSeconds
            guard let grid = track.grid(at: start) else { continue }
            let beat = grid.beatSeconds
            let bar = beat * Double(track.bars(at: start)?.beatsPerBar ?? 4)
            let stop =
                DeepMap.rest(at: start, in: moments).map { ($0.seconds, $0.endSeconds!) }
                ?? lowGap(before: start, frames, beat: beat, bar: bar)
            let hit = max(start, stop?.1 ?? start)
            let cut = stop?.0 ?? hit
            let build = build(
                before: cut, from: max(lastHit, cut - buildBars * bar), moments: moments,
                bar: bar,
                part: index > 0 && sections[index - 1].kind == .build
                    ? sections[index - 1].startSeconds : nil)
            readings.append(
                DeepMap.DropReading(
                    section: index, seconds: hit,
                    fake: fake(hit: hit, cut: cut, frames, energy: energy, bar: bar),
                    buildStart: build?.start, tension: build?.tension ?? 0,
                    stopStart: stop?.0, stopBeats: stop.map { (hit - $0.0) / beat }))
            lastHit = hit
        }
        return readings
    }

    /// How sure the drop hitting at `hit`, its build ending at `cut`, is a fake: how little
    /// of their rise from the build's last two bars to the hit's first half bar the energy,
    /// the low bands and the onsets keep from `heldFromBars` to `heldToBars` past it.
    static func fake(
        hit: Double, cut: Double, _ frames: MomentFinder.Frames, energy: [Float], bar: Double
    ) -> Float {
        func range(_ from: Double, _ to: Double) -> Range<Int> {
            let upper = min(frames.count, max(0, frames.frames(to)))
            return min(max(0, frames.frames(from)), upper)..<upper
        }
        let before = range(cut - 2 * bar, cut)
        let head = range(hit, hit + bar / 2)
        let after = range(hit + heldFromBars * bar, hit + heldToBars * bar)
        guard !before.isEmpty, !head.isEmpty, after.count >= frames.frames(bar) / 2 else {
            return 0
        }
        var kept: [Float] = []
        var louder = false
        for (values, least) in [
            (energy, leastRise), (frames.low, leastRise), (frames.onsetRate, leastDensityRise),
        ] {
            let built = DeepMath.mean(values[before])
            let rise = DeepMath.mean(values[head]) - built
            guard rise >= least else { continue }
            kept.append((DeepMath.mean(values[after]) - built) / rise)
            louder = louder || least == leastRise
        }
        guard louder else { return 0 }
        let sure = DeepMath.clamp(
            (held.upperBound - DeepMath.mean(kept)) / (held.upperBound - held.lowerBound))
        guard sure > 0 else { return 0 }
        // The real one after it: the energy back near the hit's within `returnBars`.
        let top = DeepMath.mean(energy[head])
        let rise = top - DeepMath.mean(energy[before])
        let later = range(hit + heldToBars * bar, hit + returnBars * bar)
        let step = max(1, frames.frames(bar / 2))
        let returns = stride(from: later.lowerBound, to: later.upperBound, by: step).contains {
            DeepMath.mean(energy[$0..<min(later.upperBound, $0 + step)])
                >= top - returnShare * max(rise, 0)
        }
        return returns ? sure : sure * unfollowed
    }

    /// The build before a drop whose build ends at `cut`, read no further back than `from`:
    /// the risers, rolls and sweeps that lead into it, its start the earliest, its tension
    /// from each kind's surest; else the map's build part starting at `part`; nil with neither.
    static func build(
        before cut: Double, from floor: Double, moments: [DeepMap.Moment], bar: Double,
        part: Double?
    ) -> (start: Double, tension: Float)? {
        let reach = tensionReachBars * bar
        let tense = moments.filter {
            [.riser, .roll, .filterSweep].contains($0.kind) && $0.seconds < cut
                && ($0.endSeconds ?? $0.seconds) >= floor
        }
        var lead = tense.filter { ($0.endSeconds ?? $0.seconds) >= cut - reach }
        guard var start = lead.map(\.seconds).min() else {
            return part.map { (max($0, floor), buildPart) }.flatMap { $0.0 < cut ? $0 : nil }
        }
        // Those that end near the start of one that leads in lead in too.
        while let earlier = tense.first(where: { moment in
            moment.seconds < start && (moment.endSeconds ?? moment.seconds) >= start - reach
                && !lead.contains(moment)
        }) {
            lead.append(earlier)
            start = min(start, earlier.seconds)
        }
        var calm: Float = 1
        for kind in Set(lead.map(\.kind)) {
            let surest = lead.filter { $0.kind == kind }.map(\.confidence).max()!
            calm *=
                1
                - (tensionShare.lowerBound + (tensionShare.upperBound - tensionShare.lowerBound)
                    * surest)
        }
        return (max(start, floor), 1 - calm)
    }

    /// The stop just before `hit`, near silence or no low end: the low bands under the hit's
    /// first half bar's by the rest's fall throughout, and under the bar's before it by as
    /// much, or the level under that bar's by as much; the longest such, `leastStopBeats` to
    /// `longestStopBars` long, ending within a quarter beat of the hit. Its start and end.
    static func lowGap(
        before hit: Double, _ frames: MomentFinder.Frames, beat: Double, bar: Double
    ) -> (Double, Double)? {
        let at = frames.frames(hit)
        let headEnd = min(frames.count, frames.frames(hit + bar / 2))
        let head = min(at, headEnd)..<headEnd
        guard at > 0, !head.isEmpty else { return nil }
        let fall = MomentFinder.restFallDB / -LiveAnalyzer.floorDB
        let line = DeepMath.mean(frames.low[head]) - fall
        let tolerance = max(1, frames.frames(beat / 4))
        guard
            let end = stride(from: at - 1, through: max(0, at - tolerance), by: -1).first(where: {
                frames.low[$0] < line
            })
        else { return nil }
        let barFrames = frames.frames(bar)
        var found: Int?
        var first = end
        while first > barFrames, end - first < frames.frames(longestStopBars * bar),
            frames.low[first - 1] < line
        {
            first -= 1
            let gap = first...end
            let before = (first - barFrames)..<first
            let quiet = { (values: [Float]) in
                values[gap].max()! < DeepMath.mean(values[before]) - fall
            }
            if Double(gap.count) * frames.frameSeconds >= leastStopBeats * beat,
                quiet(frames.low) || quiet(frames.level)
            {
                found = first
            }
        }
        return found.map { (frames.seconds($0), hit) }
    }
}
