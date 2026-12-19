/// The director's picks weighed by the looks the owner kept and an agent promoted (item 26
/// slice 4, ADR 0451). At a change of look a promoted look whose reading is near the music's
/// now (`PromotedLook.Reading.near`) makes its formation, then its palette with that
/// formation, then its camera move with it, more likely, by `1 + lift × Kept Looks`; a
/// rejected keep's formation and palette together less likely, by `1 - drop × Kept Looks`.
/// At Kept Looks 0 nothing is near and every weight is the old one, bit for bit (rules 2
/// and 7).
struct KeptPull {
    /// How much more likely Kept Looks at 1 makes a near look's pick.
    static let lift: Float = 4
    /// How much less likely Kept Looks at 1 makes a rejected formation and palette.
    static let drop: Float = 0.5

    var weight: Float = 0
    /// The promoted looks near the reading now.
    var near: [PromotedLook.Read] = []
    /// The rejected keeps' formations and palettes; none at Kept Looks 0.
    var rejected: [(Formation, Palette)] = []

    /// What a formation's weight is multiplied by.
    func formation(_ formation: Formation) -> Float {
        near.contains { $0.look.formation == formation } ? 1 + Self.lift * weight : 1
    }

    /// What a palette's weight is multiplied by, with `formation` the look's.
    func palette(_ palette: Palette, with formation: Formation) -> Float {
        if near.contains(where: { $0.look.formation == formation && $0.look.palette == palette }) {
            return 1 + Self.lift * weight
        }
        if rejected.contains(where: { $0 == formation && $1 == palette }) {
            return 1 - Self.drop * weight
        }
        return 1
    }

    /// What a camera move's weight is multiplied by, with `formation` the look's.
    func camera(_ camera: CameraMove, with formation: Formation) -> Float {
        near.contains { $0.look.formation == formation && $0.look.camera == camera }
            ? 1 + Self.lift * weight : 1
    }

    /// The near promoted look a change picked, its formation and palette both, nil for none.
    func picked(_ formation: Formation, _ palette: Palette) -> PromotedLook.Read? {
        near.first { $0.look.formation == formation && $0.look.palette == palette }
    }
}

/// The promoted looks' numbers on screen (ADR 0451): a change to a promoted look eases its
/// numbers in as the look eases, and a change away eases them out, from the share each had,
/// so nothing jumps. The shares are of each promoted look by its keep; what is left is the
/// panel's own.
struct KeptMix {
    private(set) var from: [String: Float] = [:]
    private(set) var to: String?
    /// The numbers of each promoted look a share names.
    private(set) var numbers: [String: [Tune: Double]] = [:]

    /// Each promoted look's share `progress` of the way through the change.
    func shares(progress: Float) -> [String: Float] {
        var shares = from.mapValues { $0 * (1 - progress) }
        if let to { shares[to, default: 0] += progress }
        return shares.filter { $0.value > 0 }
    }

    /// A change to `next`, nil for a look not promoted, `progress` through the change before.
    mutating func change(at progress: Float, to next: PromotedLook.Read?) {
        from = shares(progress: progress)
        to = next?.keep
        if let next { numbers[next.keep] = next.numbers }
        numbers = numbers.filter { from[$0.key] != nil || $0.key == to }
    }
}

extension Director {
    /// What the change of look about to be picked reads from the promoted looks (ADR 0451):
    /// those near the music now, at Kept Looks from `base`; none at 0, nor before the camera
    /// has a tier.
    @inline(never) func keptPull(_ base: TuningValues) -> KeptPull {
        let weight = base.float(.keptLooks)
        guard weight > 0, cuts.tier != nil else { return KeptPull() }
        return KeptPull(weight: weight, near: promotedNear(), rejected: PromotedLook.rejected)
    }

    /// The promoted looks whose reading is near the music's now: the camera's tier, the
    /// section's kind (the live one's none, while the map isn't planning) and the intensity;
    /// none before the camera has a tier.
    @inline(never) func promotedNear() -> [PromotedLook.Read] {
        guard let tier = cuts.tier else { return [] }
        let section = (wasPlanning ? plan : nil).flatMap { plan in
            plan.map.sections.indices.contains(plan.section)
                ? plan.map.sections[plan.section].kind : nil
        }
        let energy = intensity.value
        return looks.promoted.filter {
            $0.reading.near(tier: tier, section: section, energy: energy)
        }
    }

    /// `base` with the promoted looks' numbers on screen laid over it (ADR 0451), each gene
    /// moved Kept Looks of the way to theirs by their shares, as the base the director moves
    /// its values around (rule 7). At Kept Looks 0, in the audition, or with no promoted look
    /// on screen, `base` as it is.
    package func keptNumbers(over base: TuningValues) -> TuningValues {
        let weight = Double(base.float(.keptLooks))
        guard weight > 0, !looks.auditioned else { return base }
        let shares = looks.keptShown.shares(progress: looks.progress)
        guard !shares.isEmpty else { return base }
        var values = base
        for tune in Tune.genes where !Tune.lookAxes.contains(tune) {
            let own = base[tune]
            var moved = 0.0
            for (keep, share) in shares {
                moved += Double(share) * (looks.keptShown.numbers[keep]![tune]! - own)
            }
            values[tune] = own + weight * moved
        }
        return values
    }
}
