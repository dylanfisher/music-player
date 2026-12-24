import Analysis

/// Swells by degree, on any track (ADR 0560). How much the music round a moment swells, 0 to 1,
/// stands where one answer for the track stood: near 1 each swell is an event, and near 0 only one
/// that is large on the track's own range, builds for a while and stands out from what is round
/// it may be, by a draw. The more often a track rises, the less each rise counts. Values in,
/// values out.
extension FoundDrops {
    /// A swell that may act as a drop.
    struct Swell {
        var seconds: Double
        var from: Double
        /// How far it rises on the scale it was found on.
        var rise: Float
        /// The chance it acts, and how much the music round it swells.
        var likely: Float
        var swelling: Float
    }

    /// The seconds either side a moment's swelling is read over, fading out, and the frames a step
    /// of it is.
    static let roundSeconds = 60.0
    static let roundStep = 5
    /// Music swells where it is mostly low, rises often in a minute, and the level and the low
    /// bands rise with it: half of the first two is the track's own. Spectrums rises four times a
    /// minute at one level throughout, so none of it is swells.
    static let lowShares: ClosedRange<Float> = 0.3...0.44
    static let swellRates: ClosedRange<Float> = 0.9...1.7
    static let swellGains: ClosedRange<Float> = 0.02...0.04
    /// How much the music round it swells before each is an event with no more asked.
    static let everySwell: ClosedRange<Float> = 0.5...1

    /// A lone swell, read from the level and the low bands together: averaged over this many
    /// frames either side, on a scale from the track's quietest twentieth to its loudest, but no
    /// finer than this, with turns of at least this.
    static let loudFrames = 8
    static let leastSpan: Float = 0.12
    static let loudTurn: Float = 0.35
    /// The share of a lone swell at which it is up, and how near a rise of the intensity is the same.
    static let loudUp: Float = 0.85
    static let sameSwell = 5.0
    /// From where to where each thing asked of a lone swell counts: how far it rises on that scale
    /// and as heard, for how long, how far it ends over the seconds before it, how far from the
    /// track's other events it is, and from its end.
    static let bigRises: ClosedRange<Float> = 0.4...0.9
    static let realRises: ClosedRange<Float> = 0.06...0.2
    static let builds: ClosedRange<Float> = 1.5...5
    static let standsOut: ClosedRange<Float> = 0.1...0.6
    static let standsOver = 30.0
    static let rooms: ClosedRange<Float> = 6...18
    static let endings: ClosedRange<Float> = 10...40
    /// The rises a minute at which each counts for half.
    static let oftenRises: Float = 1.5
    /// A lone swell's size, by how likely it was, and how likely one must be to take the picture
    /// over.
    static let loneSizes: ClosedRange<Float> = 0.35...0.7
    static let leastTakeover: Float = 0.8
    /// On a gentle track (`SlowChange.gentle`, from where to where it counts) most swells are of the
    /// field alone: the share that is, of the largest and of the smallest, and the seconds between
    /// two that take the body apart. Untitled60 had one every 23 s; the owner: "this big pull apart
    /// type of effect is happening too often now", "on a slower track like this one".
    static let gentles: ClosedRange<Float> = 0.2...0.8
    static let fieldOnly: ClosedRange<Float> = 0.5...1
    static let gentleApart = 75.0
    /// The seconds one draw covers, so a plan made again draws the same for a swell it moved.
    static let drawSeconds = 4.0
    private static let salt: UInt32 = 0x0560_5E11

    /// The large ones of `rises`, each by its top and how far the level and the low bands rise.
    func gains(of rises: [Rise]) -> [(frame: Int, gain: Float)] {
        rises.filter { $0.rise >= Self.leastSwell }.map { ($0.top, gain($0)) }
    }

    /// How far the level and the low bands together rise over `rise`.
    func gain(_ rise: Rise) -> Float {
        gain(from: rise.start - 2 * Self.half, to: rise.top + 2 * Self.half)
    }

    private func gain(from: Int, to: Int) -> Float {
        let heard = loud[max(from, 0)...min(max(to, 0), loud.count - 1)]
        return heard.max()! - heard.min()!
    }

    /// How much the music round the moment `seconds` swells, 0 to 1, given the track's `swells`,
    /// each of its frame and its gain. It eases from part to part as the seconds round it pass.
    func swelling(at seconds: Double, _ swells: [(frame: Int, gain: Float)]) -> Float {
        guard !swells.isEmpty else { return 0 }
        let (middle, reach) = (frames(seconds), frames(Self.roundSeconds))
        func weight(_ frame: Int) -> Float {
            max(1 - Float(abs(frame - middle)) / Float(reach), 0)
        }
        var (all, low): (Float, Float) = (0, 0)
        let first = max(middle - reach, 0)
        for frame in stride(from: first, to: min(middle + reach, shape.count), by: Self.roundStep) {
            all += weight(frame)
            if shape[frame] <= Self.swellMedian { low += weight(frame) }
        }
        let near = swells.reduce(Float(0)) { $0 + weight($1.frame) }
        guard near > 0, all > 0 else { return 0 }
        // Over the whole reach, even at the track's ends, where two rises are no more often.
        let minutes = Float(Self.roundSeconds / 60)
        let ofTrack = Float(swells.count) / Float(map.durationSeconds / 60)
        let gains = swells.reduce(Float(0)) { $0 + weight($1.frame) * $1.gain } / near
        return TrackCharacter.smooth(0.5 * (low / all + lowShare), Self.lowShares)
            * TrackCharacter.smooth(0.5 * (near / minutes + ofTrack), Self.swellRates)
            * TrackCharacter.smooth(gains, Self.swellGains)
    }

