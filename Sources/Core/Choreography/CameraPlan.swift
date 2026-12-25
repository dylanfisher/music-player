import Analysis

/// The camera's score (99v2e, ADR 0343): each section's pattern and the sizes its cuts land on,
/// laid with the score (ADR 0313) before the track plays, from each section's role in the arc.
/// Early sections hold back to a few cuts at the full size; the top section opens to
/// the busiest patterns and the close size; a different family follows it; a breakdown holds;
/// a section that returns brings its first showing's pattern back a size closer, or what the
/// camera's memory draws for it (`CameraMemory`); a long section
/// whose next changes pattern ends on a fill. A fade pulls out to far; after a last chord the
/// camera holds. The cuts read it on a track with a map; without one they draw live.
struct CameraPlan: Equatable {
    struct Section: Equatable {
        /// The pattern its sequences take; nil holds: no sequence starts.
        var pattern: CameraCuts.Pattern?
        /// The sizes its cuts land on.
        var sizes: [CameraShot.Size]
        /// Whether a sequence running in its last phrase takes the fill.
        var fills: Bool
    }

    /// What the cuts read at a moment of the track.
    struct Pick: Equatable {
        /// Nil holds.
        var pattern: CameraCuts.Pattern?
        var sizes: [CameraShot.Size]
        /// The fill marks the change to the next section.
        var fills: Bool
        /// The section, and what it brings back, for the camera's memory; nil with it off.
        var visit: CameraMemory.Visit?
    }

    /// A returning section: what it goes back to and does with it, its first showing's pattern and
    /// sizes, and those it would have as a section of its own.
    struct Return: Equatable {
        var visit: CameraMemory.Visit
        var first: Section
        var fresh: Section

        /// What it plays: a slower one takes the pattern with the fewest cuts.
        func section(closer: Section) -> Section {
            var played = first
            switch visit.recall {
            case .new: played = fresh
            case .nearer: played = closer
            case .slower where first.pattern != nil: played.pattern = .everyFourBeats
            case .same, .mirrored, .slower: break
            }
            played.fills = false
            return played
        }
    }

    let starts: [Double]
    let sections: [Section]
    let ending: Score.Ending
    /// The returns by their section, which the pick reads with the camera's memory on.
    let returns: [Int: Return]

    /// The salt of a section's camera stream, beside its look's (`Score.stream`).
    static let salt: UInt32 = 0x0343_CA3E
    /// The patterns each part of the arc draws among, by its section's stream. The top
    /// section's are the busiest; those after it leave out the top's own. The rise may take
    /// the nudge and flip, three small steps and a jump to the other side on the fourth beat,
    /// which the owner liked (ADR 0466), and round 9's praised moments ran (ADR 0502): it is
    /// in the rise's and the after's twice, once under Praised Leanings off. Only the hard
    /// tier runs sequences, so calm and medium music never show it.
    static let families: [Score.Arc: [CameraCuts.Pattern]] = [
        .opening: [.everyFourBeats],
        .rising: [.everyFourBeats, .jumpEase, .creep, .nudgeAndFlip, .nudgeAndFlip],
        .peak: [.nudgeAndFlip, .stutterSnap, .fill],
        .after: [.jumpEase, .creep, .nudgeAndFlip, .nudgeAndFlip],
        .ending: [.everyFourBeats],
    ]
    /// The sizes held back to before the top section: full and close, which round 9's
    /// praised moments were often at (ADR 0502). Far is no small form on the shapes' looks
    /// but a dim haze (Kaito's stills, 99v2e's fix round), so a held-back section doesn't take
    /// it; from the top section on the cuts take all of `CameraShot.cutSizes`.
    static let heldSizes: [CameraShot.Size] = [.full, .close]
    /// Held back under Praised Leanings off: full alone.
    static let evenHeldSizes: [CameraShot.Size] = [.full]
    /// A section this many bars or longer, on one pattern, ends on a fill where the next
    /// changes pattern.
    static let fillBars = 16.0

