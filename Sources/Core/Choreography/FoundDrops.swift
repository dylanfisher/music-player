import Analysis

/// The drops the map's sections miss (ADR 0541), read from its intensity as the plan is laid: a
/// short stop with a fast, full return, inside what the map calls one part; and on a track made
/// of swells, each swell's height. A stop's return joins the map's own drops, at most `most` a
/// track and `apartBeats` from another. On a track made of swells the swells are its events, in
/// place of the map's. Values in, values out.
struct FoundDrops {
    /// A rise of the intensity on the track's own scale, whose 0 is the map's, the track's
    /// quietest music, and whose 1 is the loudest twentieth of its frames.
    struct Rise: Equatable {
        /// Where the music left the high before it, where it begins to rise, where it is up,
        /// and the frame of its height.
        var fell: Int
        var start: Int
        var up: Int
        var top: Int
        /// How far it fell before, and rises, and the mean over `heldSeconds` once up.
        var fall: Float
        var rise: Float
        var held: Float
    }

    /// The least turn of the intensity that is one, and the seconds it is averaged over first.
    static let turn: Float = 0.45
    static let leastHigh: Float = 0.5
    static let smoothFrames = 3
    /// The shares of a rise at which it starts and is up.
    static let startShare: Float = 0.15
    static let upShare: Float = 2.0 / 3
    static let heldSeconds = 4.0
    /// A stop: how far the music falls and comes back, how full it then stays, the seconds it is
    /// low, and the longest the return takes.
    static let leastFall: Float = 0.72
    static let leastHeld: Float = 0.75
    static let lowSeconds: ClosedRange<Double> = 0.8...8
    static let returnSeconds = 2.8
    /// How far the level, and the low bands, fall in a real stop, from the least that counts to a
    /// whole one. The intensity mixes in the onsets, so two bars of thinner drums read as silence:
    /// on Roswell Return's C0001 the level fell by 0.06 and the low bands by 0.13, on Stealing Fat
    /// by 0.39 and 0.67.
    static let levelFalls: ClosedRange<Float> = 0.1...0.3
    static let lowFalls: ClosedRange<Float> = 0.22...0.5
    static let most = 3
    static let apartBeats = 64.0
    /// A stop's drop's size, by how far past `leastFall` it falls.
    static let sizes: ClosedRange<Float> = 0.7...0.95
    /// The share of it on a track the map names a drop in, so none is over those.
    static let besideDrops: Float = 0.8
    /// A track made of swells: it is low for most of its length and swells this often. The
    /// least rise that is a swell, the seconds between two, and their sizes, the largest's 1.
    static let swellMedian: Float = 0.4
    static let swellsPerMinute = 2.0
    static let leastSwells = 8
    static let leastSwell: Float = 0.5
    static let swellsApart = 4.0
    static let swellSizes: ClosedRange<Float> = 0.4...0.95
    /// The longest a swell is built up to.
    static let longestSwell = 16.0
    /// The share of the loudest half second near a rise's height that is its arrival.
    static let arrival: Float = 0.9
    /// The frames of half a second, how long before a swell is up its attack may come, and the
    /// least jump of the strength that is one, which must also be this many times the mean one
    /// there, or a smooth rise's steepest half second would be an attack.
    static let half = 5
    static let attackSeconds = 1.5
    static let leastAttack: Float = 0.04
    static let attackOverRise: Float = 2
    /// The least a swell is built up to for, and the time after one before the next is.
    static let leastBuild = 1.5
    static let settleSeconds = 1.0

    let map: SongMap
    /// The intensity on the track's own scale, and the level and the low bands together, which
    /// the map doesn't average.
    private let shape: [Float]
    private let strength: [Float]
    private let level: [Float]
    private let low: [Float]
    let median: Float

    init(map: SongMap) {
        self.map = map
        let frames = (0..<map.frameCount).map { map.frame($0) }
        (level, low) = (frames.map(\.level), frames.map(\.low))
        strength = zip(level, low).map { 0.5 * ($0 + $1) }
        let smooth = centeredMean(frames.map(\.intensity), radius: Self.smoothFrames)
        let high = max(smooth.sorted()[smooth.count * 19 / 20], Self.leastHigh)
        shape = smooth.map { min($0 / high, 1) }
        median = shape.sorted()[shape.count / 2]
    }

