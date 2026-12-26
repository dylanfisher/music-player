/// When a planned event fires (99v-a), apart so the director's step stays short: a drop out of
/// a rest waits for the music to come back, and its section opens for the camera with it.
extension Director {
    /// The planned event that fires this step, of `planned`, with the heard level at `level`
    /// and the map's position at `position`. An event fires when the position reaches it and
    /// the director isn't idle; one reached while idle is skipped, and the log says so. A drop timed from a rest's end waits for the music instead:
    /// the stop's end is snapped up to a quarter beat early, and a rest of 2.7 s or more makes
    /// the director idle, so it would burst into the silence or not at all. Where the level
    /// since the drop was announced fell silent, it fires once the level is over its quietest
    /// by `SongCues.silentLevel`, or a beat past its time, whichever is first; where it never
    /// did, a stop the map reads over a held sound, it fires on time. A seek drops it. A bass
    /// return the position crossed goes to the drums' stage (`noteBassReturn`).
    mutating func due(_ planned: SongPlan.Step, level: Float, at position: Double?)
        -> SongPlan.Event?
    {
        noteBassReturn(planned.bassReturn)
        restLevel = planned.announced != nil ? level : min(restLevel, level)
        if planned.sought { restWait = nil }
        if let fired = planned.fired {
            guard fired.restTimed else {
                guard isIdle else { return sized(fired, at: position) }
                noteScore(SongPlan.describe(fired, .skipped)!)
                return nil
            }
            restWait = fired
        }
        guard let waiting = restWait, let plan else { return nil }
        let heard =
            !isIdle
            && (restLevel >= SongCues.silentLevel || level >= restLevel + SongCues.silentLevel)
        let late = position.map { $0 >= waiting.seconds + plan.seconds(ofBeats: 1) } == true
        guard heard || late else { return nil }
        restWait = nil
        return sized(waiting, at: position)
    }

    /// Writes what became of the plan's events to the log (ADR 0312).
    mutating func noteScore(_ text: String) {
        note("score: " + text)
    }

    /// Whether a section opens for the camera this step, `entered` the section the position
    /// entered and `fired` the event that fires: its start, or for a section whose drop is
    /// timed from a rest's end, the drop, so the camera doesn't move in the silence before it.
    func opens(_ entered: Int?, fired: SongPlan.Event?) -> Bool {
        if fired?.restTimed == true { return true }
        guard let entered else { return false }
        return plan?.events.contains { $0.section == entered && $0.restTimed } != true
    }
}
