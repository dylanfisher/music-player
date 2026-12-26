import Analysis
import simd

/// The way of an unseen heavy mass past the body (ADR 0577, plan entry 4u): in along one side,
/// nearest on the beat, and out again, bent round the body or away from it. It is never drawn and
/// nothing gathers at it; the pull is `FlybyShaders`'. The side, the way, the tilt and how near it
/// comes are drawn for each. Values in, values out.
package struct FlybyPath: Equatable, Sendable {
    /// The unit way from the body's middle to where it is nearest and the one it goes along there, as
    /// seen, right, up and toward the eye.
    package var near = SIMD3<Float>(1, 0, 0)
    package var heading = SIMD3<Float>(0, 1, 0)
    /// How near it comes, how far it goes in the time from its start to the beat, and how much its
    /// path bends, in body radii.
    package var nearest: Float = 2
    package var goes: Float = 2
    package var bend: Float = 0.5

    /// It passes outside the body, whose loose parts reach 1.2.
    static let nearests: ClosedRange<Float> = 1.7...2.2
    static let going: ClosedRange<Float> = 1.7...2.5
    static let bends: ClosedRange<Float> = 0.2...0.8
    /// How far off the picture's plane its nearest place and its way lean, either way.
    static let depth: Float = 0.35
    static let tilt: Float = 0.5
    /// How far the side is drawn toward the picture's width, which has more room than its height.
    static let wide: Float = 0.6

    package init() {}

    init(random: inout SeededRandom) {
        func drawn(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
        }
        let angle = 2 * Float.pi * random.next()
        near = simd_normalize(
            SIMD3(cos(angle), Self.wide * sin(angle), drawn(-Self.depth...Self.depth)))
        let turn: Float = random.next() < 0.5 ? -1 : 1
        let round = simd_cross(near, SIMD3(0, 0, turn)) + SIMD3(0, 0, drawn(-Self.tilt...Self.tilt))
        heading = simd_normalize(round - simd_dot(round, near) * near)
        (nearest, goes, bend) = (drawn(Self.nearests), drawn(Self.going), drawn(Self.bends))
    }

    /// Where it is at `along`, -1 as it starts and 0 nearest, in body radii.
    package func place(_ along: Float) -> SIMD3<Float> {
        (nearest + bend * along * along) * near + goes * along * heading
    }
}

/// Where a track's map has a moment for a flyby (ADR 0577): laid once with the plan. The mass passes
/// nearest as a part that isn't a drop comes in louder, at the end of a riser or a filter's sweep that
/// leads into none, or as the bass's pitch or a synth's filter moves far. Never in a quiet part, nor
/// near a drop, which has impacts of its own. Values in, values out.
enum FlybyMoments {
    /// The seconds from its start to its beat by hand, and the least and the most from the map.
    static let handLead: Float = 4
    static let leads: ClosedRange<Double> = 3.2...10
    /// How many bars it starts before its beat, at the most, and how much longer that is on a wholly
    /// calm track.
    static let bars: Double = 3
    static let calmer: Double = 0.8
    /// The chance of one as a part comes in, at a riser's end and as a pitch or a filter moves.
    static let partChance: Float = 0.5
    static let riserChance: Float = 0.35
    static let moveChance: Float = 0.2
    /// The least intensity of the part it is in, and how much a part comes in by.
    static let loudPart: Float = 0.45
    static let rises: Float = 0.12
    /// How far the bass's pitch moves over `moveSeconds`, and the synth's filter opens, as shares of
    /// their courses.
    static let slides: Float = 0.45
    static let opens: Float = 0.6
    static let moveSeconds = 3
    /// The seconds it keeps from a drop, and from a track's largest as from any big impact.
    static let fromDrop: Double = 20
    static var fromLargest: Double { Double(Impacts.rests.lowerBound) }
    /// The seconds after a burst or a comet, which phrases throw in runs, before one starts.
    static let afterHits: Float = 12

    static func laid(_ plan: SongPlan) -> [StagedMoments.Moment] {
        let map = plan.map
        let bar = Double(Director.barBeats) * (map.beat.beatSeconds ?? 0.5)
        let lead = min(
            max(bars * bar * (1 + calmer * Double(map.character.calm)), leads.lowerBound / 0.6),
            leads.upperBound)
        let drops = plan.events.filter(\.isDrop)
        var made: [StagedMoments.Moment] = []
        func add(_ at: Double, chance: Float) {
            let lands =
                map.beat.grid(at: at).map { $0.seconds(ofBeat: $0.nearestBeat(to: at)) } ?? at
            let intensity = map.frame(at: min(lands + 1, map.durationSeconds)).intensity
            guard lands - lead >= DeepMap.Moment.opening, lands + lead < map.durationSeconds,
                intensity >= loudPart,
                !drops.contains(where: {
                    abs($0.seconds - lands) < ($0.size >= 1 ? fromLargest : fromDrop)
                }),
                !made.contains(where: { abs($0.lands - lands) < 2 * bar })
            else { return }
            made.append(
                StagedMoments.Moment(
                    kind: .flyby, from: lands - lead, lands: lands, size: 0.4 + 0.6 * intensity,
                    chance: chance))
        }
        for (before, section) in zip(map.sections, map.sections.dropFirst())
        where section.intensity >= before.intensity + rises {
            add(section.startSeconds, chance: partChance)
        }
        for moment in map.deep?.moments ?? []
        where moment.kind == .riser || moment.kind == .filterSweep {
            add(moment.endSeconds ?? moment.seconds, chance: riserChance)
        }
        func moves(_ course: Course?, least: Float, falls: Bool) {
            guard let course else { return }
            var second = 0
            while second + moveSeconds < Int(map.durationSeconds) {
                let (from, to) = (Double(second), Double(second + moveSeconds))
                let moved = course.value(at: to) - course.value(at: from)
                if course.isPresent(at: from), course.isPresent(at: to),
                    falls ? abs(moved) >= least : moved >= least
                {
                    add(0.5 * (from + to) + 0.5, chance: moveChance)
                    second += moveSeconds
                } else {
                    second += 1
                }
            }
        }
        moves(map.deep?.bassPitch, least: slides, falls: true)
        moves(map.deep?.sweep, least: opens, falls: false)
        return made
    }
}
