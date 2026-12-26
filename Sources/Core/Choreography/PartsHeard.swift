import Analysis
import Foundation

/// The parts' claims read from the song's map: how strong each part is over each bar, by the
/// map's layers, courses and sound names, and what it plays there, by the bars' figures and the drum
/// hits (ADR 0632). Below macOS 27 a map has no bass or drums layer: the bass's sure pitches over the
/// low band and the drum hits stand in for them, by `standIn` of their strength.
extension PartClaims {
    /// How far a stand-in for a layer is trusted, the low band's level over which it is a bass's,
    /// the share of a bar's 16ths that a whole one is sure of, and the hits a second of whole drums.
    static let standIn: Float = 0.6
    static let bassy: ClosedRange<Float> = 0.5...0.7
    static let sureShare: Float = 0.5
    static let drummed: Float = 3
    /// The length of a bar where the map has none, and how far apart two of its bars are for there to
    /// be music between them.
    static let unbarredSeconds = 2.0
    static let gapShare = 1.5
    /// The semitones from which a pitch is another; a whole octave is none, since the tracker slips
    /// by one.
    static let newPitch: Float = 1
    /// What a note struck again counts for against one of another pitch, and a drum struck again,
    /// a hat and a drum after another one, which is one of three where a note is one of twelve.
    static let again: Float = 0.3
    static let sameDrum: Float = 0.2
    static let hat: Float = 0.1
    static let otherDrum: Float = 0.5
    /// The turns a second a voice and a line count as taking: both are heard by their moving.
    static let always: Float = 3
    /// The voice's strength over which a line is the voice's own.
    static let sung: ClosedRange<Float> = 0.05...0.4
    static let lags = [1, 2, 4, 8]

    /// The claims in `map`; nil for one not read for what its parts play.
    init?(map: SongMap) {
        guard let deep = map.deep else { return nil }
        self.init(Self.heard(map, deep))
    }

    /// One bar as the map has it: its span, its figure, empty with none, and its drums.
    private struct Played {
        var start: Double
        var end: Double
        var bass: [Float?] = []
        var melody: [Float?] = []
        var struck: [DeepMap.Hits.Drum?]
        var seconds: Float { Float(end - start) }
    }

    private static func heard(_ map: SongMap, _ deep: DeepMap) -> [Heard] {
        let played = spans(deep.loops, durationSeconds: map.durationSeconds).map { span in
            let figure = span.bar.flatMap { bar in deep.figures.map { $0.bars[bar] } }
            return Played(
                start: span.start, end: span.end, bass: figure?.bass ?? [],
                melody: figure?.melody ?? [],
                struck: struck(deep.hits, from: span.start, to: span.end))
        }
        let sections = map.sections.map(\.startSeconds)
        return played.indices.map { index in
            let bar = played[index]
            var heard = Heard(start: bar.start, end: bar.end)
            // The nearest bar to a section's start opens it: the two are found apart.
            let half = (bar.end - bar.start) / 2
            heard.opens =
                index == 0
                || sections.contains { bar.start - half <= $0 && $0 < bar.start + half }
            let voice = layer(map.layers?.voice, bar) ?? named(SoundLabels.voice, in: map, bar)
            heard[.voice] = (voice, always)
            let line = deep.lead.map { LeadPart.counted($0.mean(from: bar.start, to: bar.end)) }
            heard[.line] = ((line ?? 0) * (1 - TrackCharacter.smooth(voice, sung)), always)
            // With no bars there are no figures: the courses' pitches a second say what turns.
            let tune =
                bar.melody.isEmpty
                ? courseTurns(deep.register, semitones: 60, bar) : pitchTurns(bar.melody)
            heard[.piano] = (named(SoundLabels.piano, in: map, bar), tune / bar.seconds)
            let acid = deep.acid?.mean(from: bar.start, to: bar.end) ?? 0
            heard[.synth] = (
                max(acid, named(SoundLabels.synthesizer, in: map, bar)),
                tune / bar.seconds + always * acid
            )
            heard.sure = sure(bar, deep)
            heard[.bass] = (
                layer(map.layers?.bass, bar) ?? standInBass(bar, map, sure: heard.sure),
                bassTurns(bar, deep) / bar.seconds
            )
            let drums = drumTurns(deep.hits, bar)
            heard[.drums] = (
                layer(map.layers?.drums, bar)
                    ?? standIn * min(drums.count / bar.seconds / drummed, 1),
                drums.turns / bar.seconds
            )
            // Each held against the bars before it, the likest of them.
            func likest(_ unlike: (Played) -> Float?) -> Float? {
                lags.compactMap { index >= $0 ? unlike(played[index - $0]) : nil }.min()
            }
            let tuneUnlike = likest { unlike(bar.melody, $0.melody) }
            heard.unlike = Part.allCases.map { part in
                switch part {
                case .bass: likest { unlike(bar.bass, $0.bass) }
                case .drums: likest { unlike(bar.struck, $0.struck) }
                case .voice, .line, .piano, .synth: tuneUnlike
                }
            }
            return heard
        }
    }

