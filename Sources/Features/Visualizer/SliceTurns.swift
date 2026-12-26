/// When a big flock's next slice is sorted (`ParticleSort.slices`): one every so many steps, but not
/// while the strikes give a hit, whose frames are the longest already (ADR 0623). The slices put off
/// are sorted once the hit is over, or one by one through it where hits run on and on.
struct SliceTurns {
    /// The slices put off at which one is sorted whatever strikes: a slice then waits two turns.
    static let most = 3
    /// The steps between two slices at the least, so that no step ranks one and moves another.
    static let apart = 2

    /// The slices whose turn has come.
    private(set) var owed = 0
    /// The steps since a turn last came, and since a slice was last taken.
    private var steps = 0
    private var sinceTaken = 0

    /// Whether to sort a slice after this step, one coming due `every` so many, while the strikes
    /// give a hit or not.
    mutating func takes(every: Int, strikes: Bool) -> Bool {
        steps += 1
        sinceTaken += 1
        if steps >= every {
            steps = 0
            owed = min(owed + 1, Self.most)
        }
        guard owed > 0, !strikes || owed == Self.most, sinceTaken >= Self.apart else {
            return false
        }
        owed -= 1
        sinceTaken = 0
        return true
    }
}