    /// How far the moment `seconds` has room for a lone swell beside `planned`.
    private func room(at seconds: Double, beside planned: [Double]) -> Float {
        let nearest = planned.map { abs($0 - seconds) }.min() ?? .infinity
        return TrackCharacter.smooth(Float(nearest), Self.rooms)
    }

    /// How much a swell at `seconds` counts so near the track's end: whole where the track is
    /// mostly low, whose swells go on to it.
    private func ending(at seconds: Double) -> Float {
        let ends = TrackCharacter.smooth(Float(map.durationSeconds - seconds), Self.endings)
        return ends + (1 - ends) * TrackCharacter.smooth(lowShare, Self.lowShares)
    }

    /// Every swell of the track that may act, beside `planned`, in order.
    func swells(_ rises: [Rise], beside planned: [Double]) -> [Swell] {
        let large = rises.filter { $0.rise >= Self.leastSwell }
        let heard = gains(of: rises)
        func swelling(_ seconds: Double) -> Float { self.swelling(at: seconds, heard) }
        // Rises of the intensity, each a swell where the music round it swells.
        var kept: [(rise: Rise, seconds: Double)] = []
        for rise in large {
            let at = height(of: rise)
            if let last = kept.last, at - last.seconds < Self.swellsApart {
                if rise.rise > last.rise.rise { kept[kept.count - 1] = (rise, at) }
            } else {
                kept.append((rise, at))
            }
        }
        var swells = kept.indices.map { index -> Swell in
            let (rise, at) = kept[index]
            let around = swelling(at)
            let every = TrackCharacter.smooth(around, Self.everySwell)
            let own =
                every == 1
                ? 1
                : TrackCharacter.smooth(gain(rise), Self.realRises) * room(at: at, beside: planned)
            let before = index > 0 ? kept[index - 1].seconds + Self.settleSeconds : 0
            return Swell(
                seconds: at,
                from: max(
                    min(self.seconds(rise.start), at - Self.leastBuild), at - Self.longestSwell,
                    before), rise: rise.rise,
                likely: around * (every + (1 - every) * own) * ending(at: at),
                swelling: around)
        }
        for lone in loneSwells(often: rises.count) {
            func asked(_ seconds: Double) -> Float {
                lone.likely * room(at: seconds, beside: planned) * ending(at: seconds)
            }
            if let same = swells.indices.first(where: {
                abs(swells[$0].seconds - lone.seconds) < Self.sameSwell
            }) {
                swells[same].likely = max(swells[same].likely, asked(swells[same].seconds))
            } else {
                var lone = lone
                (lone.likely, lone.swelling) = (asked(lone.seconds), swelling(lone.seconds))
                swells.append(lone)
            }
        }
        // Never twice for one moment.
        return swells.filter { swell in
            !planned.contains { abs($0 - swell.seconds) < Self.swellsApart }
        }.sorted { $0.seconds < $1.seconds }
    }

    /// The rises of the level and the low bands that build for a while and stand out, each less
    /// likely the more often the track rises, by its loudness or, `often`, its intensity.
    private func loneSwells(often: Int) -> [Swell] {
        let order = loud.sorted()
        let lowest = order[order.count / 20]
        let span = max(order[order.count * 19 / 20] - lowest, Self.leastSpan)
        let scaled = loud.map { min(max(($0 - lowest) / span, 0), 1) }
        let turns = Self.turns(of: scaled, by: Self.loudTurn)
        let count = max(turns.filter { !$0.isTop }.count, often)
        let rate = Float(count) / Float(map.durationSeconds / 60) / Self.oftenRises
        return turns.indices.dropLast().compactMap { index in
            guard !turns[index].isTop else { return nil }
            let (bottom, top) = (turns[index].frame, turns[index + 1].frame)
            let whole = scaled[top] - scaled[bottom]
            let up = (bottom...top).first {
                scaled[$0] >= scaled[bottom] + Self.loudUp * whole
            }!
            let first = max(bottom, up - frames(Self.longestSwell))
            let least = scaled[first...up].min()!
            let rise = scaled[up] - least
            let start = (first...up).last {
                scaled[$0] <= least + Self.startShare * rise
            }!
            let before = scaled[max(up - frames(Self.standsOver), 0)...up]
            let around = before.reduce(0, +) / Float(before.count)
            let at = map.beat.nearest(to: seconds(up)) ?? seconds(up)
            let likely =
                TrackCharacter.smooth(rise, Self.bigRises)
                * TrackCharacter.smooth(gain(from: first, to: up), Self.realRises)
                * TrackCharacter.smooth(Float(seconds(up - start)), Self.builds)
                * TrackCharacter.smooth(scaled[up] - around, Self.standsOut)
                / (1 + rate * rate)
            guard likely > 0 else { return nil }
            return Swell(
                seconds: at, from: min(seconds(start), at - Self.leastBuild), rise: rise,
                likely: likely, swelling: 0)
        }
    }

