import Analysis
import simd

/// How a composition's body grows out of its own edge (`Ikebana`, ADR 0525). The bound's sphere
/// gives way to a field through the space round the body, a slow noise that falls with the
/// distance from the middle: the body is wherever the field stands over 0, so it is long on one
/// side, bitten into on another, and any number of extensions of any length follow the noise,
/// bending as it does (`BodyGrowthShaders`). No way is favored: each showing draws its own.
package struct BodyGrowth: Equatable, Sendable, CustomStringConvertible {
    /// The unit way the field leans, so the body's mass lies more to one side, and how far.
    package var way = SIMD3<Float>(1, 0, 0)
    package var lean: Float = 0
    /// The noise's cells per body reach.
    package var scale: Float = 1
    /// Where the noise is sampled from now, which moves slowly, so the body keeps changing.
    package var place = SIMD3<Float>.zero
    /// How far out the field reaches, 0 for no growth: as drawn, times the course's.
    package var length: Float = 0
    /// How far the extensions hang down the frame, in reaches at one reach out.
    package var droop: Float = 0

    /// How much of the growth the body takes, 1 for all of it: less where a figure of its own
    /// should still show (`Ikebana.figured`).
    package var share: Float = 1

    package init() {}

    package var description: String {
        "way \(way) lean \(lean) scale \(scale) place \(place) length \(length) "
            + "droop \(droop) share \(share)"
    }

    static let leans: ClosedRange<Float> = 0.1...0.35
    static let scales: ClosedRange<Float> = 1.1...2
    static let lengths: ClosedRange<Float> = 0.9...1.5
    /// How fast the field moves through the body, in the noise's cells a second.
    static let drifts: ClosedRange<Float> = 0.01...0.03
    /// The share of the growth a figure takes.
    static let shares: ClosedRange<Float> = 0.1...0.6
    /// The stream's salt, apart from the composition's own draws.
    static let salt: UInt32 = 0x0525_6B0D

    /// One drawn growth and the way its field moves, in cells a second.
    static func drawn(_ random: inout SeededRandom) -> (growth: BodyGrowth, drift: SIMD3<Float>) {
        var growth = BodyGrowth()
        growth.way = FormBody.unit(random.next(), random.next())
        growth.lean = BoundOutline.within(leans, random.next())
        growth.scale = BoundOutline.within(scales, random.next())
        // Far enough apart that no two showings' fields are alike.
        growth.place = SIMD3(random.next(), random.next(), random.next()) * 200
        growth.length = BoundOutline.within(lengths, random.next())
        growth.share = BoundOutline.within(shares, random.next())
        let drift =
            FormBody.unit(random.next(), random.next())
            * BoundOutline.within(drifts, random.next())
        return (growth, drift)
    }
}

/// How far a composition's body has grown out, by the music's course (ADR 0525): it lengthens
/// over a part and more over a build, and in a breakdown falls back and hangs down. With the
/// map it follows how far into its section the music is; live, how intense the track is now and
/// the cues' breakdown. Eased twice over, by `bars` each, so it answers a part and never a hit.
struct GrowthCourse: Equatable {
    /// The length at a part's start and end, at a build's end, live at no intensity and the
    /// whole of it, and in a breakdown; and the droop there. Longer than these the field falls
    /// too slowly to shape the body, which rounds off at its far edge.
    static let part: ClosedRange<Float> = 0.75...1.15
    static let build: Float = 1.4
    static let live: ClosedRange<Float> = 0.65...1.25
    static let breakdown: Float = 0.55
    static let droop: Float = 0.4
    static let bars: Float = 1.5
    static let leastSeconds: Float = 3

    /// The length and the droop now, and what they follow.
    private(set) var shown = SIMD2<Float>(part.lowerBound, 0)
    private var following = SIMD2<Float>(part.lowerBound, 0)

    /// The length and the droop the music asks for at `position` of `plan`, or with neither at
    /// the `live` intensity, in a breakdown or not.
    static func target(
        plan: SongPlan?, position: Double?, live intensity: Float, isBreakdown: Bool
    ) -> SIMD2<Float> {
        let fallen = SIMD2(breakdown, droop)
        guard let plan, let position else {
            return isBreakdown ? fallen : SIMD2(BoundOutline.within(live, intensity), 0)
        }
        let section = plan.map.sections[plan.map.section(at: position)]
        if section.kind == .breakdown { return fallen }
        let long = max(section.endSeconds - section.startSeconds, 1)
        let along = min(max(Float((position - section.startSeconds) / long), 0), 1)
        let end = section.kind == .build ? build : part.upperBound
        return SIMD2(BoundOutline.within(part.lowerBound...end, along), 0)
    }

    mutating func step(toward target: SIMD2<Float>, beat: Float, dt: Float) {
        let seconds = max(Self.bars * Float(Director.barBeats) * beat, Self.leastSeconds)
        let share = SongCues.share(dt, seconds)
        following += (target - following) * share
        shown += (following - shown) * share
    }
}
