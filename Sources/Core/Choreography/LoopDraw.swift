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

    /// How far bar `bar` repeats the one before it, 0 to 1.
    func hold(_ bar: Int) -> Float {
        min(share, 1) * TrackCharacter.smooth(loops.strengths[bar], Self.strengths)
    }

    /// The bar whose draw `slot` takes on bar `bar`: its own, or the one it repeats. `apart` is the
    /// fewest bars between a draw and its return, for an answer that takes longer than the loop is;
    /// `wear` is the share by which each return makes the next less likely.
    func origin(of bar: Int, slot: UInt32, apart: Int = 1, wear: Float = 0) -> Int {
        var rounds = [bar]
        while let earlier = loops.repeated(rounds[rounds.count - 1], apart: apart) {
            rounds.append(earlier)
        }
        var (origin, returns) = (rounds[rounds.count - 1], Float(0))
        for round in rounds.dropLast().reversed() {
            var freed = random(round, slot: slot, salt: 0x26B1_F4EE)
            if freed.next() < hold(round) * max(1 - wear * returns, 0) {
                returns += 1
            } else {
                (origin, returns) = (round, 0)
            }
        }
        return origin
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
