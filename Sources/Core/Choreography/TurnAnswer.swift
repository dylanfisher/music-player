/// Turn Answer (ADR 0472): the flock answers the plan's turns inside a section
/// (`SectionTurns`). Over a thin-out's length the body loosens a little, the orbs let it drift
/// and its light dims, each a directed value its share scales, eased over `easeBars` in and
/// out: forces and light only, no camera move, never the flock moved as one (rule 17). A
/// fill-in is a small arrival: it raises the director's swell, the one an arrival takes, by
/// `SongPlan.lesserSize` times its size, on its bar. A position that jumped fires nothing. At
/// Turn Answer 0 nothing changes. Values in, values out.
struct TurnAnswer {
    /// At a whole thin-out: the spread added, the share of the orbs' pull let go and of the
    /// light dimmed.
    static let loosen: Float = 0.15
    static let slacken: Float = 0.3
    static let dim: Float = 0.2
    /// The bars a thin-out's answer eases in and out over.
    static let easeBars: Float = 0.5

    /// The thin-out's answer now, Turn Answer times its size, eased.
    private(set) var share: Float = 0
    /// The position last stepped at, nil before the first or with no map.
    private var last: Double?

    /// Steps `dt` at the map's `position`, nil with no map, under Turn Answer `lever`, and
    /// returns the fill-in crossed this step, if any, to answer.
    mutating func step(
        _ turns: [SectionTurns.Turn], at position: Double?, lever: Float, barSeconds: Float,
        dt: Float
    ) -> SectionTurns.Turn? {
        defer { last = position }
        guard lever > 0 || share > 0 else { return nil }
        let thin = position.flatMap { at in
            turns.last {
                $0.way == .thinsOut && $0.seconds <= at && at < $0.seconds + $0.length
            }
        }
        let target = lever * (thin?.size ?? 0)
        share += (target - share) * SongCues.share(dt, Self.easeBars * barSeconds)
        if share < 1e-4 && target == 0 { share = 0 }
        guard lever > 0, let last, let position, position > last,
            position - last <= SongPlan.jumpSeconds
        else { return nil }
        return turns.first { $0.way == .fillsIn && $0.seconds > last && $0.seconds <= position }
    }

    /// Loosens, slackens and dims `direction` by the share; sets the marker.
    func apply(to direction: inout Direction) {
        direction.sectionTurn = share
        guard share > 0 else { return }
        direction.spread = min(direction.spread + Self.loosen * share, 1)
        direction.orbAttraction *= 1 - Self.slacken * share
        direction.light *= 1 - Self.dim * share
    }
}

extension Director {
    /// Answers the plan's turns inside a section at the map's `position` (`TurnAnswer`): a
    /// fill-in raises the arrival's swell (Calm track's peak swell) by its size.
    mutating func stepTurns(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let lever = answerBudget.lever(.turn, .turnAnswer, base)
        let fill = turnAnswer.step(
            plan?.turns ?? [], at: position, lever: lever,
            barSeconds: Float(Director.barBeats) * clock.beatSeconds, dt: dt)
        if let fill {
            swellAim = max(
                swellAim, lever * fill.size * SongPlan.lesserSize * base.float(.arrivalSwell))
            note("turn: \(fill.description)")
        }
        turnAnswer.apply(to: &direction)
    }
}
