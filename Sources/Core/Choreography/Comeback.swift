import Analysis

/// The music coming back after a breakdown into a part that is no drop (ADR 0527), answered as
/// a smaller drop by the drums' entrance (`DrumEntrance`) and the build. The plan finds each
/// (`SongPlan.comebacks(of:events:fakes:)`). Before it the director's build gathers, dims and
/// slows the flock as it does for a drop, less far; on its beat the body is let out by what it
/// gathered, a light burst comes where the part is intense and has a beat, the field swells,
/// and the look changes over `DrumEntrance.lookBeats`. The larger the rise, the higher the
/// arrival ranks and the longer the breakdown, the larger it is, always under a drop's. It owns
/// its beat: the
/// drums coming in within a bar are part of it, a layer's or the bass's return there isn't
/// answered, and no burst is heard live near it. The drums coming back in full with no breakdown
/// before them, over a part that kept some of them (Glob 4:54, whose kick was there at half
/// time), are answered the same, on the look on screen (`SongPlan.stepUp`). Under Entrance
/// Answer.
struct Comeback: Equatable {
    /// How large it is, in `sizes`.
    var size: Float
    /// Whether a light burst comes with it.
    var bursts: Bool
    /// Whether it plays on the look on screen, whose section's own change comes after it.
    var keepsLook = false

    static let sizes: ClosedRange<Float> = 0.5...0.85
    /// The rise from the breakdown's intensity to the part's, from the finder's least for a
    /// breakdown to a whole one; and the shares of the size the rise, the rank and the
    /// breakdown's length say, in seconds as an absence of the drums is judged.
    static let rises: ClosedRange<Float> = SectionFinder.breakdownUnder...0.6
    static let riseShare: Float = 0.5
    static let rankShare: Float = 0.25
    static let lengthShare: Float = 0.25
    /// What each rank below the first takes from the rank's share.
    static let rankStep: Float = 0.25
    /// The share of what the body gathered that is let out, so a drop as built up to lets out
    /// more.
    static let letOut: Float = 0.85
    /// A whole comeback's burst, a share of a whole drop's: under that of the smallest drop
    /// (`Score.leastSize`) at any size. Not lower: a live burst, which it holds off, was larger.
    static let burst: Float = 0.75
    /// The drums stepping up: the arrival's least rise; how much stronger the drums are over
    /// `stepBars` from its start than over as many before it, as a share of their usual; and the
    /// bars the look on screen is kept for.
    static let stepRise: Float = 0.5
    static let stepDrums: Float = 0.15
    static let stepBars = 4.0
    static let keepBars: Float = 4

