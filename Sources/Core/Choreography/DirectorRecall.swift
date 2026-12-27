/// The looks a track's sections opened with, which a section that returns brings back (99v-a,
/// ADR 0249): each section played into keeps the look it showed once its look time's change
/// was made, its first hearing's, which a later pass after a seek back never replaces. The
/// opening look, not the one a section ends on: a drop or a burst within it changes the look,
/// and that look is the drop's. A section a seek put the position in keeps none, nor a drop's
/// section, nor a takeover. Kept by the plan's section, across a seek and a plan made again
/// with the deep map, whose sections stay the first part's; a new track starts with none.
struct LookRecall {
    /// A track's position under this on the plan's first step, or a seek's, is its start: the
    /// first section opens there, on the track's look.
    static let startSeconds = 1.0

    /// The look each section opened with, by its index in the plan.
    private(set) var looks: [Int: Look] = [:]

    /// Keeps `look` as section `index`'s opening look, unless it has one or is a takeover.
    mutating func record(_ look: Look, of index: Int) {
        guard looks[index] == nil, look.formation != .takeover else { return }
        looks[index] = look
    }
}

extension Director {
    /// The stream section `index`'s look is drawn from (99v0e, ADR 0312), as the score laid
    /// it: the track's seed and the section's start alone, so no other draw before it, no seek
    /// and no plan made again changes what it draws.
    func sectionStream(_ index: Int) -> SeededRandom {
        SeededRandom(seed: plan?.score.streams[index] ?? Score.stream(seed: trackSeed, start: 0))
    }

    /// Changes the look at section `index`'s look time over `seconds`, from the section's own
    /// stream, and returns whether it did: to its root's look with one axis moved, where it
    /// returns to a section whose look `recall` kept, the free flock's band still allows that
    /// formation and the track's cast holds it (a cast drawn again since may not); else a
    /// section's new look; a `quick` one keeps the length given. Where the section offers no new
    /// form (`ScenePressures`), which a `quick` one and one `sought` always do, the form stays. A
    /// drop's section never comes here: its drop changes the look.
    mutating func changeSectionLook(
        _ index: Int, over seconds: Float, base: TuningValues, hidden: Bool, quick: Bool = false,
        sought: Bool = false
    ) -> Bool {
        let stream = sectionStream(index)
        let root = plan?.roots[index]
        if !quick, !sought, !hidden, !offersForm(section: index, base) {
            return turnWithin(
                pressures.sections(plan!, seed: trackSeed)[index].turn,
                returning: root.flatMap { recall.looks[$0] }, base: base, hidden: hidden,
                stream: stream)
        }
        guard let root, let recalled = recall.looks[root],
            looks.band.weight(recalled.formation) > 0, castInUse(base)?.holds(recalled) != false
        else {
            return changeLook(
                .section, over: seconds, base: base, hidden: hidden, stream: stream, quick: quick)
        }
        guard
            changeLook(
                .recall, over: seconds, base: base, hidden: hidden, recalling: recalled,
                stream: stream, quick: quick)
        else { return false }
        note("recall: section \(index + 1) returns to section \(root + 1)")
        return true
    }

    /// Keeps the look on screen as the opening look of the section whose look time came due,
    /// `due`, or of the first where the plan's step, `sought`, put the position at the track's
    /// start; never of a drop's section, whose look is its drop's. One the drums coming in will
    /// change instead (`DrumEntrance`) is owed to them, and kept when they do.
    mutating func recordLook(due: Int?, sought: Bool, position: Double?) {
        let opened = sought ? ((position ?? .infinity) < LookRecall.startSeconds ? 0 : nil) : due
        guard let opened, plan?.opensWithDrop(opened) != true else { return }
        if entranceAnswer.kit.holdsLook, !sought {
            entranceAnswer.kit.owed = opened
        } else {
            recall.record(looks.look, of: opened)
        }
    }
}
