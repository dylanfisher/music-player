import Analysis

/// Each section's role in the score (99v0e, ADR 0313): where it stands in the track's arc, and
/// what the kind of music the track is reads it as, from its row's parts (`TrackReading.Row`).
extension Score {
    /// Where a section stands in the arc: the first, those that rise to the top, the top,
    /// those after it, and a last outro.
    enum Arc: String, Equatable {
        case opening, rising, peak, after, ending
    }

    struct Role: Equatable {
        var arc: Arc
        /// What the track's kind calls the section, nil where its row names none of it or the
        /// reading is the general one.
        var part: TrackReading.Part?

        /// "rising, verse", for the log.
        var description: String {
            ([arc.rawValue] + (part.map { ["\($0)"] } ?? [])).joined(separator: ", ")
        }
    }

    /// The roles of `sections`, whose roots are `roots` and top `top` (the largest event's
    /// section; else the most intense), read as `reading`.
    static func roles(
        of sections: [SongSection], roots: [Int?], top: Int?, reading: TrackReading
    ) -> [Role] {
        let peak =
            top ?? sections.indices.max { sections[$0].intensity < sections[$1].intensity } ?? 0
        // The parts any section may be come last, after those that ask something of it.
        let row = reading.top?.row.parts ?? []
        let general: [TrackReading.Part] = [.verse, .drift, .phrase]
        let parts = row.filter { !general.contains($0) } + row.filter { general.contains($0) }
        // A section whose look another brings back, or that brings one back: a refrain, a head.
        let returned = Set(roots.compactMap { $0 })
        let firstReturn = roots.firstIndex { $0 != nil }
        return sections.indices.map { index in
            let section = sections[index]
            let arc: Arc =
                index == peak
                ? .peak
                : index == sections.count - 1 && section.kind == .outro && index > peak
                    ? .ending
                    : index > peak ? .after : index == 0 ? .opening : .rising
            let recurs = roots[index] != nil || returned.contains(index)
            let louder = index > 0 && section.intensity > sections[index - 1].intensity
            let part = parts.first { part in
                switch part {
                case .build: section.kind == .build
                case .drop: section.kind == .drop
                case .breakdown, .rest: section.kind == .breakdown
                case .refrain: recurs
                case .bridge: !recurs && (firstReturn.map { index > $0 } ?? false)
                case .verse, .drift, .phrase: true
                case .swell: louder
                case .head: index == 0 || recurs
                // Only a head, jazz's, says which sections are solos; a song's solo needs the
                // lead voice (99u2).
                case .solo: row.contains(.head) && index > 0 && !recurs
                }
            }
            return Role(arc: arc, part: part)
        }
    }
}