    private static func layer(_ layer: SoundLayers.Layer?, _ bar: Played) -> Float? {
        layer.map { mean(bar, $0.strength(at:)) }
    }

    /// The highest mean score of `labels` over `bar`, 0 where the map names no sounds.
    private static func named(_ labels: [String], in map: SongMap, _ bar: Played) -> Float {
        guard let sounds = map.sounds else { return 0 }
        return labels.map { label in mean(bar) { sounds.score(label, at: $0) } }.max() ?? 0
    }

    private static func sure(_ bar: Played, _ deep: DeepMap) -> Float {
        guard !bar.bass.isEmpty else {
            guard let pitch = deep.bassPitch else { return 0 }
            return mean(bar) { pitch.isPresent(at: $0) ? 1 : 0 }
        }
        return Float(bar.bass.filter { $0 != nil }.count) / Float(bar.bass.count)
    }

    private static func standInBass(_ bar: Played, _ map: SongMap, sure: Float) -> Float {
        let low = mean(bar) { map.heard(at: $0).low }
        return standIn * min(sure / sureShare, 1) * TrackCharacter.smooth(low, bassy)
    }

    private static func bassTurns(_ bar: Played, _ deep: DeepMap) -> Float {
        bar.bass.isEmpty
            ? courseTurns(deep.bassPitch, semitones: 12 * HeardBass.octaves, bar)
            : pitchTurns(bar.bass) + again * restarts(bar.bass, struck: bar.struck)
    }

    /// The bars, and spans of about `unbarredSeconds` where there are none, each with its number
    /// in `loops`.
    private static func spans(
        _ loops: DeepMap.Loops?, durationSeconds: Double
    ) -> [(start: Double, end: Double, bar: Int?)] {
        var spans: [(start: Double, end: Double, bar: Int?)] = []
        func fill(to end: Double) {
            let start = spans.last?.end ?? 0
            let count = Int(((end - start) / unbarredSeconds).rounded())
            guard count > 0 else { return }
            let step = (end - start) / Double(count)
            for index in 0..<count {
                let at = start + step * Double(index)
                spans.append((at, at + step, nil))
            }
        }
        if let loops {
            let lengths = zip(loops.starts, loops.starts.dropFirst()).map { $1 - $0 }.sorted()
            let usual = lengths.isEmpty ? unbarredSeconds : lengths[lengths.count / 2]
            for (index, start) in loops.starts.enumerated() {
                fill(to: start)
                let next =
                    index + 1 < loops.starts.count ? loops.starts[index + 1] : loops.endSeconds
                let end = next - start > gapShare * usual ? start + usual : next
                spans.append((start, end, index))
            }
        }
        fill(to: durationSeconds)
        return spans
    }

