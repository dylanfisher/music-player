import Analysis

/// The large gestures budgeted over the song (99v0e, ADR 0314): the events are ranked by how
/// far the music rises into them and how much they surprise, and the largest gesture goes to
/// the first, the few next to those after it, and the rest are small. Every event still fires
/// (rule 8's cadence stays); only its size is the budget's. A fake drop is no event, so it
/// gets none.
extension Score {
    /// What a rest before an event, or a change of key or tempo where it starts, adds to its
    /// rise in its rank: a moment the music hides or turns into.
    static let restSurprise: Float = 0.25
    static let turnSurprise: Float = 0.25
    /// How sure the deep map must be of a change of key or tempo for it to count.
    static let leastTurn: Float = 0.5
    /// The large gestures, the largest among them, of a track whose kind counts drops as its
    /// events (`TrackReading.Row.events`), or whose reading is the general one; and of one
    /// whose kind doesn't, where a drop the map finds is mostly an entrance.
    static let dropGestures = 3
    static let otherGestures = 1
    /// The size of an event past the budget.
    static let leastSize: Float = 0.35

    /// How far `section`, the event's at `seconds`, rises, with its surprise.
    static func weight(of section: SongSection, at seconds: Double, map: SongMap) -> Float {
        let rest =
            section.preDropRestSeconds != nil || SongPlan.stop(at: seconds, in: map.deep) != nil
        let turn = (map.deep?.moments ?? []).contains { moment in
            [.keyChange, .tempoChange].contains(moment.kind) && moment.confidence >= leastTurn
                && abs(moment.seconds - section.startSeconds) <= SongPlan.snapSeconds
        }
        return section.rise + (rest ? restSurprise : 0) + (turn ? turnSurprise : 0)
    }

    /// `events` sized by the budget of a track of `map` read as `reading`: by weight, then by
    /// the map's rank.
    static func budget(
        _ events: [SongPlan.Event], map: SongMap, reading: TrackReading
    ) -> [SongPlan.Event] {
        let counts = reading.top.map { $0.row.events.contains(.drop) } ?? true
        let large = counts ? dropGestures : otherGestures
        func rank(_ event: SongPlan.Event) -> Int {
            switch event.kind {
            case .drop(let rank), .arrival(let rank): rank
            }
        }
        let weights = events.map { event in
            weight(of: map.sections[event.section], at: event.seconds, map: map)
        }
        let order = events.indices.sorted { a, b in
            weights[a] != weights[b] ? weights[a] > weights[b] : rank(events[a]) < rank(events[b])
        }
        var sized = events
        for (place, index) in order.enumerated() {
            sized[index].size = place == 0 ? 1 : place < large ? SongPlan.lesserSize : leastSize
        }
        return sized
    }
}
