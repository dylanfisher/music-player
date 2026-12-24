import Foundation

/// New colors all through a track (ADR 0567). The owner, 2026-12-24: "i want to keep the variety,
/// not set per track. the goal of the additional color work was smart and new and unique
/// combinations of color". A track opens in its cast's scheme and draws another where the music or
/// the look turns, or after a while with neither. Some grow out of the one there, its second color
/// or its accent taking the lead; the rest go where the last few haven't been. Seldom the same
/// kind twice running. Values in, values out.
struct SchemeWalk: Sendable {
    /// The least seconds a scheme is up; how likely a new section and a new look each are to
    /// draw another; and the seconds after which the next bar does, on driving music and on calm.
    static let leastSeconds: Float = 12
    static let sectionChance: Float = 0.8
    static let lookChance: Float = 0.6
    static let holds: ClosedRange<Float> = 20...42
    static let calmHold: Float = 1.6
    /// How long a due change waits for a bar where no beat is heard.
    static let barWait: Float = 6
    /// The share of the draws that grow out of the scheme there, and of those the share led by the
    /// second color, the rest by the accent.
    static let growing: Float = 0.4
    static let bySupport: Float = 0.6
    /// How many homes a draw compares, and how many past ones it keeps away from.
    static let tries = 4
    static let kept = 3
    /// The share of the draws that let go of the scheme, so the palettes give their own colors, and
    /// the seconds that takes. The owner: "keep the new smarter colors without limiting it".
    static let freeing: Float = 0.15
    static let freeSeconds: Float = 3
    static let salt: UInt32 = 0x0567_3A1C

    /// What a step reads.
    struct Moment {
        /// The scheme the track opens in.
        var opening: ColorScheme
        var traits: TrackCharacter.Traits
        var seed: UInt32
        /// The map's section, nil with none, and the count of changes of look.
        var section: Int?
        var looks: Int
        /// Whether a bar began on this step.
        var bar: Bool
    }

    private(set) var scheme: ColorScheme?
    /// Whether the palettes give their own colors for now, and how far the scheme holds, 0 to 1.
    private(set) var isFree = false
    private(set) var held: Float = 1
    /// How many have been drawn since the opening one.
    private(set) var changes = 0
    private var past: [Float] = []
    private var since: Float = 0
    private var hold: Float = 0
    private var section: Int?
    private var looks = 0
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?

    /// The scheme after `dt` at `moment`.
    mutating func step(_ moment: Moment, dt: Float) -> ColorScheme {
        guard let scheme, moment.seed == seed else {
            self = SchemeWalk()
            (seed, random) = (moment.seed, SeededRandom(seed: moment.seed ^ Self.salt))
            (section, looks) = (moment.section, moment.looks)
            take(moment.opening, moment.traits)
            return moment.opening
        }
        since += dt
        held += ((isFree ? 0 : 1) - held) * SongCues.share(dt, Self.freeSeconds)
        let entered = moment.section != nil && moment.section != section
        let looked = moment.looks != looks
        (section, looks) = (moment.section ?? section, moment.looks)
        // Drawn on each, so a chance missed is missed until the next.
        let turns =
            entered && random.next() < Self.sectionChance
            || looked && random.next() < Self.lookChance
        let isDue = since >= hold && moment.bar || since >= hold + Self.barWait
        guard since >= Self.leastSeconds, turns || isDue else { return scheme }
        let next = drawn(after: scheme, moment.traits)
        take(next, moment.traits)
        isFree = !isFree && random.next() < Self.freeing
        changes += 1
        return next
    }

    private mutating func take(_ next: ColorScheme, _ traits: TrackCharacter.Traits) {
        (scheme, since) = (next, 0)
        let long = Self.holds.upperBound - Self.holds.lowerBound
        hold =
            (Self.holds.lowerBound + long * random.next())
            * (1 + (Self.calmHold - 1) * min(max(traits.calm, 0), 1))
        past = [ColorScheme.angle(ofWheelHue: next.home)] + past.prefix(Self.kept - 1)
    }

    private mutating func drawn(
        after last: ColorScheme, _ traits: TrackCharacter.Traits
    ) -> ColorScheme {
        let homes = (0..<Self.tries).map { _ in 360 * random.next() }
        let (grows, leads) = (random.next() < Self.growing, random.next() < Self.bySupport)
        var angle = homes.max { room($0) < room($1) }!
        if grows {
            let colors = last.colors(hue: last.home, saturation: 1)
            angle = ColorScheme.angle(
                ofWheelHue: ColorScheme.wheelHue(leads ? colors.support : colors.accent))
        }
        return ColorScheme(
            traits: traits, home: angle / 360, kind: random.next(), detail: random.next(),
            after: last.kind)
    }

    /// How far, in degrees, `angle` lies from the nearest of the last homes.
    private func room(_ angle: Float) -> Float {
        past.map { abs($0 - angle - 360 * (($0 - angle) / 360).rounded()) }.min() ?? 0
    }
}
