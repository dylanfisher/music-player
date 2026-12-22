import Foundation

/// Entrance Answer (ADR 0479): the flock answers an instrument coming in (`InstrumentEntrances`).
/// For `leadBars`, or to its exit if sooner, the new instrument takes the lead: the base hue
/// leans toward a hue of its family's, drawn from the track's seed, and the answer the
/// director gives a lead's notes (the piano's glints, the melody's path) is lifted, or for the
/// hats their sparkle and for the kick its wave (ADR 0504); strings
/// and pads ease in over `broadEaseBars` and loosen and light the body a little instead. Its
/// bar raises the director's swell, the one an arrival takes, by `SongPlan.lesserSize` times
/// its size. A crowd or applause loosens and lightens the whole body a little for its
/// length. Each eases out over `outBars`. Forces and light only, no camera move, never the
/// flock moved as one (rule 17). A position that jumped fires nothing. At Entrance Answer 0
/// nothing changes. Values in, values out.
struct EntranceAnswer {
    typealias Family = InstrumentEntrances.Family

    /// The bars an entrance leads for.
    static let leadBars = 8.0
    /// The bars a lead eases in over, on its notes and broad, and out over.
    static let noteEaseBars: Float = 0.25
    static let broadEaseBars: Float = 2
    static let outBars: Float = 1
    /// At a whole lead: the share of the way the hue leans, and how far its notes' light and
    /// the melody's path are lifted.
    static let hueLean: Float = 0.6
    static let noteLift: Float = 0.5
    /// At a whole broad lead, and a whole crowd: the spread added and the light lifted.
    static let broadLoosen: Float = 0.06
    static let broadLight: Float = 0.1
    static let crowdLoosen: Float = 0.1
    static let crowdLight: Float = 0.12

    /// The lead's share now, Entrance Answer's, eased; and the crowd's.
    private(set) var share: Float = 0
    private(set) var crowd: Float = 0
    /// The family leading, the last to come in, nil before the first.
    private(set) var family: Family?
    /// The lead's hue as shown, gliding to a new family's at the share's ease.
    private(set) var hue: Float = 0
    /// The position last stepped at, nil before the first or with no map.
    private var last: Double?

    /// `family`'s hue for a track seeded `seed`, 0 up to 1.
    static func hue(of family: Family, seed: UInt32) -> Float {
        let index = UInt32(Family.allCases.firstIndex(of: family)! + 1)
        var random = SeededRandom(seed: seed ^ (index &* 0x9E37_79B9))
        return random.next()
    }

    /// Steps `dt` at the map's `position`, nil with no map, under Entrance Answer `lever`,
    /// on a track seeded `seed`, and returns the entrance crossed this step, if any, to swell.
    mutating func step(
        _ entrances: [InstrumentEntrances.Entrance], at position: Double?, lever: Float,
        seed: UInt32, barSeconds: Float, dt: Float
    ) -> InstrumentEntrances.Entrance? {
        defer { last = position }
        guard lever > 0 || share > 0 || crowd > 0 else { return nil }
        let bar = Double(barSeconds)
        func inside(_ entrance: InstrumentEntrances.Entrance, _ at: Double, lead: Bool) -> Bool {
            let led = lead ? entrance.seconds + Self.leadBars * bar : .infinity
            return entrance.seconds <= at && at < min(entrance.exit ?? .infinity, led)
        }
        let lead = position.flatMap { at in
            entrances.last { $0.family != .crowd && inside($0, at, lead: true) }
        }
        let crowded = position.flatMap { at in
            entrances.last { $0.family == .crowd && inside($0, at, lead: false) }
        }
        if let lead {
            if share == 0 || family == nil { hue = Self.hue(of: lead.family, seed: seed) }
            family = lead.family
        }
        let target: Float = lead == nil ? 0 : lever
        let bars =
            target > share
            ? (family?.isBroad == true ? Self.broadEaseBars : Self.noteEaseBars)
            : Self.outBars
        let ease = SongCues.share(dt, bars * barSeconds)
        share += (target - share) * ease
        if share < 1e-4 && target == 0 { share = 0 }
        if let family {
            hue = KeyHue.glide(hue, toward: Self.hue(of: family, seed: seed), share: ease)
        }
        let crowdTarget: Float = crowded == nil ? 0 : lever
        crowd += (crowdTarget - crowd) * SongCues.share(dt, Self.outBars * barSeconds)
        if crowd < 1e-4 && crowdTarget == 0 { crowd = 0 }
        guard lever > 0, let last, let position, position > last,
            position - last <= SongPlan.jumpSeconds
        else { return nil }
        return entrances.first {
            $0.family != .crowd && $0.seconds > last && $0.seconds <= position
        }
    }

    /// Leans `direction`'s hue, lifts its notes or loosens and lights it by the share, and
    /// the crowd's; sets the marker.
    func apply(to direction: inout Direction) {
        direction.instrumentEntrance = max(share, crowd)
        if share > 0, let family {
            let lean = Self.hueLean * share
            let (from, to) = (2 * Float.pi * direction.baseHue, 2 * Float.pi * hue)
            let mixed =
                atan2(
                    (1 - lean) * sin(from) + lean * sin(to),
                    (1 - lean) * cos(from) + lean * cos(to)) / (2 * .pi)
            direction.baseHue = mixed - mixed.rounded(.down)
            if family.isBroad {
                direction.spread = min(direction.spread + Self.broadLoosen * share, 1)
                direction.light *= 1 + Self.broadLight * share
            } else if family == .hats {
                direction.hatSparkle = min(direction.hatSparkle * (1 + Self.noteLift * share), 1)
            } else if family == .kick {
                direction.kickWave = min(direction.kickWave * (1 + Self.noteLift * share), 1)
            } else {
                let lift = 1 + Self.noteLift * share
                for lane in 0..<4 { direction.glints[4 * lane + 2] *= lift }
                direction.melodyPath.w *= lift
            }
        }
        guard crowd > 0 else { return }
        direction.spread = min(direction.spread + Self.crowdLoosen * crowd, 1)
        direction.light *= 1 + Self.crowdLight * crowd
    }
}

extension Director {
    /// Answers the plan's instruments coming in at the map's `position` (`EntranceAnswer`):
    /// an entrance raises the arrival's swell by its size.
    mutating func stepEntrances(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let lever = answerBudget.lever(.entrance, .entranceAnswer, base)
        let entered = entranceAnswer.step(
            plan?.entrances ?? [], at: position, lever: lever, seed: trackSeed,
            barSeconds: Float(Director.barBeats) * clock.beatSeconds, dt: dt)
        if let entered {
            swellAim = max(
                swellAim, lever * entered.size * SongPlan.lesserSize * base.float(.arrivalSwell))
            note("entrance: \(entered.description)")
        }
        entranceAnswer.apply(to: &direction)
    }
}
