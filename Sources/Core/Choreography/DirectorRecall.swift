/// The looks a track's sections showed, which a section that returns brings back (99v-a,
/// ADR 0249): each section played into from its look time keeps the look it showed as the
/// next section's look came due, the look it settled on after its bursts, cuts and drifts.
/// A section a seek put the position in keeps none, nor one that ended on a takeover, which
/// belongs to its drop. Kept by the plan's section, across a seek and a plan made again with
/// the deep map, whose sections stay the first part's; a new track starts with none.
struct LookRecall {
    /// A track's position under this on the plan's first step, or a seek's, is its start: the
    /// first section is played from its look time, the track's look.
    static let startSeconds = 1.0

    /// The look each section showed, by its index in the plan.
    private(set) var looks: [Int: Look] = [:]
    /// The section whose look time the position last played through, nil after a seek.
    private var playing: Int?

    /// Follows the plan's step: `due` the section whose look came due, `sought` whether the
    /// position, at `position`, jumped, and `look` the look showing.
    mutating func step(due: Int?, sought: Bool, position: Double?, look: Look) {
        if sought { playing = (position ?? .infinity) < Self.startSeconds ? 0 : nil }
        guard let due else { return }
        if let playing, look.formation != .takeover { looks[playing] = look }
        playing = due
    }
}

extension Director {
    /// Changes the look at section `index`'s look time over `seconds`, and returns whether it
    /// did: to its root's look with one axis moved, where it returns to a section whose look
    /// `recall` kept and the free flock's band still allows that formation; else a section's
    /// new look. A drop's section never comes here: its drop changes the look.
    mutating func changeSectionLook(
        _ index: Int, over seconds: Float, base: TuningValues, hidden: Bool
    ) -> Bool {
        guard let root = plan?.roots[index], let recalled = recall.looks[root],
            looks.band.weight(recalled.formation) > 0
        else { return changeLook(.section, over: seconds, base: base, hidden: hidden) }
        guard changeLook(.recall, over: seconds, base: base, hidden: hidden, recalling: recalled)
        else { return false }
        note("recall: section \(index + 1) returns to section \(root + 1)")
        return true
    }
}
