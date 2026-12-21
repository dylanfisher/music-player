/// A mingle that stops part way and holds both looks for bars (ADR 0495), then goes on, or
/// first goes back part of the way and holds again. Its share runs over legs of the mingle's
/// progress, each eased in and out, so it never steps; a hold's leg keeps one share, while the
/// forces of both looks run as they do at any share. Drawn for each change from the track's
/// seed and the count of changes, so the draw leaves the director's own draws as they were.
struct MingleHold: Equatable {
    /// One leg: until `until` of the mingle's progress, the share eases from `from` to `to`.
    struct Leg: Equatable {
        var until: Float
        var from: Float
        var to: Float
    }

    /// In order, the last until 1.
    private(set) var legs: [Leg]

    /// The chance a mingle holds at Hold Between Looks 1, on the hardest part that doesn't cut
    /// on phrases and on the softest; none where the track cuts on phrases, whose next cut
    /// would wait for it.
    static let chance: ClosedRange<Float> = 0.15...0.4
    /// The share a hold stops at, and its bars.
    static let shares: ClosedRange<Float> = 0.3...0.7
    static let holdBars: ClosedRange<Float> = 8...32
    /// The chance a held mingle goes back part of the way and holds again before it goes on,
    /// how far back, and that hold's bars.
    static let backChance: Float = 0.35
    static let back: ClosedRange<Float> = 0.15...0.3
    static let backBars: ClosedRange<Float> = 4...16
    private static let salt: UInt32 = 0x0495_401D

    /// The share at `progress` of the mingle, 0 to 1: exactly 0 at 0 and 1 at 1.
    func share(at progress: Float) -> Float {
        var start: Float = 0
        for (index, leg) in legs.enumerated() {
            if progress < leg.until || index == legs.count - 1 {
                let t = min(max((progress - start) / max(leg.until - start, 1e-6), 0), 1)
                return leg.from + (leg.to - leg.from) * t * t * (3 - 2 * t)
            }
            start = leg.until
        }
        return 1
    }

    /// The hold for the change after `change` changes of the track seeded `seed`, at Hold
    /// Between Looks `lever`, in a part `softness` soft (`MingleLength.softness`) that cuts on
    /// phrases past `cuts` 0.5, for a mingle over `seconds` with bars of `bar` seconds; and the
    /// mingle's seconds with it. Nil where it doesn't hold.
    static func drawn(
        lever: Float, softness: Float, cuts: Float, seed: UInt32, change: Int, seconds: Float,
        bar: Float
    ) -> (hold: MingleHold, seconds: Float)? {
        guard lever > 0, cuts <= 0.5, seconds > 0 else { return nil }
        var random = SeededRandom(
            seed: seed ^ salt ^ (UInt32(truncatingIfNeeded: change) &* 0x85EB_CA6B))
        func draw(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + random.next() * (range.upperBound - range.lowerBound)
        }
        let odds = chance.lowerBound + (chance.upperBound - chance.lowerBound) * softness
        guard random.next() < lever * odds else { return nil }
        // Each leg as seconds and the shares it runs between; a move takes its share of the
        // mingle's seconds.
        var legs: [(seconds: Float, from: Float, to: Float)] = []
        var at: Float = 0
        func move(to share: Float) {
            legs.append((abs(share - at) * seconds, at, share))
            at = share
        }
        func hold(_ bars: Float) { legs.append((bars * bar, at, at)) }
        move(to: draw(shares))
        hold(draw(holdBars))
        if random.next() < backChance {
            move(to: max(at - draw(back), 0.1))
            hold(draw(backBars))
        }
        move(to: 1)
        let total = legs.reduce(0) { $0 + $1.seconds }
        var until: Float = 0
        let made = legs.enumerated().map { index, leg in
            until += leg.seconds / total
            return Leg(until: index == legs.count - 1 ? 1 : until, from: leg.from, to: leg.to)
        }
        return (MingleHold(legs: made), total)
    }
}

/// The director's held mingles, apart so its step stays short.
extension Director {
    /// Draws, for the mingle `next` starts now if it starts one, whether it holds between its
    /// looks at Hold Between Looks (ADR 0495), and lengthens it by the hold. Out of
    /// `changeLook`'s frame.
    @inline(never) mutating func holdMingle(_ next: inout LookDirector, base: TuningValues) {
        guard next.mingles, next.progress == 0 else { return }
        let traits = part.mixed(character.traits)
        let drawn = MingleHold.drawn(
            lever: base.float(.mingleHold), softness: MingleLength.softness(traits),
            cuts: TrackCharacter.smooth(traits.hardness, LookDirector.hardCuts), seed: trackSeed,
            change: next.changes, seconds: next.seconds,
            bar: Float(Self.barBeats) * clock.beatSeconds)
        if let drawn { next.holdMingle(drawn.hold, over: drawn.seconds) }
    }
}
