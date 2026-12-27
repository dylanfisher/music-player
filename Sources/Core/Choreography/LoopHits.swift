import Analysis

/// Where in a loop a hit falls (plan item 29 A, ADR 0630): its bar and its place in it. A hit that
/// repeats one of the bar its own repeats (`LoopDraw`) takes what that one drew, so the same sound
/// moves the flock the same way each round, as far as the loop is strong; any other draws anew. The
/// flock it moves is never in the same state, so no two rounds look the same.
struct LoopHit {
    /// The places a bar is cut into, and how much of one before its start belongs to it: a hit is
    /// heard a little after it sounds, seldom before.
    static let places = 16
    static let placeLead = 0.25
    /// Two hits this close, in places, are the same hit of two rounds.
    static let reach = 0.75
    /// How much less likely each return makes the next one, so a long loop's figure changes hit by hit.
    static let wear: Float = 0.004

    let draw: LoopDraw
    let bar: Int
    /// How far into the bar it is, in places.
    let at: Double

    /// The hit at `seconds` in the song; nil outside its bars.
    init?(_ draw: LoopDraw, at seconds: Double) {
        let starts = draw.loops.starts
        guard let near = draw.loops.bar(at: seconds), starts.count > 1 else { return nil }
        let lead = Self.placeLead * Self.length(near, starts) / Double(Self.places)
        guard let bar = draw.loops.bar(at: seconds + lead) else { return nil }
        (self.draw, self.bar) = (draw, bar)
        at = (seconds - starts[bar]) / Self.length(bar, starts) * Double(Self.places)
    }

    private static func length(_ bar: Int, _ starts: [Double]) -> Double {
        let next = min(bar + 1, starts.count - 1)
        return starts[next] - starts[next - 1]
    }

    /// The bar whose draw an answer takes here, each answer's hits freed on their own.
    fileprivate func origin(_ answer: UInt32) -> Int {
        let place = min(max(Int(at + Self.placeLead), 0), Self.places - 1)
        let slot = answer * UInt32(Self.places) + UInt32(place)
        return draw.origin(of: bar, slot: slot, wear: Self.wear)
    }
}

/// What the hits of one answer drew, for the hits that repeat them. Values in, values out.
struct LoopHits<Drawn> {
    /// The hits kept: those of the longest loop, eight bars, and some to spare, or a whole song's where
    /// a riff may come back from any of it (`RiffReturns`).
    private static var most: Int { 96 }
    private static var mostReturning: Int { 4096 }

    /// The answer's own number, from 1, so no two are freed together.
    let answer: UInt32
    private var kept: [(bar: Int, at: Double, drawn: Drawn)] = []

    init(answer: UInt32) { self.answer = answer }

    /// What `hit` takes: what the hit it repeats drew, or else `drawn`, its own from now on. With no
    /// hit, `drawn`.
    mutating func take(_ drawn: Drawn, at hit: LoopHit?) -> Drawn {
        guard let hit else { return drawn }
        let origin = hit.origin(answer)
        let near = kept.indices.filter {
            kept[$0].bar == origin && abs(kept[$0].at - hit.at) < LoopHit.reach
        }
        if let index = near.min(by: { abs(kept[$0].at - hit.at) < abs(kept[$1].at - hit.at) }) {
            kept.append(kept.remove(at: index))
        } else {
            let most = hit.draw.returns == nil ? Self.most : Self.mostReturning
            if kept.count >= most { kept.removeFirst(kept.count - most + 1) }
            kept.append((origin, hit.at, drawn))
        }
        return kept[kept.count - 1].drawn
    }

    /// Forgets them, where what they drew no longer fits.
    mutating func clear() { kept.removeAll() }
}

extension Director {
    /// Where in a loop a hit of this step falls; nil at Loop Hits 0 and where no bars are read.
    func loopHit(_ base: TuningValues) -> LoopHit? {
        let share = base.float(.loopHits)
        guard share > 0, wasPlanning, let plan, let position = plan.position,
            let loops = plan.map.deep?.loops
        else { return nil }
        var draw = LoopDraw(loops: loops, seed: trackSeed, share: share)
        bringBack(&draw, base)
        return LoopHit(draw, at: position)
    }

    /// Lets `draw` take a riff's draws back from longer ago than a loop is, by Riffs Return.
    func bringBack(_ draw: inout LoopDraw, _ base: TuningValues) {
        let share = base.float(.riffReturns)
        (draw.returns, draw.returnShare) = share > 0 ? (plan?.riffReturns, share) : (nil, 0)
    }
}
