import Foundation

/// Entrance Answer (ADR 0479): the flock answers an instrument coming in (`InstrumentEntrances`).
/// For `leadBars`, or to its exit if sooner, the new instrument takes the lead: the base hue
/// leans toward a hue of its family's, drawn from the track's seed, and the answer the
/// director gives a lead's notes (the piano's glints, the melody's path) is lifted, or for the
/// hats their sparkle and for the kick its wave (ADR 0504). Hats also open the flock's grain,
/// each particle standing further from its neighbors, and strings and pads ease in over
/// `broadEaseBars` on a stronger flow that carries the body, loosened a little. Its
/// bar raises the director's swell, the one an arrival takes, by `SongPlan.lesserSize` times
/// its size. A crowd or applause loosens the body and opens its grain for its length. Each
/// eases out over `outBars`. Forces and light only, never the flock moved as one (rule 17), and
/// it starts no camera move: while it leads, the camera's next eased move leans to a view that
/// suits it (`view`). A position that jumped fires nothing. At Entrance Answer 0 nothing
/// changes. Values in, values out.
struct EntranceAnswer {
    typealias Family = InstrumentEntrances.Family

    /// The bars an entrance leads for.
    static let leadBars = 8.0
    /// The bars one that fades leads for at most, by when a twentieth of it is left.
    static let fadedBars = 24.0
    /// The bars a lead eases in over, on its notes and broad, and out over.
    static let noteEaseBars: Float = 0.25
    static let broadEaseBars: Float = 2
    static let outBars: Float = 1
    /// At a whole lead: the share of the way the hue leans, and how far its notes' light and
    /// the melody's path are lifted.
    static let hueLean: Float = 0.6
    static let noteLift: Float = 0.5
    /// At a whole broad lead, and a whole crowd: the spread added and the light lifted; and the
    /// broad lead's gain of the flow's strength.
    static let broadLoosen: Float = 0.06
    static let broadLight: Float = 0.04
    static let broadFlow: Float = 0.35
    static let crowdLoosen: Float = 0.1
    static let crowdLight: Float = 0.04
    /// The bars the view's lean eases in and out over: a move on the entrance's own bar has
    /// none of it yet.
    static let viewBars: Float = 2
    /// The separation's gain at a whole hats' lead or crowd.
    static let grainOpens: Float = 0.4