    /// Every rise of at least `turn`, in order.
    func rises() -> [Rise] {
        var turns: [(isTop: Bool, frame: Int)] = []
        var (low, high, falling) = (0, 0, false)
        for (frame, value) in shape.enumerated() {
            if value > shape[high] { high = frame }
            if value < shape[low] { low = frame }
            if !falling, shape[high] - value >= Self.turn {
                turns.append((true, high))
                (falling, low) = (true, frame)
            } else if falling || turns.isEmpty, value - shape[low] >= Self.turn {
                turns.append((false, low))
                (falling, high) = (false, frame)
            }
        }
        if !falling, turns.last?.isTop == false { turns.append((true, high)) }
        return turns.indices.dropLast().compactMap { index in
            guard !turns[index].isTop else { return nil }
            let (bottom, top) = (turns[index].frame, turns[index + 1].frame)
            let rise = shape[top] - shape[bottom]
            let before = index > 0 ? turns[index - 1].frame : nil
            let start = (bottom...top).last {
                shape[$0] <= shape[bottom] + Self.startShare * rise
            }!
            let up = (start...top).first { shape[$0] >= shape[bottom] + Self.upShare * rise }!
            let fall = before.map { shape[$0] - shape[bottom] } ?? 0
            let fell =
                before.flatMap { before in
                    (before...bottom).last { shape[$0] >= shape[bottom] + 0.5 * fall }
                } ?? bottom
            let held = shape[up..<min(up + frames(Self.heldSeconds), shape.count)]
            return Rise(
                fell: fell, start: start, up: up, top: top, fall: fall, rise: rise,
                held: held.reduce(0, +) / Float(held.count))
        }
    }

    private func frames(_ seconds: Double) -> Int { Int(seconds * SongMap.framesPerSecond) }
    private func seconds(_ frame: Int) -> Double { Double(frame) / SongMap.framesPerSecond }

    /// Where the music is whole after `rise`, on the nearest beat where one plays: the averaged
    /// intensity is up to a second and a half late.
    func arrival(of rise: Rise) -> Double {
        let last = min(rise.up + frames(2), shape.count - 1)
        let first = max(rise.start - Self.half, 0)
        let loudest = (first...last).map(loudness).max() ?? 0
        let at = (first...last).first { loudness($0) >= Self.arrival * loudest } ?? rise.up
        return map.beat.nearest(to: seconds(at)) ?? seconds(at)
    }

    /// Where the swell `rise` is at its height: on the hardest attack near its top, or for one
    /// with no attack where the averaged intensity is nearly there.
    func height(of rise: Rise) -> Double {
        let first = max(rise.up - frames(Self.attackSeconds), Self.half)
        let last = min(rise.top + 3, shape.count - 1)
        func jump(_ frame: Int) -> Float { loudness(frame) - loudness(frame - Self.half) }
        let near = first...max(first, last)
        let hardest = near.max { jump($0) < jump($1) }!
        let mean = near.reduce(0) { $0 + max(jump($1), 0) } / Float(near.count)
        if jump(hardest) >= max(Self.leastAttack, Self.attackOverRise * mean) {
            return seconds(hardest)
        }
        let full = shape[rise.top] - (1 - Self.arrival) * rise.rise
        return seconds((rise.start...rise.top).first { shape[$0] >= full } ?? rise.top)
    }

    /// The mean strength of the half second from `frame`.
    private func loudness(_ frame: Int) -> Float {
        let window = strength[frame..<min(frame + Self.half, strength.count)]
        return window.reduce(0, +) / Float(window.count)
    }