    /// The comeback of a part `rise` more intense than the breakdown before it, `seconds` long,
    /// ranked `rank` among the track's arrivals, nil for none, which bursts where `bursts`.
    init(rise: Float, rank: Int?, seconds: Double, bursts: Bool, keepsLook: Bool = false) {
        func share(_ value: Float, _ range: ClosedRange<Float>) -> Float {
            min(max((value - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
        }
        let ranked = rank.map { max(1 - Self.rankStep * Float($0 - 1), 0) } ?? 0
        let whole =
            Self.riseShare * share(rise, Self.rises) + Self.rankShare * ranked
            + Self.lengthShare * share(Float(seconds), DrumEntrance.longSeconds)
        size = Self.sizes.lowerBound + (Self.sizes.upperBound - Self.sizes.lowerBound) * whole
        (self.bursts, self.keepsLook) = (bursts, keepsLook)
    }
}

extension SongPlan {
    /// The comebacks of `map`: each part at least the finder's `breakdownUnder` more intense
    /// than the least of the breakdowns and builds straight before it, where neither a drop in
    /// `events` nor one of the `fakes` opens it; on its first beat, or where a rest before it
    /// ends.
    static func comebacks(
        of map: SongMap, events: [Event], fakes: [Event]
    ) -> [DrumEntrance.Entrance] {
        let sections = map.sections
        // With no steady beat a loud part after a lull is no drop, however small (ADR 0414).
        let hasBeat = map.beat.isKnown
        return sections.indices.compactMap { index in
            let section = sections[index]
            guard [.main, .drop].contains(section.kind),
                !fakes.contains(where: { $0.section == index }),
                !events.contains(where: { $0.section == index && $0.isDrop })
            else { return nil }
            var first = index
            while first > 0, [.breakdown, .build].contains(sections[first - 1].kind) { first -= 1 }
            guard sections[first..<index].contains(where: { $0.kind == .breakdown }) else {
                return hasBeat ? stepUp(into: section, of: map) : nil
            }
            let least = sections[first..<index].map(\.intensity).min() ?? section.intensity
            let rise = section.intensity - least
            guard rise >= SectionFinder.breakdownUnder else { return nil }
            var rank = section.arrivalRank
            if case .arrival(let planned)? = events.first(where: { $0.section == index })?.kind {
                rank = planned
            }
            return DrumEntrance.Entrance(
                seconds: dropSeconds(of: section, map: map), away: 0, awaySeconds: 0,
                comeback: Comeback(
                    rise: rise, rank: rank,
                    seconds: section.startSeconds - sections[first].startSeconds,
                    bursts: hasBeat && section.intensity >= layerBurstIntensity))
        }
    }

    /// The drums back in full at the start of `section` of `map`, which ranks among its arrivals:
    /// nil for a smaller rise, for drums not much stronger than before, or with no reading of them.
    private static func stepUp(into section: SongSection, of map: SongMap)
        -> DrumEntrance.Entrance?
    {
        guard let rank = section.arrivalRank, section.rise >= Comeback.stepRise,
            let drums = map.layers?.drums, let usual = PartReading.usualDrums(in: map)
        else { return nil }
        let span = Comeback.stepBars * map.beat.barSeconds
        func mean(_ range: ClosedRange<Double>) -> Float {
            let seconds = Array(stride(from: range.lowerBound, to: range.upperBound, by: 1))
            return seconds.reduce(0) { $0 + drums.strength(at: $1) } / Float(max(seconds.count, 1))
        }
        let at = section.startSeconds
        guard at >= span, mean(at...at + span) - mean(at - span...at) >= Comeback.stepDrums * usual
        else { return nil }
        return DrumEntrance.Entrance(
            seconds: dropSeconds(of: section, map: map), away: 0, awaySeconds: 0,
            comeback: Comeback(
                rise: section.rise, rank: rank, seconds: span,
                bursts: section.intensity >= layerBurstIntensity, keepsLook: true))
    }

    /// What the drums' answer follows: `comebacks`, each with the drums of `kits` that come in
    /// within a `bar` of it, and the rest of `kits`, in order.
    static func entering(
        _ comebacks: [DrumEntrance.Entrance], kits: [DrumEntrance.Entrance], bar: Double
    ) -> [DrumEntrance.Entrance] {
        func near(_ a: DrumEntrance.Entrance, _ b: DrumEntrance.Entrance) -> Bool {
            abs(a.seconds - b.seconds) <= bar
        }
        let joined = comebacks.map { back in
            var back = back
            if let kit = kits.first(where: { near($0, back) }) {
                (back.away, back.awaySeconds) = (kit.away, kit.awaySeconds)
            }
            return back
        }
        let rest = kits.filter { kit in !comebacks.contains { near($0, kit) } }
        return (joined + rest).sorted { $0.seconds < $1.seconds }
    }
}

extension Director {
    /// Whether the plan's music comes back within `seconds` of `position`, where the comeback
    /// is the answer (`Comeback`); none at Entrance Answer 0.
    func comesBack(within seconds: Double, of position: Double, _ base: TuningValues) -> Bool {
        base.float(.entranceAnswer) > 0
            && plan?.entering.contains {
                $0.comeback != nil && abs($0.seconds - position) <= seconds
            } == true
    }

    /// Whether the map vouches for a live burst at `position` (`SongPlan.allowsLiveBurst`) and
    /// no comeback near it answers that moment.
    func vouches(at position: Double, fast: Float, _ base: TuningValues) -> Bool {
        guard let plan else { return true }
        return plan.allowsLiveBurst(at: position, fast: fast, part: part.share)
            && !comesBack(
                within: plan.seconds(ofBeats: SongPlan.liveBurstBeats), of: position, base)
    }

    /// The light burst of a comeback on `direction`, a drop's at `Comeback.burst`, none on calm
    /// music: it counts as a burst for rule 8, so what else would answer the moment waits.
    mutating func burstBack(_ back: Comeback, _ direction: inout Direction, lever: Float) {
        guard back.bursts, shown.calm < LookDirector.calmLooks else { return }
        let heavy = TrackCharacter.smooth(character.traits.drops, Self.dropHeavy)
        direction.burst = max(
            direction.burst,
            Comeback.burst * back.size * lever * (1 - shown.calm) * (1 + heavy)
                * direction.orchestrated.directorBurst)
        sinceBurst = 0
    }
}
