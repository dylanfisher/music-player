import Analysis
import Foundation

/// The slow trails' gradation (ADR 0257, 99r2): one trail level, 0 to 1, from the track's calm,
/// whether a non-calm track is in a slow or gestural passage, and its own seeded appetite. From
/// it come each trail value the director moves: how much light the trails lay, the share of
/// particles that leave one, how long they last, the speed at which they end, how fast the tails
/// fade when the frame fills, and the share that draws dark. High-energy driving sections stay
/// crisp with very limited or zero trails, while slow or gestural sections (breakdowns, intros,
/// outros, low-drive or piano passages) ease trails in smoothly and drop them swiftly when the
/// beat returns. Trail Variety blends each value back to the old split, Trail Bias moves the level.
package struct TrailGradation {
    /// Musical context for deciding when a non-calm track is in a slow or gestural passage.
    package struct Moment {
        package var calm: Float
        var drive: Float = 0.5
        var isBreakdown: Bool = false
        var isGestural: Bool = false
        var sectionKind: SongSection.Kind? = nil
    }

    /// What the trail values are multiplied by, each 1 for the panel's value as it is.
    package struct Frame: Equatable {
        package var level: Float = 1
        package var weight: Float = 1
        package var share: Float = 1
        package var seconds: Float = 1
        var endSpeed: Float = 1
        package var fade: Float = 1
        package var dark: Float = 1
    }

    /// The level a track leans to at full calm, in a gestural passage, and while driving high
    /// energy, plus the ceilings for driving and gestural music.
    static let calmLean: Float = 0.8
    static let gesturalLean: Float = 0.25
    static let drivingLean: Float = -0.35
    static let drivingMost: Float = 0.18
    static let gesturalMost: Float = 0.52
    /// How fast the gestural gate eases in and out so trails arrive gently and clear before drops.
    static let gestureRiseSeconds: Float = 2.5
    static let gestureFallSeconds: Float = 1.2
    /// How far the appetite moves the level, in levels, across its range.
    static let appetiteReach: Float = 2
    /// How far the trail wanderer moves it, and the panel's bias.
    static let wanderReach: Float = 0.12
    static let biasReach: Float = 1
    /// The level over which the trails' light comes in.
    static let lightRange: ClosedRange<Float> = 0.12...0.4
    /// The octaves the level moves a trail's length and end speed, and the most a trail's end
    /// speed is lifted where the music isn't calm.
    static let lengthOctaves: Float = 1.5
    static let endOctaves: Float = 2.5
    static let restlessEndLift: Float = 8
    /// How fast a new track's appetite takes over, in seconds.
    static let reseedSeconds: Float = 20

    /// The track's appetite, 0 to 1, and the one shown while a new track's takes over.
    private var appetite: Float
    package private(set) var shown: Float
    /// How open the gestural-passage gate is, 0 to 1, eased.
    package private(set) var gestural: Float = 0

    init(seed: UInt32) {
        appetite = Self.appetite(seed)
        shown = appetite
    }

    private static func appetite(_ seed: UInt32) -> Float {
        var random = SeededRandom(seed: seed ^ 0x0257_7A11)
        return random.next()
    }

    static func isGesturalMoment(_ moment: Moment) -> Bool {
        moment.isBreakdown || moment.sectionKind == .breakdown || moment.sectionKind == .intro
            || moment.sectionKind == .outro || moment.drive < 0.35 || moment.isGestural
    }

    mutating func reseed(_ seed: UInt32) { appetite = Self.appetite(seed) }

    /// Advances the reseed crossfade and gestural-passage gate over `dt`.
    package mutating func step(dt: Float, moment: Moment? = nil) {
        shown += (appetite - shown) * SongCues.share(dt, Self.reseedSeconds)
        guard let moment else { return }
        let target: Float = Self.isGesturalMoment(moment) ? 1 : 0
        let seconds = target > gestural ? Self.gestureRiseSeconds : Self.gestureFallSeconds
        gestural += (target - gestural) * SongCues.share(dt, seconds)
    }

    /// The trail level for a `calm` track, the trail `wander` of -1 to 1, optional `gestural`
    /// override, and the panel's values.
    package func level(calm: Float, wander: Float, base: TuningValues, gestural: Float? = nil)
        -> Float
    {
        let gate = TrackCharacter.smooth(calm, Ambience.calmRange)
        let gesture = min(max(gestural ?? self.gestural, 0), 1) * (1 - gate)
        let restlessLean = Self.drivingLean + (Self.gesturalLean - Self.drivingLean) * gesture
        let lean = restlessLean + (Self.calmLean - restlessLean) * gate
        let variety = base.float(.trailVariety)
        let raw =
            lean + variety * (Self.appetiteReach * (shown - 0.5) + Self.wanderReach * wander)
            + Self.biasReach * base.float(.trailBias)
        let restlessMost = Self.drivingMost + (Self.gesturalMost - Self.drivingMost) * gesture
        let most = restlessMost + (1 - restlessMost) * gate
        return min(max(raw, 0), most)
    }

    package func frame(calm: Float, wander: Float, base: TuningValues, gestural: Float? = nil)
        -> Frame
    {
        let variety = base.float(.trailVariety)
        let gate = TrackCharacter.smooth(calm, Ambience.calmRange)
        let gesture = min(max(gestural ?? self.gestural, 0), 1) * (1 - gate)
        let level = level(calm: calm, wander: wander, base: base, gestural: gestural)
        let weight = TrackCharacter.smooth(level, Self.lightRange)
        let calmShare = 0.35 + 0.30 * gesture + 0.35 * gate
        let lengthBase = 0.25 + 0.35 * gesture + 0.40 * gate
        let graded = Frame(
            level: level, weight: weight, share: (0.25 + 0.75 * level) * calmShare,
            seconds: exp2(Self.lengthOctaves * (level - 0.6)) * lengthBase,
            endSpeed: exp2(Self.endOctaves * (level - 0.5))
                * (1 + Self.restlessEndLift * (1 - gate) * weight),
            fade: 1.6 - level, dark: 0.4 + level)
        func blend(_ graded: Float) -> Float { 1 + variety * (graded - 1) }
        return Frame(
            level: level, weight: blend(graded.weight), share: blend(graded.share),
            seconds: blend(graded.seconds), endSpeed: blend(graded.endSpeed),
            fade: blend(graded.fade), dark: blend(graded.dark))
    }
}