    /// The drums coming in, a small drop (`DrumEntrance`).
    var kit = DrumEntrance()
    /// A lead coming in, another (`LeadEntrance`).
    var lead = LeadOpening()
    /// The lead's share now, Entrance Answer's, eased; and the crowd's.
    private(set) var share: Float = 0
    private(set) var crowd: Float = 0
    /// The shares of a broad lead and of the hats', each eased, so one lead taking over from
    /// another hands their forces over with no step.
    private(set) var broad: Float = 0
    private(set) var hats: Float = 0
    /// The view the camera's next eased move leans to for the lead, 1 close to -1 far, eased
    /// (`CameraCuts.viewLean`).
    private(set) var view: Float = 0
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
    /// As far as it `fades`, a lead wanes from its first bar on, to nothing by its last, as the
    /// news of any part does (`PartClaims`), in place of a whole one cut off after `leadBars`.
    mutating func step(
        _ entrances: [InstrumentEntrances.Entrance], at position: Double?, lever: Float,
        seed: UInt32, barSeconds: Float, fades: Float = 0, dt: Float
    ) -> InstrumentEntrances.Entrance? {
        defer { last = position }
        guard lever > 0 || max(share, crowd, broad, hats, abs(view)) > 0 else { return nil }
        let bar = Double(barSeconds)
        func inside(_ entrance: InstrumentEntrances.Entrance, _ at: Double, lead: Bool) -> Bool {
            let bars = fades > 0 ? Self.fadedBars : Self.leadBars
            let led = lead ? entrance.seconds + bars * bar : .infinity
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
        let since = lead.flatMap { lead in position.map { Float(($0 - lead.seconds) / bar) } } ?? 0
        let new = 1 + fades * (exp(-since / PartClaims.newBars) - 1)
        let target: Float = lead == nil ? 0 : lever * new
        let bars =
            target > share
            ? (family?.isBroad == true ? Self.broadEaseBars : Self.noteEaseBars)
            : Self.outBars
        let ease = SongCues.share(dt, bars * barSeconds)
        share += (target - share) * ease
        if share < 1e-4 && target == 0 { share = 0 }
        func follow(_ level: inout Float, _ leads: Bool, in bars: Float) {
            let target = leads ? lever * new : 0
            level +=
                (target - level)
                * SongCues.share(dt, (target > level ? bars : Self.outBars) * barSeconds)
            if level < 1e-4 && target == 0 { level = 0 }
        }
        follow(&broad, lead?.family.isBroad == true, in: Self.broadEaseBars)
        follow(&hats, lead?.family == .hats, in: Self.noteEaseBars)
        let suits: Float = lead.map { $0.family.isClose ? lever : -lever } ?? 0
        view += (suits * new - view) * SongCues.share(dt, Self.viewBars * barSeconds)
        if abs(view) < 1e-4 && suits == 0 { view = 0 }
        if let family {
            hue = KeyHue.glide(hue, toward: Self.hue(of: family, seed: seed), share: ease)
        }
        let crowdTarget: Float = crowded == nil ? 0 : lever
        crowd += (crowdTarget - crowd) * SongCues.share(dt, Self.outBars * barSeconds)
        if crowd < 1e-4 && crowdTarget == 0 { crowd = 0 }
        guard lever > 0, let last, let position, position > last,
            position - last <= SongPlan.jumpSeconds
        else { return nil }
        let crossed = entrances.filter {
            $0.family != .crowd && $0.seconds > last && $0.seconds <= position
        }
        return crossed.first { $0.family == .lead } ?? crossed.first
    }

    /// Leans `direction`'s hue and lifts its notes by the share, strengthens its flow by a broad
    /// lead, opens its grain by the hats' or the crowd, the larger, and loosens it; sets the
    /// marker. The hue leans only as far as no part has it by its claim, `hueFree` (`PartLeads`).
    func apply(to direction: inout Direction, hueFree: Float = 1) {
        direction.instrumentEntrance = max(share, crowd)
        if share > 0, let family {
            let lean = Self.hueLean * share * hueFree
            let (from, to) = (2 * Float.pi * direction.baseHue, 2 * Float.pi * hue)
            let mixed =
                atan2(
                    (1 - lean) * sin(from) + lean * sin(to),
                    (1 - lean) * cos(from) + lean * cos(to)) / (2 * .pi)
            direction.baseHue = mixed - mixed.rounded(.down)
            if family == .hats {
                direction.hatSparkle = min(direction.hatSparkle * (1 + Self.noteLift * share), 1)
            } else if family == .kick {
                direction.kickWave = min(direction.kickWave * (1 + Self.noteLift * share), 1)
            } else if !family.isBroad {
                let lift = 1 + Self.noteLift * share
                for lane in 0..<4 { direction.glints[4 * lane + 2] *= lift }
                direction.melodyPath.w *= lift
            }
        }
        if broad > 0 {
            direction.spread = min(direction.spread + Self.broadLoosen * broad, 1)
            direction.light *= 1 + Self.broadLight * broad
            direction.flowStrength = MomentAnswer.scaled(
                direction.flowStrength, 1 + Self.broadFlow * broad, in: .flowStrength)
        }
        let grain = max(hats, crowd)
        if grain > 0 {
            direction.orchestrated[.separation] = MomentAnswer.scaled(
                direction.orchestrated[.separation], 1 + Self.grainOpens * grain,
                in: .separation)
        }
        guard crowd > 0 else { return }
        direction.spread = min(direction.spread + Self.crowdLoosen * crowd, 1)
        direction.light *= 1 + Self.crowdLight * crowd
    }
}

extension Director {
    /// Answers the plan's instruments coming in at the map's `position` (`EntranceAnswer`):
    /// an entrance raises the arrival's swell by its size, and leans the camera's next move.
    mutating func stepEntrances(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let lever = answerBudget.lever(.entrance, .entranceAnswer, base)
        let entered = entranceAnswer.step(
            plan?.entrances ?? [], at: position, lever: lever, seed: trackSeed,
            barSeconds: Float(Director.barBeats) * clock.beatSeconds,
            fades: min(partLeads.lever, 1), dt: dt)
        entranceAnswer.lead.step(dt: dt, beat: clock.beatSeconds)
        if let entered {
            swellAim = max(
                swellAim, lever * entered.size * SongPlan.lesserSize * base.float(.arrivalSwell))
            note("entrance: \(entered.description)")
            if entered.family == .lead { openLead(entered, direction, at: position, base) }
        }
        if entranceAnswer.lead.throwing > 0 {
            direction.letOut(base.float(.buildRelease) * entranceAnswer.lead.throwing)
        }
        entranceAnswer.apply(to: &direction, hueFree: 1 - partLeads.hue)
        cuts.viewLean = entranceAnswer.view
    }
}
