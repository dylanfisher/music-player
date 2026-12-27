/// What the director keeps of following the score (99v0e, ADR 0340): the wind-down as shown,
/// eased, and a seek it has yet to answer with the sought section's look.
struct ScoreFollow {
    /// How far into the ending the picture has wound down, eased over a beat, so a plan made
    /// again with an earlier fade, or a seek into the ending, moves nothing at once.
    var wind = Director.Eased(0)
    /// Seconds since the last seek, while the director waits for the position to settle; nil
    /// with none to answer.
    var sinceSeek: Float?
    /// The count of look changes at that seek: a look that changed since answers it.
    var changesAtSeek = 0
    /// Whether the last step's position was past where a partial map vouches for (ADR 0427):
    /// a plan made again from a longer one joins the music as it first did, not as after a
    /// seek (`SongPlan.rejoin()`).
    var pastCover = false
}

extension Director {
    /// How long the position must stay where a seek put it before the director eases to the
    /// sought section's look: dragging the position re-picks no look a frame.
    static let seekSettleSeconds: Float = 0.5

    /// The wind-down shown this frame, eased over `beat` toward `target`, the plan's.
    @inline(never) mutating func stepWind(_ target: Float, dt: Float, beat: Float) -> Float {
        scoreFollow.wind.target = target
        scoreFollow.wind.step(SongCues.share(dt, beat))
        return scoreFollow.wind.value
    }

    /// After a seek, once the position has settled, changes the look over `seconds` to the
    /// look of the section the position is in, from its own stream, as playing into it would
    /// (`changeSectionLook`), and returns whether it did. Not at the track's start, which has
    /// the track's look, nor in a drop's section, whose look is its drop's; not where a look
    /// has changed since the seek; and it waits while the shape holds the look on screen.
    @inline(never) mutating func followSeek(
        _ planned: SongPlan.Step, position: Double?, over seconds: Float, base: TuningValues,
        dt: Float
    ) -> Bool {
        if planned.sought {
            scoreFollow.sinceSeek = planned.first ? nil : 0
            scoreFollow.changesAtSeek = looks.changes
            return false
        }
        guard let since = scoreFollow.sinceSeek, let position, let plan else { return false }
        scoreFollow.sinceSeek = since + dt
        guard since + dt >= Self.seekSettleSeconds, !holdsLook else { return false }
        scoreFollow.sinceSeek = nil
        let index = plan.sectionIndex(at: position)
        guard looks.changes == scoreFollow.changesAtSeek, position >= LookRecall.startSeconds,
            !plan.opensWithDrop(index)
        else { return false }
        note("seek: the look of section \(index + 1)")
        return changeSectionLook(
            index, over: seconds, base: base, hidden: takenOver, sought: true)
    }
}
