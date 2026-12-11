import Foundation

/// Whether one track runs into the next with no break, as a segue or a DJ mix cut into tracks
/// does (ADR 0274), read from the last second of the one and the first of the other: no
/// silence, the level and the bands close, the tempo the same. Where it does, a reader keeps
/// what rule 4 would reset on the change of track (the look, the flock) and treats the join as
/// a section boundary, and keeps the beat clock too where the tempo is the same.
struct TrackJoin: Sendable, Equatable {
    /// How sure it is that the music runs on across the change, 0 to 1.
    var confidence: Float
    /// Both edges keep a beat, at one tempo, so the beat clock runs on.
    var keepsBeatClock: Bool

    /// The most the level may differ at a join, and the bands, as the root mean square of
    /// their differences, on the bands' scale; and how near the tempos are to be the same.
    static let levelReach: Float = 0.2
    static let bandReach: Float = 0.15
    static let sameTempo = 0.03
    /// What an unknown tempo on either side leaves of the confidence.
    static let unknownTempo: Float = 0.7

    /// The join from `from`'s end to `to`'s start; nil when either has no deep map yet.
    static func between(_ from: SongMap, _ to: SongMap) -> TrackJoin? {
        guard let tail = from.deep?.tail, let head = to.deep?.head else { return nil }
        guard !tail.silent, !head.silent else {
            return TrackJoin(confidence: 0, keepsBeatClock: false)
        }
        let level = abs(tail.level - head.level)
        let bands =
            (zip(tail.bands, head.bands).reduce(Float(0)) { $0 + ($1.0 - $1.1) * ($1.0 - $1.1) }
            / Float(tail.bands.count)).squareRoot()
        let endTempo =
            from.deep?.tempoSpans.last.flatMap { span in
                span.endSeconds >= from.durationSeconds - 20 ? span.bpm : nil
            }
            ?? from.beats.flatMap {
                $0.seconds(ofBeat: $0.count - 1) >= from.durationSeconds - 5 ? $0.bpm : nil
            }
        let startTempo =
            to.deep?.tempoSpans.first.flatMap { span in
                span.startSeconds <= 20 ? span.bpm : nil
            } ?? to.beats.flatMap { $0.firstSeconds <= 5 ? $0.bpm : nil }
        var tempo = unknownTempo
        var same = false
        if let endTempo, let startTempo {
            same = abs(endTempo / startTempo - 1) < sameTempo
            tempo = same ? 1 : 0.2
        }
        let levelFit = DeepMath.clamp(1 - level / levelReach)
        let edges = levelFit * DeepMath.clamp(1 - bands / bandReach)
        // A DJ mix cuts where a part comes in, so its edges' bands can differ; its beat runs
        // on in phase across the cut.
        let phase = same ? inPhase(from, to) * levelFit : 0
        let confidence = max(edges, phase) * tempo
        return TrackJoin(confidence: confidence, keepsBeatClock: same && confidence > 0)
    }

    /// How far, in beats, the next track's first beat may fall from where the last track's
    /// beat would put it, for no confidence; and how near the ends the grids must reach.
    static let phaseReach = 0.15
    static let gridReachSeconds = 5.0

    /// How sure it is that `to`'s beat continues `from`'s, as one clock across the cut.
    private static func inPhase(_ from: SongMap, _ to: SongMap) -> Float {
        guard let before = from.beats, let after = to.beats else { return 0 }
        let lastBeat = before.seconds(ofBeat: before.count - 1)
        guard from.durationSeconds - lastBeat <= gridReachSeconds,
            after.firstSeconds <= gridReachSeconds
        else { return 0 }
        let beats = (from.durationSeconds - lastBeat + after.firstSeconds) / before.beatSeconds
        let error = abs(beats - beats.rounded())
        return DeepMath.clamp(Float(1 - error / phaseReach))
    }
}
