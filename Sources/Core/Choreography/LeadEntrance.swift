import Analysis
import Foundation

/// A lead coming in (ADR 0479's amendment). The owner, on Plantasia at 0:58.7: "missed the drop
/// about 10 seconds earlier when the horn-sounding synth comes in", where the level, the bass
/// and the onsets stay flat and only the map's course of a lead (`DeepMap.lead`) begins. Each
/// stretch of that course is one, as large as it changes what is heard: how strongly the line
/// leads, how long none did, and how much new the sound's names hear with it. None of the three
/// makes up for another, so a lead back after a short rest, or one that sounds as the music did,
/// is hardly one.
///
/// The director answers it as a small drop that begins in one place: the light runs out from
/// there and leaves a new color, the picture brightens and turns its hue, the body opens, and
/// where the look has stood long enough it starts to change. The harder the music, the more the
/// body is thrown as well (`BuildRelease`), as the drums' entrance does; soft music has no throw.
/// It gives way beside a burst and in a build. No camera move. Under Entrance Answer; at 0
/// nothing changes. Values in, values out.
struct LeadEntrance: Equatable {
    var seconds: Double
    var exit: Double?
    /// The course's mean over the stretch, 0 to 1.
    var strength: Float
    /// 0 to 1, whole at a clear lead after a long rest that sounds like nothing before it.
    var size: Float

    /// The course's mean of a whole lead.
    static let wholeStrength: Float = 0.3
    /// The bars without a lead by which the next is two thirds of news.
    static let restBars = 8.0
    /// The seconds each side the names are compared over, and how much new is a whole change.
    static let namedSeconds = 5
    static let wholeRise: Float = 0.8
    /// What a map without names counts as heard.
    static let unnamedRise: Float = 0.4
    /// The seconds before the course's start in which the names may place it, the course's own
    /// smoothing, and the least they must rise in one to.
    static let earlier = LeadLine.around
    static let leastRise: Float = 0.2
    /// The bars a look the lead starts comes in over.
    static let lookBars: Float = 2

    /// Every stretch of `map`'s lead, in bars of `bar` seconds.
    static func found(in map: SongMap, bar: Double) -> [LeadEntrance] {
        guard let course = map.deep?.lead else { return [] }
        var last = 0.0
        return course.present.map { stretch in
            let gone = max(stretch.startSeconds - last, 0)
            last = stretch.endSeconds
            let strength = course.mean(from: stretch.startSeconds, to: stretch.endSeconds)
            var start = Int(stretch.startSeconds)
            var risen = unnamedRise
            if let names = map.sounds {
                let sharpest = (max(start - earlier, 1)...max(start, 1)).map { second in
                    (second: second, rise: names.risen(at: second, span: 1))
                }.max { $0.rise < $1.rise }!
                if sharpest.rise >= leastRise { start = min(sharpest.second, start) }
                risen = names.risen(at: start, span: namedSeconds)
            }
            return LeadEntrance(
                seconds: Double(start),
                exit: stretch.endSeconds < map.durationSeconds ? stretch.endSeconds : nil,
                strength: strength,
                size: min(strength / wholeStrength, 1)
                    * Float(1 - exp(-gone / (restBars * bar))) * min(risen / wholeRise, 1))
        }
    }
}

/// What a lead coming in starts, kept by `EntranceAnswer`.
struct LeadOpening {
    /// The size answered on this step, 0 for none; and how far the body is thrown now, 0 to 1.
    private(set) var struck: Float = 0
    private(set) var throwing: Float = 0
    private var thrown = BuildRelease()

    /// Starts one of `size` that throws the body by `size` times `driven`, 0 to 1.
    mutating func start(size: Float, driven: Float) {
        struck = size
        if size * driven > 0 { thrown.start(gathered: size * driven) }
    }

    mutating func step(dt: Float, beat: Float) {
        struck = 0
        throwing = thrown.step(dt: dt, beat: beat)
    }
}

extension Director {
    /// Answers a lead that came in, `entered`, by its size and not the budget's share, which is
    /// low in a quiet part: this is what is new there.
    @inline(never) mutating func openLead(
        _ entered: InstrumentEntrances.Entrance, _ direction: Direction, at position: Double?,
        _ base: TuningValues
    ) {
        guard !isIdle, !takenOver, !holdsCadence(direction) else { return }
        let size = min(base.float(.entranceAnswer), 1) * entered.size
        let driven =
            TrackCharacter.smooth(character.traits.hardness, FlashTravel.hardRise)
            * (1 - shown.calm)
        entranceAnswer.lead.start(size: size, driven: SongPlan.lesserSize * driven)
        swellAim = max(swellAim, size * base.float(.arrivalSwell))
        sceneShift.open(size, over: clock.beatSeconds, seed: trackSeed, at: entered.seconds)
        // A look that has stood changes from here, the likelier the larger the entrance; not
        // where a section is about to change it.
        var draws = SeededRandom(
            seed: trackSeed ^ 0x0479_1EAD ^ UInt32(truncatingIfNeeded: Int(entered.seconds)))
        let span = Double(LeadEntrance.lookBars * Float(Self.barBeats) * clock.beatSeconds)
        let changes =
            draws.next() < size && !holdsLook
            && position.map { plan?.sectionStarts(after: $0, within: span) != true } ?? true
            && changeLook(.section, over: Float(span), base: base, mingle: true, stream: draws)
        note(
            String(
                format: "lead in, size %.2f%@", size, changes ? ", the look starts to change" : ""))
    }

    /// The light that runs from where the lead came in, after the budget: larger than the hit it
    /// may fall on. None with Flash Travel at 0 or on the calmest music, whose level is 0.
    @inline(never) func flashLead(_ direction: inout Direction) {
        let size = entranceAnswer.lead.struck
        guard size > direction.flash.size, direction.flash.level > 0 else { return }
        (direction.flash.size, direction.flash.fromSnare) = (size, false)
    }
}
