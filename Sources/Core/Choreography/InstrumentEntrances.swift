import Analysis
import Foundation

/// Instruments coming in and going out (ADR 0479, plan item 32), read from the labels
/// SoundAnalysis scores each second (`SoundNames`), which were only summed into a track's kind.
/// For each family of melodic labels, its score each second, the most of its labels, smoothed
/// over `smoothSeconds` each side; it comes in where that passes `onScore` and holds at least
/// `heldBars`, gaps under `heldBars` joined, and goes out where it falls under `offScore`.
/// Each change is on the bar nearest it. One that stands under `leastStanding` over the
/// track's own level of its family, as an instrument heard all through dips and comes back,
/// is none. The acid line comes in where the map's course of it is first present (ADR 0496),
/// a whole entrance, and the hats where theirs is (ADR 0504), a half one. The kick
/// comes in where it is back from `KickPattern.returnBars` or more out or at half time, a
/// whole one. A lead comes in wherever the map's course of one begins (`LeadEntrance`), as far
/// as it changes what is heard. With no bars each stays at the second it was read at, and a bar
/// is as long as `barSeconds` says. Read when a plan is laid, from the stored map. Values in, values out.
enum InstrumentEntrances {
    enum Family: String, CaseIterable, Equatable {
        case keys, strings, horns, guitars, synth, crowd, acid, hats, kick, lead

        /// The labels it is the most of; none for one read from the map's course of it.
        var labels: [String] {
            switch self {
            case .keys: SoundLabels.keys
            case .strings: SoundLabels.strings
            case .horns: SoundLabels.horns
            case .guitars: SoundLabels.guitars
            case .synth: SoundLabels.synthesizer
            case .crowd: SoundLabels.crowd
            case .acid, .hats, .kick, .lead: []
            }
        }

        /// Whether it answers slowly and broadly, a held sound, rather than on its notes.
        var isBroad: Bool { self == .strings || self == .synth }

        /// Whether a close view suits it: one that plays notes or opens the grain, seen on the
        /// particles; a held sound, a kick or a crowd moves the whole body, seen from further.
        var isClose: Bool {
            switch self {
            case .keys, .horns, .guitars, .acid, .hats, .lead: true
            case .strings, .synth, .kick, .crowd: false
            }
        }
    }

    struct Entrance: Equatable {
        /// The bar's start it comes in on; with no bars, the second it was read at.
        var seconds: Double
        var family: Family
        /// The bar's start it goes out on, or the second, nil if it holds to the track's end.
        var exit: Double?
        /// Its mean score while it is in, 0 to 1.
        var confidence: Float
        /// How far that stands over the track's mean of its family.
        var standing: Float

        /// 0 to 1: whole at a standing of `wholeStanding`.
        var size: Float { min(standing / InstrumentEntrances.wholeStanding, 1) }

        var description: String {
            String(
                format: "%@ comes in at %.1f s, %.2f, %.2f over its level", family.rawValue,
                seconds, confidence, standing)
        }
    }

    /// The score from which a family is in, `SoundLabels.heardScore`, and under which it is
    /// out again, so a score near the line doesn't come and go.
    static let onScore = SoundLabels.heardScore
    static let offScore: Float = 0.2
    /// The seconds each side a second's score is the mean over.
    static let smoothSeconds = 1
    /// The bars a family must hold in, and a gap must last to be an exit.
    static let heldBars = 2.0
    /// The least, and a whole, standing over the track's level.
    static let leastStanding: Float = 0.1
    static let wholeStanding: Float = 0.4
    /// The standing of the hats coming in: half an entrance.
    static let hatStanding: Float = 0.2

    /// A bar's seconds in music with no bars and no tempo.
    static let looseBar = 2.0

    /// A bar's seconds over `map`: its bars' mean, or with none four beats of the tempo it is
    /// surest of, or `looseBar`.
    static func barSeconds(of map: SongMap, bars: [Double]) -> Double {
        if bars.count > 1 { return (bars.last! - bars.first!) / Double(bars.count - 1) }
        let tempo = map.deep?.tempoSpans.max { $0.confidence < $1.confidence }
        return tempo.map { Double(Director.barBeats) * 60 / $0.bpm } ?? looseBar
    }