    /// The mean of `value` over `bar`'s seconds.
    private static func mean(_ bar: Played, _ value: (Double) -> Float) -> Float {
        var (sum, count, at): (Float, Float, Double) = (0, 0, bar.start)
        while at < bar.end || count == 0 {
            sum += value(at)
            count += 1
            at += 1
        }
        return sum / count
    }

    /// Whether two keys are different notes, an octave apart being the same.
    private static func differ(_ one: Float, _ other: Float) -> Bool {
        let apart = abs(one - other).truncatingRemainder(dividingBy: 12)
        return min(apart, 12 - apart) >= newPitch
    }

    /// How many times the pitch turns to another in `steps`.
    private static func pitchTurns(_ steps: [Float?]) -> Float {
        let keys = steps.compactMap { $0 }
        return Float(zip(keys, keys.dropFirst()).filter { differ($0, $1) }.count)
    }

    /// How many times a course of a pitch turns to another in `bar`, its 0 to 1 standing for
    /// `semitones`.
    private static func courseTurns(_ course: Course?, semitones: Float, _ bar: Played) -> Float {
        guard let course else { return 0 }
        return pitchTurns(
            (Int(bar.start)...Int(bar.end)).map { second in
                let at = Double(second)
                return course.isPresent(at: at) ? semitones * course.value(at: at) : nil
            })
    }

    /// How many notes start in a bar's `steps` with no drum in the same 16th or the one before,
    /// whose thump hides the pitch of a note that never stopped.
    private static func restarts(_ steps: [Float?], struck: [DeepMap.Hits.Drum?]) -> Float {
        func hit(_ step: Int) -> Bool { struck[step * struck.count / steps.count] != nil }
        let starts = steps.indices.dropFirst().filter {
            steps[$0] != nil && steps[$0 - 1] == nil && !hit($0) && !hit($0 - 1)
        }
        return Float(starts.count)
    }

    private static let steps = 16

    /// The drum each 16th from `start` to `end` has, its last hit but the hats.
    private static func struck(
        _ hits: DeepMap.Hits?, from start: Double, to end: Double
    ) -> [DeepMap.Hits.Drum?] {
        var struck = [DeepMap.Hits.Drum?](repeating: nil, count: steps)
        for hit in hits?.from(start, to: end) ?? [] where hit.drum != .hat {
            let step = Int((hit.seconds - start) / (end - start) * Double(steps))
            struck[min(step, steps - 1)] = hit.drum
        }
        return struck
    }

    /// How many drums but the hats strike in `bar`, and the turns all of them take.
    private static func drumTurns(
        _ hits: DeepMap.Hits?, _ bar: Played
    ) -> (count: Float, turns: Float) {
        var last: DeepMap.Hits.Drum?
        var (count, turns): (Float, Float) = (0, 0)
        for hit in hits?.from(bar.start, to: bar.end) ?? [] {
            guard hit.drum != .hat else {
                turns += hat
                continue
            }
            count += 1
            turns += last == nil || hit.drum == last ? sameDrum : otherDrum
            last = hit.drum
        }
        return (count, turns)
    }

    /// The share of the 16ths two bars are both sure of in which their pitches differ; nil with
    /// fewer than two.
    private static func unlike(_ bar: [Float?], _ other: [Float?]) -> Float? {
        let both = zip(bar, other).compactMap { one, other in
            one.flatMap { one in other.map { (one, $0) } }
        }
        guard both.count >= 2 else { return nil }
        return Float(both.filter { differ($0, $1) }.count) / Float(both.count)
    }

    /// The share of the 16ths a drum strikes in either bar in which the two differ; nil with none.
    private static func unlike(
        _ bar: [DeepMap.Hits.Drum?], _ other: [DeepMap.Hits.Drum?]
    ) -> Float? {
        let either = zip(bar, other).filter { $0 != nil || $1 != nil }
        guard !either.isEmpty else { return nil }
        return Float(either.filter { $0 != $1 }.count) / Float(either.count)
    }
}
