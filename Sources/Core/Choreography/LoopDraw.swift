import Analysis

/// A random draw that a loop repeats (plan item 26, ADR 0627): a bar that repeats another takes that
/// bar's draw, so the same place in the loop gets the same answer each round, as far as the loop is
/// strong. Where it is weak each bar draws its own. A draw taken over again may also be freed by how
/// often it has come (`wear`), and what replaces it is what later rounds take, so a figure drawn
/// this way changes by parts. No round, count or order is kept: they are what the draws add up to.
struct LoopDraw {
    /// The strengths (`DeepMap.Loops.strengths`) over which a bar comes to repeat rather than draw. A
    /// song's verse reads about 0.65, the intro of one built on a riff 0.85, loop techno 0.9.
    static let strengths: ClosedRange<Float> = 0.7...0.88

    let loops: DeepMap.Loops
    let seed: UInt32
    /// How far the loops are followed, 0 to 1.
    var share: Float = 1
    /// The bars that bring back one from longer ago than a loop is, and how far they are followed, 0
    /// to 1 (`RiffReturns`): the first bars of a riff that comes back after a break repeat nothing near.
    var returns: RiffReturns?
    var returnShare: Float = 1

    /// How far bar `bar` repeats the one before it, 0 to 1.
    func hold(_ bar: Int) -> Float {
        min(share, 1) * TrackCharacter.smooth(loops.strengths[bar], Self.strengths)
    }

    /// The bar whose draw `slot` takes on bar `bar`: its own, or the one it repeats. `apart` is the
    /// fewest bars between a draw and its return, for an answer that takes longer than the loop is;
    /// `wear` is the share by which each return makes the next less likely.
    func origin(of bar: Int, slot: UInt32, apart: Int = 1, wear: Float = 0) -> Int {
        // The bars this one can come from, found by walking back from it.
        var links: [(bar: Int, near: Int?, far: (bar: Int, hold: Float)?)] = []
        var isDue = [Bool](repeating: false, count: bar + 1)
        isDue[bar] = true
        for round in isDue.indices.reversed() where isDue[round] {
            let near = loops.repeated(round, apart: apart)
            let far = returns?.link(of: round, near: near, apart: apart)
            links.append((round, near, far))
            if let near { isDue[near] = true }
            if let far { isDue[far.bar] = true }
        }
        var found = isDue.indices.map { (origin: $0, returns: Float(0)) }
        for (round, near, far) in links.reversed() {
            func chance(_ earlier: Int, _ hold: Float) -> Float {
                hold * max(1 - wear * found[earlier].returns, 0)
            }
            let back =
                far.map { chance($0.bar, min(share, 1) * min(returnShare, 1) * $0.hold) } ?? 0
            let again = near.map { chance($0, hold(round)) * (1 - back) } ?? 0
            var freed = random(round, slot: slot, salt: 0x26B1_F4EE)
            let drawn = freed.next()
            let from = drawn < again ? near : drawn < again + back ? far?.bar : nil
            found[round] = from.map { (found[$0].origin, found[$0].returns + 1) } ?? (round, 0)
        }
        return found[bar].origin
    }

    /// The draws of `slot` on bar `origin`.
    func random(_ origin: Int, slot: UInt32) -> SeededRandom {
        random(origin, slot: slot, salt: 0x26B0_D4A3)
    }

    private func random(_ bar: Int, slot: UInt32, salt: UInt32) -> SeededRandom {
        let key = UInt32(truncatingIfNeeded: bar) &* 0x9E37_79B9
        return SeededRandom(seed: seed ^ salt ^ key ^ (slot &* 0x85EB_CA6B))
    }
}
