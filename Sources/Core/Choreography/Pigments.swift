import Foundation

/// Color the particles hand on (ADR 0588): each keeps one of the scheme's four colors and takes on
/// its neighbors', so regions of a color grow, meet and move with the flock. This says how fast they
/// spread and when new color comes in: with a hit or a piano's note, on the particles its flash
/// lights, or round an orb where neither has for a while. Each part draws its own, by the track's
/// seed: how fast, how often, from what, and in one part in seven none, so the palettes lie over the
/// flock as they did. Calm music's spread and change slowly. A burst nearly stops the spreading, so
/// the colors it scatters stay scattered and gather again after. Values in, values out.
package struct Pigments: Sendable {
    /// Where a new pigment comes in.
    package enum Give: Int, Equatable, Sendable {
        /// On the particles a flash lights now, a hit's or a note's.
        case flash
        /// Round an orb.
        case orb
    }

    package struct Frame: Equatable, Sendable, CustomStringConvertible {
        /// How far the pigments show, 0 to 1.
        package var amount: Float = 0
        /// The chance a second that a particle takes on a color from round it.
        package var rate: Float = 0
        /// The seconds its change takes.
        package var ease: Float = 1
        /// A pigment to give this step, nil for none; the number that draws which, 0 to 1; and the
        /// orb it comes from.
        package var give: Give?
        package var pick: Float = 0
        package var orb = 0

        package static let none = Frame()

        package var description: String {
            amount == 0 ? "no pigments" : "\(amount) rate \(rate) ease \(ease) pick \(pick)"
        }
    }

    /// The share of the parts that hand on no color.
    static let without: Float = 0.15
    /// The chance a second a particle looks round it, drawn a part, and what calm leaves of it.
    static let rates: ClosedRange<Float> = 1.6...3.6
    static let calmRate: Float = 0.4
    /// The least seconds between two new pigments, drawn a part, and what calm multiplies it by.
    static let gaps: ClosedRange<Float> = 1.2...3
    static let calmGap: Float = 2
    /// The seconds past the least gap with none after which an orb gives one.
    static let waits: ClosedRange<Float> = 2...4.5
    /// The share of the parts whose hits give a pigment, and whose notes do; the orbs always may.
    static let byHits: Float = 0.75
    static let byNotes: Float = 0.85
    /// The least flash that gives one.
    static let leastFlash: Float = 0.25
    /// The seconds a change takes in hard music and in calm, and those the values ease over.
    static let eases: (hard: Float, calm: Float) = (0.5, 1.8)
    static let turnSeconds: Float = 3
    /// What a burst leaves of the spreading, and the seconds it takes to come back.
    static let scattered: Float = 0.1
    static let gatherSeconds: Float = 3
    static let salt: UInt32 = 0x0588_C010

    /// What a step reads of the music.
    struct Moment {
        var lever: Float
        var seed: UInt32
        /// The part's number and its kind, with no map 0 and nil.
        var part = 0
        var kind: SectionKind?
        var calm: Float
        /// The flash starting this step, 0 for none, and whether a note's starts.
        var hit: Float = 0
        var note = false
        /// Whether a lead comes in this step, whose light always gives one.
        var opens = false
        var burst: Float = 0
    }

    /// How a part's spread goes against the draw.
    enum SectionKind { case build, breakdown, other }

    /// What a part draws.
    struct Draw: Equatable {
        var shows, hits, notes: Bool
        var rate, gap, wait: Float

        init(part: Int, seed: UInt32) {
            var random = SeededRandom(
                seed: seed ^ salt ^ UInt32(truncatingIfNeeded: part &* 0x9E37_79B9))
            func drawn(_ range: ClosedRange<Float>) -> Float {
                range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
            }
            shows = random.next() >= without
            hits = random.next() < byHits
            notes = random.next() < byNotes
            (rate, gap, wait) = (drawn(rates), drawn(gaps), drawn(waits))
        }
    }

    private(set) var frame = Frame.none
    private var seed: UInt32?
    private var random = SeededRandom(seed: 1)
    private var since: Float = 0
    /// How far a burst still holds the spreading back.
    private var scatter: Float = 0

    mutating func step(_ moment: Moment, dt: Float) -> Frame {
        guard moment.lever > 0 else {
            self = Pigments()
            return frame
        }
        if moment.seed != seed {
            // The flock goes on with the pigments it has.
            seed = moment.seed
            random = SeededRandom(seed: moment.seed ^ Self.salt)
        }
        let draw = Draw(part: moment.part, seed: moment.seed)
        let calm = min(max(moment.calm, 0), 1)
        func toward(_ from: Float, _ to: Float) -> Float {
            from + (to - from) * SongCues.share(dt, Self.turnSeconds)
        }
        let pace: Float =
            switch moment.kind {
            case .build: 1.4
            case .breakdown: 0.6
            case .other, nil: 1
            }
        scatter = moment.burst > 0 ? 1 : max(scatter - dt / Self.gatherSeconds, 0)
        frame.amount = toward(frame.amount, draw.shows ? moment.lever : 0)
        frame.rate =
            draw.rate * pace * (1 - (1 - Self.calmRate) * calm)
            * (1 - (1 - Self.scattered) * scatter)
        let ease = Self.eases.hard + (Self.eases.calm - Self.eases.hard) * calm
        frame.ease = toward(frame.ease, ease)
        (frame.give, since) = (nil, since + dt)
        let slow = 1 + (Self.calmGap - 1) * calm
        let lit = draw.hits && moment.hit >= Self.leastFlash || draw.notes && moment.note
        if moment.opens || lit && since >= draw.gap * slow {
            frame.give = .flash
        } else if since >= (draw.gap + draw.wait) * slow {
            frame.give = .orb
        }
        if frame.give != nil {
            since = 0
            frame.pick = random.next()
            frame.orb = Int(random.next() * 16)
        }
        return frame
    }
}

extension Director {
    /// The pigments on `direction`, after its flash and its note's chain. Out of line, so `step`'s
    /// frame stays small.
    @inline(never)
    mutating func stepPigments(
        _ direction: inout Direction, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let part = position.flatMap { at in plan.map { $0.map.section(at: at) } }
        let kind: Pigments.SectionKind? = part.flatMap { part in
            switch plan?.map.sections[part].kind {
            case .build?: .build
            case .breakdown?, .outro?: .breakdown
            default: .other
            }
        }
        direction.pigments = pigments.step(
            Pigments.Moment(
                lever: direction.scheme == nil ? 0 : min(base.float(.inheritedColor), 1),
                seed: trackSeed, part: part.map { plan?.roots[$0] ?? $0 } ?? 0, kind: kind,
                calm: shown.calm, hit: direction.flash.size, note: direction.flash.note,
                opens: entranceAnswer.lead.struck > 0 && direction.flash.level > 0,
                burst: direction.burst), dt: dt)
    }
}
