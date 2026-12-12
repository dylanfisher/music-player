import Analysis

extension SongPlan {
    /// How sure the deep map must be of a letter heard again for its section to bring back the
    /// look of the letter's first section (99v-a, ADR 0249). A repeat's confidence is how far
    /// its match stands over `StructureFinder`'s threshold, on another scale than a new
    /// letter's margin, which `leastLetter` reads: at `leastLetter` three sections of the
    /// corpus returned.
    static let leastReturn: Float = 0.3
    /// The share of the deep map's sections past which a letter is the track's ground, which
    /// comes back all the time, not a part that returns: Delay Offset reads nearly all A′.
    static let groundShare: Float = 2.0 / 3

    /// Each section's root, the first earlier section of its letter in `deep`, read at `times`,
    /// each section's look time; nil where it returns to none. A section returns where its
    /// letter differs from the section's before, as an A′ straight after A is one part going
    /// on, and where the letter is sure from `leastReturn`, or `sections`' own `returnOf`
    /// names a section of the same letter: the first part's map and the deep map agree. With
    /// no deep map none does: `returnOf` alone stands for nothing.
    static func roots(of sections: [SongSection], at times: [Double], deep: DeepMap?) -> [Int?] {
        guard let deep, !deep.sections.isEmpty else { return sections.map { _ in nil } }
        let letters = times.map { deep.readings[place(of: $0, in: deep)] }
        let counts = Dictionary(deep.readings.map { ($0.letter, 1) }, uniquingKeysWith: +)
        return sections.indices.map { index in
            let reading = letters[index]
            guard index > 0, letters[index - 1].letter != reading.letter,
                Float(counts[reading.letter] ?? 0) <= groundShare * Float(deep.readings.count),
                let root = (0..<index).first(where: { letters[$0].letter == reading.letter })
            else { return nil }
            // `returnOf` names an earlier section, which the map's decoding holds it to; any
            // other is no return here rather than a trap on the render thread.
            let agrees = sections[index].returnOf.map {
                (0..<index).contains($0) && letters[$0].letter == reading.letter
            }
            return reading.letterConfidence >= leastReturn || agrees == true ? root : nil
        }
    }

    /// The deep map's section a plan's section is read in, which `seconds`, its look time,
    /// places it in: the one starting nearest it within `snapSeconds`, as a look time snaps to
    /// a change of letter, else the one it falls in. The deep map's sections are another list
    /// than the plan's, with more boundaries.
    static func place(of seconds: Double, in deep: DeepMap) -> Int {
        let starts = deep.sections.map(\.startSeconds)
        if let near = starts.indices.min(by: {
            abs(starts[$0] - seconds) < abs(starts[$1] - seconds)
        }),
            abs(starts[near] - seconds) <= snapSeconds
        {
            return near
        }
        return starts.lastIndex { $0 <= seconds } ?? 0
    }
}