    /// How real the stop before `rise` is, 0 to 1: how far the level or the low bands fall at their
    /// lowest half second, from the quieter of the seconds before it and those once it is up.
    func stopped(_ rise: Rise) -> Float {
        func fall(_ values: [Float]) -> Float {
            func mean(_ range: Range<Int>) -> Float {
                let kept = range.clamped(to: 0..<values.count)
                return kept.isEmpty ? 0 : kept.reduce(0) { $0 + values[$1] } / Float(kept.count)
            }
            let around = min(
                mean(rise.fell - frames(Self.heldSeconds)..<rise.fell),
                mean(rise.up..<rise.up + frames(Self.heldSeconds)))
            let lowest = (rise.fell...max(rise.fell, rise.up)).map { mean($0..<$0 + Self.half) }
            return around - (lowest.min() ?? around)
        }
        return max(
            TrackCharacter.smooth(fall(level), Self.levelFalls),
            TrackCharacter.smooth(fall(low), Self.lowFalls))
    }

    /// Whether the track is made of `rises`.
    func isSwells(_ rises: [Rise]) -> Bool {
        let swells = rises.filter { $0.rise >= Self.leastSwell }.count
        return median <= Self.swellMedian && swells >= Self.leastSwells
            && Double(swells) >= Self.swellsPerMinute * map.durationSeconds / 60
    }

    /// `events` and `fakes`, the map's, with the drops found among them. On calm music each is a
    /// swell of the field, with no burst (rule 6).
    func joined(
        _ events: [SongPlan.Event], fakes: [SongPlan.Event]
    ) -> (events: [SongPlan.Event], fakes: [SongPlan.Event]) {
        let rises = rises()
        if isSwells(rises) { return (swells(rises), []) }
        let found = stops(rises, beside: events + fakes)
        guard !found.isEmpty else { return (events, fakes) }
        // A found drop stands for the map's arrival at the same moment.
        let kept = events.filter { event in
            event.isDrop || !found.contains { abs($0.seconds - event.seconds) <= Self.swellsApart }
        }
        return ((kept + found).sorted { $0.seconds < $1.seconds }, fakes)
    }

    private func event(
        _ rise: Rise, found: SongPlan.Event.Found, at seconds: Double, rank: Int, size: Float,
        from: Double
    ) -> SongPlan.Event {
        let isCalm = map.character.calm >= LookDirector.calmLooks
        return SongPlan.Event(
            kind: isCalm ? .arrival(rank: rank) : .drop(rank: rank), seconds: seconds,
            section: map.section(at: seconds), size: size,
            buildUp: SongPlan.BuildUp(
                kind: found == .swell ? .build : .rest, seconds: seconds - from),
            takesOver: map.beat.bars(at: seconds).map {
                $0.meterConfidence >= SongPlan.Phrases.leastMeter
            } ?? false, found: found, from: from)
    }

    /// The largest stops with a full return that no drop or fake of `planned` is near.
    private func stops(_ rises: [Rise], beside planned: [SongPlan.Event]) -> [SongPlan.Event] {
        let apart = Self.apartBeats * (map.beat.beatSeconds ?? 0.5)
        let ranks = planned.filter(\.isDrop).count
        var kept: [(rise: Rise, seconds: Double)] = []
        let stops = rises.filter {
            min($0.fall, $0.rise) >= Self.leastFall && $0.held >= Self.leastHeld
                && Self.lowSeconds.contains(seconds($0.start - $0.fell))
                && seconds($0.up - $0.start) <= Self.returnSeconds && stopped($0) > 0
        }.sorted { ($0.fall + $0.rise, $1.start) > ($1.fall + $1.rise, $0.start) }
        for rise in stops where kept.count < Self.most {
            let at = arrival(of: rise)
            let near = planned.filter(\.isDrop).map(\.seconds) + kept.map(\.seconds)
            if !near.contains(where: { abs($0 - at) < apart }) { kept.append((rise, at)) }
        }
        return kept.enumerated().map { index, stop in
            let sure =
                (min(stop.rise.fall, stop.rise.rise) - Self.leastFall) / (1 - Self.leastFall)
                * stopped(stop.rise)
            return event(
                stop.rise, found: .stop, at: stop.seconds, rank: ranks + index + 1,
                size: (Self.sizes.lowerBound
                    + (Self.sizes.upperBound - Self.sizes.lowerBound) * sure)
                    * (ranks > 0 ? Self.besideDrops : 1),
                from: min(seconds(stop.rise.fell), stop.seconds - 0.1))
        }
    }

