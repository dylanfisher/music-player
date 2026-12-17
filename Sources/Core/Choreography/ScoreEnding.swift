import Analysis

/// How the track ends, as the score lays it (99v0e, ADR 0340): a fade from where the deep map
/// hears it begin, a last chord left to ring, or a cut. The director winds down over a fade or
/// a last chord's ring, to the end.
extension Score {
    enum Ending: Equatable {
        /// The track fades out from `from`.
        case fade(from: Double)
        /// The last chord is struck at `at` and rings to the end.
        case lastChord(at: Double)
        /// The track stops.
        case cut

        /// Where the director begins to wind down, nil for a cut.
        var start: Double? {
            switch self {
            case .fade(let from): from
            case .lastChord(let at): at
            case .cut: nil
            }
        }
    }

    /// How sure the deep map must be of a fade's start or a last chord.
    static let leastEnding: Float = 0.5

    /// The ending of `map`: its last chord, where the deep map is sure of one in the last
    /// section; else the start of its fade; else a fade over its last section where it ends
    /// on an outro quieter than the part before and its last `fadeSeconds` quieter still;
    /// else a cut. A partial map ends where the decode had come to, not where the track does,
    /// so it has no ending (ADR 0427).
    static func ending(of map: SongMap) -> Ending {
        guard !map.partial, let last = map.sections.last else { return .cut }
        let sure = (map.deep?.moments ?? []).filter { moment in
            moment.confidence >= leastEnding && moment.seconds >= last.startSeconds
                && moment.seconds < map.durationSeconds
        }
        if let chord = sure.last(where: { $0.kind == .lastChord }) {
            return .lastChord(at: chord.seconds)
        }
        if let fade = sure.first(where: { $0.kind == .fadeStart }) {
            return .fade(from: fade.seconds)
        }
        let end = map.durationSeconds
        let tail = stride(from: max(end - SongPlan.fadeSeconds, 0), to: end, by: 0.1)
            .map { map.frame(at: $0).intensity }
        let mean = tail.reduce(0, +) / Float(max(tail.count, 1))
        // An outro quieter than the part before it, whose last seconds are quieter still:
        // a fade, not a cut.
        let fades =
            last.kind == .outro
            && mean < SongPlan.fadeShare * (map.sections.dropLast().last?.intensity ?? 0)
        return fades ? .fade(from: last.startSeconds) : .cut
    }
}
