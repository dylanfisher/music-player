import Analysis

/// The drums answered when they sound and not when they are told (plan item 35 B, ADR 0634). The
/// live trackers tell a snare, a hat, a tom and a clap late, since each waits to be told apart; the
/// map (`DeepMap.Hits`) holds when each struck. Where the two agree, a hit of the map stands in the
/// drums' reading at the frame its sound is heard, and the live one that tells the same hit later
/// is taken out, so every answer moves at once and answers once. Values in, values out.
///
/// The song's position runs ahead of the sound, by the device's latency, so how far is never
/// assumed: it is read from the hits heard live, each against the one the map holds there. A kept
/// hit waits as far behind the position as a live one with no wait of its own would come, by which
/// time its sound has been analyzed. While too few agree, as after a seek, on another edit of the
/// file or through a device later than `leads`, the live hits answer. A kick is told at once, and
/// is only read here.
struct HitsOnTime {
    typealias Drum = DeepMap.Hits.Drum

    /// How far the position may lead the sound, in seconds. No wider than the least gap between two
    /// hits of a drum, so a live hit has one kept hit to be.
    static let leads = -0.01...0.08
    /// The lead expected before any is read.
    static let usualLead = 0.02
    /// Two readings of the lead this close agree, besides what a frame's length blurs.
    static let near = 0.012
    /// The last hits compared, how many must agree, and the share of those compared.
    static let compared = 12
    static let least = 5
    static let sureShare = 0.75
    /// The position's reports are each a few milliseconds off, so it is followed over this long; a
    /// gap over `jumpSeconds` is no error of a report.
    static let followSeconds: Float = 4
    static let jumpSeconds = 0.1
    /// A kept hit not answered this soon after its sound is left to the live one.
    static let missedSeconds = 0.03
    /// How long after its sound a hit may still be told: a tom whose peak comes late takes a
    /// quarter of a second.
    static let toldSeconds = 0.4
    /// Sound that stays the same to the bit this long isn't playing: the position runs on for a
    /// moment after a pause.
    static let stillSeconds: Float = 0.03

    /// More than sums of frames lose, so a hit due on this very frame is.
    static let rounding = 1e-4

    /// A kept hit answered: the seconds since its sound, and whether it was told live since.
    private struct Answered {
        var drum: Drum
        var seconds: Double
        var isTold = false
    }

    /// The position followed, and as last given.
    private var followed: Double?
    private var last: Double?
    /// How far each of the last hits put the position ahead of the map's, nil for a live hit the
    /// map lacks or a kept one never told live.
    private var checks: [Double?] = []
    /// How far the position leads the sound; nil while too few hits agree.
    private(set) var lead: Double?
    /// Each drum's last kept hit answered, by the map or live, how late it is told, and whether the
    /// last step held a live one, and it was taken out: a frame with no new samples holds it again.
    private var done = [Double](repeating: -.infinity, count: Drum.allCases.count)
    private var late = [Double](repeating: 0, count: Drum.allCases.count)
    private var held = [Bool](repeating: false, count: Drum.allCases.count)
    private var hushed = [Bool](repeating: false, count: Drum.allCases.count)
    private var answered: [Answered] = []
    /// The map holds no pitch, so a tom takes the step the last one told had.
    private var tomStep: Float = 0
    private var bands = SIMD16<Float>.zero
    private var still: Float = 0
    /// The last step's seconds.
    private var frame = 0.0

    /// Where in the song the sound heard now is; nil while that isn't known.
    var heard: Double? { lead.flatMap { lead in followed.map { $0 - lead + Self.rounding } } }

    /// `live`'s drums as they are to be answered, at the song's `position`, with the map's `hits`,
    /// under Hits on Time `lever`: at 0 the live ones, and between, a share of the wait is left.
    mutating func step(
        _ live: LiveFeatures, hits: DeepMap.Hits?, at position: Double?, sought: Bool,
        lever: Float, dt: Float
    ) -> DrumReading {
        follow(hits == nil ? nil : position, sought: sought, dt: dt)
        still = live.bands == bands ? still + dt : 0
        bands = live.bands
        if dt > 0 { frame = Double(dt) }
        age(by: Double(dt))
        var drums = live.isTapped ? live.drums : .none
        for drum in Drum.allCases { hear(drum, in: &drums, hits) }
        guard lever > 0, let hits, let now = heard, live.isTapped, still <= Self.stillSeconds,
            live.level >= SongCues.silentLevel
        else { return live.isTapped ? drums : live.drums }
        let longest = Double(1 - lever) * (late.max() ?? 0) + Self.missedSeconds
        for hit in hits.from(now - longest, to: now) where hit.drum != .kick && hit.isHeard {
            let index = Int(hit.drum.rawValue)
            let wait = Double(1 - lever) * late[index]
            let since = now - hit.seconds
            guard hit.seconds > done[index], since >= wait, since <= wait + Self.missedSeconds
            else { continue }
            done[index] = hit.seconds
            answered.append(Answered(drum: hit.drum, seconds: since))
            drums.put(hit, tomStep: tomStep)
        }
        return drums
    }

    /// Follows `position`; a seek, a pause and a jump each forget how far it leads.
    private mutating func follow(_ position: Double?, sought: Bool, dt: Float) {
        let isStill = dt > 0 && position == last
        defer { last = position }
        let next = followed.map { $0 + Double(dt) }
        guard let position, let next, !sought, !isStill,
            abs(position - next) <= Self.jumpSeconds
        else {
            forget()
            followed = position
            return
        }
        followed = next + (position - next) * Double(SongCues.share(dt, Self.followSeconds))
    }

