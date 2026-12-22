/// The least an ordinary eased camera move lasts (ADR 0446). The owner, on Plastikman's remix
/// of "Alphawave": "often i prefer a bit of a slower camera move (2-10 seconds, rather than
/// 1-2)". A section's gentle turn lasted 0.35 to 0.75 s on music that isn't calm and the
/// return after a run of cuts 0.55 s; a phrase's rotation lasts 8 beats. Camera Pace, a
/// directed value, is the least of them in seconds, up to `most`. The moves the beat times
/// keep their length: a sequence's steps, the riff's turns, an opening's moves, which end by
/// the opening's end, and a build's; so do cuts and a drop's move.
enum CameraPace {
    /// The longest the pace makes a move: the owner's 10 s.
    static let most: Float = 10

    /// `seconds` lengthened to `pace`, up to `most`; at a pace of 0, `seconds` as given.
    static func lengthened(_ seconds: Float, pace: Float) -> Float {
        max(seconds, min(pace, most))
    }

    /// `seconds`, a move's length from `moment`, cut to the last beat before the next drop's
    /// preparation, so the camera is at rest while it gathers; nil where that is under `least`
    /// or the pace, as a move cut shorter would be the quick one the pace is there against;
    /// `shortest` stands in for the pace on a move with a length of its own (`OpeningMoves`).
    /// At a pace of 0 a move keeps its length.
    static func fitted(
        _ seconds: Float, least: Float, shortest: Float? = nil, _ moment: CameraCuts.Moment
    ) -> Float? {
        guard moment.pace > 0, let room = moment.toPreparation, seconds > room else {
            return seconds
        }
        let beat = moment.beatSeconds
        let end = moment.timeToBeat.map { $0 + ((room - $0) / beat).rounded(.down) * beat } ?? room
        // A move that arrives on a beat may be half a beat under the pace.
        return end >= max(least, min(shortest ?? moment.pace, most) - 0.5 * beat) ? end : nil
    }
}