    /// Each swell of a track made of them, on its height, built up to from where it begins.
    private func swells(_ rises: [Rise]) -> [SongPlan.Event] {
        var kept: [(rise: Rise, seconds: Double)] = []
        for rise in rises where rise.rise >= Self.leastSwell {
            let at = height(of: rise)
            if let last = kept.last, at - last.seconds < Self.swellsApart {
                if rise.rise > last.rise.rise { kept[kept.count - 1] = (rise, at) }
            } else {
                kept.append((rise, at))
            }
        }
        let order = kept.indices.sorted {
            (kept[$0].rise.rise, kept[$1].seconds) > (kept[$1].rise.rise, kept[$0].seconds)
        }
        return kept.indices.map { index in
            let (rise, at) = kept[index]
            let place = order.firstIndex(of: index)!
            let share = (rise.rise - Self.leastSwell) / (1 - Self.leastSwell)
            let before = index > 0 ? kept[index - 1].seconds + Self.settleSeconds : 0
            return event(
                rise, found: .swell, at: at, rank: place + 1,
                size: place == 0
                    ? 1
                    : Self.swellSizes.lowerBound
                        + (Self.swellSizes.upperBound - Self.swellSizes.lowerBound) * share,
                from: max(
                    min(seconds(rise.start), at - Self.leastBuild), at - Self.longestSwell, before))
        }
    }
}

extension SongPlan.Event {
    /// What a drop the map's sections miss was found as (`FoundDrops`).
    enum Found: String, Equatable {
        case stop, swell
    }

    /// How much a found drop counts for where the track's own drops matter less: the map
    /// scored the track with none of them.
    static let foundWeight: Float = 0.7

    /// How far this drop gets a whole drop's burst, on a track whose drops matter by `heavy`.
    func heavy(_ heavy: Float) -> Float { found == nil ? heavy : max(heavy, Self.foundWeight) }

    /// What a drop's own draws are keyed by: its section, or for a found one its time.
    var key: Int { found == nil ? section : 1 << 20 + Int(seconds * 10) }
}

extension FoundDrops {
    /// `events` less the found drops well inside their sections, whose starts they don't answer.
    static func opening(_ events: [SongPlan.Event], in map: SongMap) -> [SongPlan.Event] {
        events.filter {
            $0.found == nil
                || abs($0.seconds - map.sections[$0.section].startSeconds) <= swellsApart
        }
    }
}

extension SongPlan {
    /// How near two plans' times for one found drop are.
    static let sameFound = 2.0

    /// Whether `event` has fired since the last jump, by this plan or the one it follows.
    func hasFired(_ event: Event) -> Bool {
        let start = start(of: event)
        guard event.found != nil else { return firedBefore.contains(start) }
        return firedBefore.contains { abs($0 - start) < Self.sameFound }
    }
}

extension Director {
    /// The song's map for the track now (ADR 0249): from the next step with a position, the
    /// director plans from it. A map with its deep map, after one without, plans again from
    /// where the track has played (`SongPlan.init(map:families:phraseBeats:following:)`), as
    /// does one whose sound layers bring SoundAnalysis's names, which the reading reads. Its
    /// sound layers, where it has them, are answered as `useLayers(_:)` answers them.
    package mutating func useMap(_ map: SongMap) {
        let made = laid(map, following: plan)
        note(SongPlan.news(map, after: plan) + made.summary)
        note("reading: " + made.reading.summary)
        if let plan, let outcomes = SongPlan.summary(made.outcomes(from: plan)) {
            noteScore(outcomes)
        }
        plan = made
        useLayers(map)
    }

    private func laid(_ map: SongMap, following old: SongPlan?) -> SongPlan {
        SongPlan(
            map: map, families: character.families, phraseBeats: tunedPhraseBeats,
            seed: trackSeed, findsDrops: findsDrops, following: old)
    }

    /// Lays the plan again where Missed Drops is switched.
    @inline(never) mutating func findDrops(_ base: TuningValues) {
        guard base.isOn(.missedDrops) != findsDrops else { return }
        findsDrops.toggle()
        guard let plan else { return }
        self.plan = laid(plan.map, following: plan.position == nil ? nil : plan)
    }
}