    private mutating func forget() {
        (followed, lead) = (nil, nil)
        guard !checks.isEmpty else { return }
        checks.removeAll(keepingCapacity: true)
        for index in done.indices { done[index] = -.infinity }
    }

    /// Ages the answered hits; one never told live counts against the map.
    private mutating func age(by seconds: Double) {
        guard !answered.isEmpty else { return }
        for index in answered.indices { answered[index].seconds += seconds }
        for hit in answered where hit.seconds > Self.toldSeconds && !hit.isTold { check(nil) }
        answered.removeAll { $0.seconds > Self.toldSeconds }
    }

    /// Hears a live hit of `drum`: takes it out of `drums` where the map's answered already, and
    /// reads from it how far the position leads.
    private mutating func hear(
        _ drum: Drum, in drums: inout DrumReading, _ hits: DeepMap.Hits?
    ) {
        let index = Int(drum.rawValue)
        guard let told = drums.late(drum) else {
            held[index] = false
            return
        }
        if !held[index] {
            hushed[index] = false
            late[index] = told
            let reach = Self.near + frame
            let same = answered.firstIndex {
                $0.drum == drum && !$0.isTold && abs($0.seconds - told) <= reach
            }
            if let same {
                answered[same].isTold = true
                hushed[index] = true
            }
            if let hits, let followed { compare(drum, struck: followed - told, hits) }
        }
        held[index] = true
        guard hushed[index] else { return }
        if drum == .tom { tomStep = drums.tomStep }
        drums.drop(drum)
    }

    /// Compares a live hit of `drum`, `struck` by the position, with the map's nearest.
    private mutating func compare(_ drum: Drum, struck: Double, _ hits: DeepMap.Hits) {
        let expected = lead ?? Self.usualLead
        let near = hits.from(struck - Self.leads.upperBound, to: struck - Self.leads.lowerBound)
            .filter { $0.drum == drum }
            .min { abs(struck - $0.seconds - expected) < abs(struck - $1.seconds - expected) }
        if let near { done[Int(drum.rawValue)] = max(done[Int(drum.rawValue)], near.seconds) }
        check(near.map { struck - $0.seconds })
    }

    /// Adds one hit's reading of the lead, and takes the lead from those that agree. A live hit is
    /// told on the first frame after it is known, up to a `frame` late, so the least reading is the
    /// true one and the middle half a frame over it. Where the position wavers the least is too
    /// little; the middle says by how much, and twice that is added, so no answer comes early.
    private mutating func check(_ reading: Double?) {
        if checks.count == Self.compared { checks.removeFirst() }
        checks.append(reading)
        let read = checks.compactMap { $0 }.sorted()
        guard !read.isEmpty else {
            lead = nil
            return
        }
        let middle = read[read.count / 2]
        let agreed = read.filter { abs($0 - middle) <= Self.near + frame / 2 }
        let isSure =
            agreed.count >= Self.least
            && Double(agreed.count) >= Self.sureShare * Double(checks.count)
        let wavers = max(middle - agreed[0] - frame / 2, 0)
        lead = isSure ? agreed[0] + 2 * wavers : nil
    }
}

extension DrumReading {
    /// How late a hit of `drum` heard here is told, in seconds; nil with none.
    func late(_ drum: DeepMap.Hits.Drum) -> Double? {
        let (strength, confidence, late): (Float, Float, Float) =
            switch drum {
            case .kick: (kick, kickConfidence, 0)
            case .snare: (snare, snareConfidence, snareLateSeconds)
            case .tom: (tom, Self.heard, tomLateSeconds)
            case .clap: (clap, Self.heard, clapLateSeconds)
            case .hat: (hat, hatConfidence, hatLateSeconds)
            }
        return strength > 0 && confidence >= Self.heard ? Double(late) : nil
    }

    fileprivate mutating func drop(_ drum: DeepMap.Hits.Drum) {
        switch drum {
        case .kick: (kick, kickConfidence) = (0, 0)
        case .snare: (snare, snareConfidence) = (0, 0)
        case .tom: (tom, tomStep) = (0, 0)
        case .clap: clap = 0
        case .hat: (hat, hatConfidence) = (0, 0)
        }
    }

    /// Puts a kept `hit` here, as told at once.
    fileprivate mutating func put(_ hit: DeepMap.Hits.Hit, tomStep step: Float) {
        switch hit.drum {
        case .kick: break
        case .snare:
            (snare, snareConfidence) = (hit.strength, max(hit.confidence, Self.heard))
            snareLateSeconds = 0
        case .tom: (tom, tomStep, tomLateSeconds) = (hit.strength, step, 0)
        case .clap: (clap, clapLateSeconds) = (hit.strength, 0)
        case .hat: (hat, hatConfidence, hatLateSeconds) = (hit.strength, hit.confidence, 0)
        }
    }
}

extension Director {
    /// `live` with its drums as they sound (`HitsOnTime`), at the map's `position`, nil with none,
    /// first of all that reads them. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func timed(
        _ live: LiveFeatures, at position: Double?, sought: Bool, base: TuningValues, dt: Float
    ) -> LiveFeatures {
        var heard = live
        heard.drums = onTime.step(
            live, hits: base.isOn(.planFromMap) ? plan?.map.deep?.hits : nil, at: position,
            sought: sought, lever: base.float(.hitsOnTime), dt: dt)
        hearFigure(heard, base, dt)
        hearChord(at: position, base)
        return heard
    }
}