    /// The entrances of `map`, in order; none named with no names.
    static func entrances(in map: SongMap) -> [Entrance] {
        let bars = SectionTurns.bars(of: map)
        let bar = barSeconds(of: map, bars: bars)
        func nearest(_ seconds: Double) -> Double {
            bars.count > 1 ? bars.min { abs($0 - seconds) < abs($1 - seconds) }! : seconds
        }
        let named =
            map.sounds.map { names in
                Family.allCases.filter { !$0.labels.isEmpty }.flatMap { family in
                    runs(of: smoothed(family, names), bar: bar).map { run in
                        Entrance(
                            seconds: nearest(Double(run.start)), family: family,
                            exit: run.end < names.seconds ? nearest(Double(run.end)) : nil,
                            confidence: run.mean, standing: run.mean - run.level)
                    }
                }
            } ?? []
        let coursed = [
            (map.deep?.acid, Family.acid, wholeStanding), (map.deep?.hats, .hats, hatStanding),
        ].compactMap { course, family, standing in
            course.flatMap { course in
                course.present.first.map { stretch in
                    Entrance(
                        seconds: nearest(stretch.startSeconds), family: family,
                        exit: stretch.endSeconds < map.durationSeconds
                            ? nearest(stretch.endSeconds) : nil,
                        confidence: course.middle, standing: standing)
                }
            }
        }
        let kicks = KickPattern(map: map).returns.map { seconds in
            Entrance(
                seconds: seconds, family: .kick, exit: nil,
                confidence: map.deep?.kick?.middle ?? 0, standing: wholeStanding)
        }
        let leads = LeadEntrance.found(in: map, bar: bar).map { lead in
            Entrance(
                seconds: nearest(lead.seconds), family: .lead, exit: lead.exit.map(nearest),
                confidence: lead.strength, standing: lead.size * wholeStanding)
        }
        return (named + coursed + kicks + leads)
            .filter { $0.standing >= leastStanding }
            .sorted { $0.seconds < $1.seconds }
    }

    /// `family`'s score each second, the most of its labels, as the mean over `smoothSeconds`
    /// each side.
    static func smoothed(_ family: Family, _ names: SoundNames) -> [Float] {
        let raw = (0..<names.seconds).map { second in
            family.labels.map { names.score($0, at: Double(second)) }.max() ?? 0
        }
        return raw.indices.map { second in
            let around = raw[
                max(second - smoothSeconds, 0)...min(second + smoothSeconds, raw.count - 1)]
            return around.reduce(0, +) / Float(around.count)
        }
    }

    /// The stretches of `scores` that are in: from a second at `onScore` to the first under
    /// `offScore`, joined over gaps shorter than `heldBars`, each held `heldBars`; with their
    /// mean and the mean of the whole.
    static func runs(of scores: [Float], bar: Double)
        -> [(start: Int, end: Int, mean: Float, level: Float)]
    {
        guard !scores.isEmpty else { return [] }
        let held = Int((heldBars * bar).rounded(.up))
        var found: [(start: Int, end: Int)] = []
        var start: Int?
        for (second, score) in scores.enumerated() {
            if let from = start, score < offScore {
                if let last = found.last, from - last.end < held {
                    found[found.count - 1].end = second
                } else {
                    found.append((from, second))
                }
                start = nil
            } else if start == nil, score >= onScore {
                start = second
            }
        }
        if let from = start {
            if let last = found.last, from - last.end < held {
                found[found.count - 1].end = scores.count
            } else {
                found.append((from, scores.count))
            }
        }
        let level = scores.reduce(0, +) / Float(scores.count)
        return found.filter { $0.end - $0.start >= held }.map { run in
            let inside = scores[run.start..<run.end]
            return (run.start, run.end, inside.reduce(0, +) / Float(inside.count), level)
        }
    }

    /// The entrances of `found` the director answers: none within a bar of `answered`, the
    /// seconds a section's start, a layer event or return, a turn or a planned event already
    /// answers, nor within a bar of the track's start.
    static func answered(_ found: [Entrance], near answered: [Double], bar: Double) -> [Entrance] {
        found.filter { entrance in
            entrance.seconds > bar
                && !answered.contains { abs($0 - entrance.seconds) <= bar + 1e-6 }
        }
    }
}