    /// The `swells` that act on a track of `seed`, as events ranked after `ranks` drops: each by a
    /// draw of its own, none near a likelier one.
    func acting(_ swells: [Swell], after ranks: Int, seed: UInt32) -> [SongPlan.Event] {
        let drawn = swells.filter { swell in
            var random = SeededRandom(
                seed: seed ^ Self.salt
                    ^ (UInt32(Int(swell.seconds / Self.drawSeconds)) &* 0x85EB_CA6B))
            return random.next() < swell.likely
        }
        var acting: [Swell] = []
        for swell in drawn.sorted(by: { ($0.likely, $1.seconds) > ($1.likely, $0.seconds) })
        where !acting.contains(where: {
            abs($0.seconds - swell.seconds)
                < Self.swellsApart + (Double(Self.rooms.upperBound) - Self.swellsApart)
                * Double(1 - swell.swelling)
        }) {
            acting.append(swell)
        }
        acting.sort { $0.seconds < $1.seconds }
        let order = acting.indices.sorted {
            (acting[$0].rise, acting[$1].seconds) > (acting[$1].rise, acting[$0].seconds)
        }
        let bursting = bursting(acting, largest: order, seed: seed)
        let shifts = acting.isEmpty ? [] : PartReading.shifts(in: map)
        let fierce = FierceParts(map: map)
        return acting.indices.map { index in
            let swell = acting[index]
            let place = order.firstIndex(of: index)!
            let share = (swell.rise - Self.leastSwell) / (1 - Self.leastSwell)
            func size(_ sizes: ClosedRange<Float>, _ share: Float) -> Float {
                sizes.lowerBound + (sizes.upperBound - sizes.lowerBound) * min(max(share, 0), 1)
            }
            let isAmong = swell.swelling >= Self.everySwell.lowerBound
            let among = size(Self.swellSizes, share)
            let lone = size(Self.loneSizes, swell.likely)
            var made = event(
                found: .swell, at: swell.seconds, rank: ranks + place + 1,
                size: (isAmong && place == 0
                    ? 1 : swell.swelling == 1 ? among : lone + (among - lone) * swell.swelling)
                    * (ranks > 0 ? Self.besideDrops : 1), from: swell.from)
            made.swelling = swell.swelling
            if !bursting.contains(index) { made.kind = .arrival(rank: ranks + place + 1) }
            guard !isAmong else { return made }
            // One among other music never takes the frame unless it was all but sure, and is no
            // shock in a calm part or one that is quiet at its height (rule 6).
            made.takesOver = made.takesOver && swell.likely >= Self.leastTakeover
            let track = TrackCharacter.Traits(
                hardness: 0, pace: 0, drops: 0, calm: map.character.calm)
            let calm =
                track.shifted(shifts[made.section]).calm
                * (1 - fierce.lift(at: swell.seconds, lever: 1))
            let up = shape[min(frames(swell.seconds) + Self.half, shape.count - 1)]
            if calm >= LookDirector.calmLooks || up < Self.swellMedian {
                made.kind = .arrival(rank: ranks + place + 1)
            }
            return made
        }
    }

    /// Which of `swells`, by their places in `order`, the largest first, take the body apart: all
    /// but on a gentle track, where a few of the larger do, by a draw each, well apart.
    private func bursting(_ swells: [Swell], largest order: [Int], seed: UInt32) -> Set<Int> {
        let character = map.character
        let gentle = TrackCharacter.smooth(
            SlowChange.gentle(
                TrackCharacter.Traits(
                    hardness: character.hardness, pace: character.pace, drops: character.drops,
                    calm: character.calm)), Self.gentles)
        guard gentle > 0 else { return Set(swells.indices) }
        var kept: Set<Int> = []
        for (place, index) in order.enumerated() {
            let at = swells[index].seconds
            var random = SeededRandom(
                seed: seed ^ ~Self.salt
                    ^ (UInt32(Int(at / Self.drawSeconds)) &* 0x9E37_79B9))
            let small = Float(place) / Float(max(order.count - 1, 1))
            let spared =
                gentle
                * (Self.fieldOnly.lowerBound
                    + (Self.fieldOnly.upperBound - Self.fieldOnly.lowerBound) * small)
            guard random.next() >= spared,
                !kept.contains(where: {
                    abs(swells[$0].seconds - at) < Double(gentle) * Self.gentleApart
                })
            else { continue }
            kept.insert(index)
        }
        return kept
    }
}