    /// The camera's plan of `score`, on beats of `beatSeconds`; each section draws from its
    /// own stream, the score's for the section salted, so a section laid again draws alike.
    /// Without `leanings`, as before Praised Leanings (ADR 0502).
    static func lay(score: Score, beatSeconds: Double, leanings: Bool = true) -> CameraPlan {
        let roles = score.roles
        let peak = roles.firstIndex { $0.arc == .peak }
        var sections: [Section] = []
        var returns: [Int: Return] = [:]
        let remembers = CameraMemory.remembers(score.streams.first ?? 0)
        func laid(_ index: Int) -> Section {
            let role = roles[index]
            var stream = SeededRandom(seed: score.streams[index] ^ salt)
            let held = peak.map { index < $0 } ?? (role.arc == .opening)
            let sizes =
                leanings
                ? (held ? heldSizes : CameraShot.cutSizes)
                : (held ? evenHeldSizes : CameraShot.evenSizes)
            let pattern: CameraCuts.Pattern?
            switch role.part {
            case .breakdown?, .rest?: pattern = nil
            case .build?: pattern = .creep
            default:
                var family = families[role.arc] ?? [.everyFourBeats]
                if !leanings, let extra = family.lastIndex(of: .nudgeAndFlip),
                    extra != family.firstIndex(of: .nudgeAndFlip)
                {
                    family.remove(at: extra)
                }
                if role.arc == .after, let peak, let top = sections[peak].pattern {
                    family.removeAll { $0 == top }
                }
                pattern = family[min(Int(stream.next() * Float(family.count)), family.count - 1)]
            }
            return Section(pattern: pattern, sizes: sizes, fills: false)
        }
        for index in roles.indices {
            guard let root = score.roots[index], root < sections.count else {
                sections.append(laid(index))
                continue
            }
            // A return: its first showing's pattern, a size closer, or with the camera's memory
            // what it draws (`CameraMemory.Recall`).
            var first = sections[root]
            let recall = CameraMemory.recall(score.streams[index], remembers: remembers)
            returns[index] = Return(
                visit: CameraMemory.Visit(section: index, root: root, recall: recall), first: first,
                fresh: laid(index))
            first.sizes = closer(first.sizes)
            first.fills = false
            sections.append(first)
        }
        // A long section ends on a fill where the next changes pattern.
        let bar = Double(Director.barBeats) * beatSeconds
        for index in sections.indices.dropLast() where sections[index].pattern != nil {
            let length = score.starts[index + 1] - score.starts[index]
            sections[index].fills =
                length >= fillBars * bar && sections[index + 1].pattern != sections[index].pattern
        }
        return CameraPlan(
            starts: score.starts, sections: sections, ending: score.ending, returns: returns)
    }

    /// `sizes` each a step closer, the close size kept.
    static func closer(_ sizes: [CameraShot.Size]) -> [CameraShot.Size] {
        var out: [CameraShot.Size] = []
        for size in sizes {
            let next: CameraShot.Size =
                switch size {
                case .far: .full
                case .full, .close: .close
                case .inside: .inside
                }
            if !out.contains(next) { out.append(next) }
        }
        return out
    }

    /// What the cuts read `seconds` into the track, in phrases `phraseSeconds` long; a return is a
    /// size closer, or `remembering`, what it drew.
    func pick(at seconds: Double, phraseSeconds: Double, remembering: Bool = false) -> Pick {
        let index = starts.lastIndex { $0 <= seconds } ?? 0
        let back = remembering ? returns[index] : nil
        let section = back?.section(closer: sections[index]) ?? sections[index]
        let visit =
            remembering ? back?.visit ?? CameraMemory.Visit(section: index, root: nil) : nil
        if case .lastChord(let at) = ending, seconds >= at {
            return Pick(pattern: nil, sizes: section.sizes, fills: false, visit: visit)
        }
        let last = index + 1 < starts.count && starts[index + 1] - seconds <= phraseSeconds
        return Pick(
            pattern: section.pattern, sizes: section.sizes, fills: section.fills && last,
            visit: visit)
    }

    /// How far the camera pulls out to far, 0 to 1, with the wind-down `wind`: over a fade
    /// only.
    func pull(wind: Float) -> Float {
        if case .fade = ending { return min(max(wind, 0), 1) }
        return 0
    }
}
