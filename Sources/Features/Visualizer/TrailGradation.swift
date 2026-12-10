import Foundation

/// The slow trails' gradation (ADR 0257): one trail level, 0 to 1, from the track's calm and
/// its own seeded appetite, and from it each trail value the director moves: how much light
/// the trails lay, the share of particles that leave one, how long they last, the speed at
/// which they end, how fast the tails fade when the frame fills, and the share that draws dark.
/// A calm track leans toward trails but sometimes lands at none; a medium or fast one leans
/// away but sometimes lands at short, thin ones that fast particles still leave. Trail
/// Variety blends each value back to the old split (full trails for calm music, none for the
/// rest, the panel's values as they are), Trail Bias moves the level. Values in, values out.
struct TrailGradation {
    /// What the trail values are multiplied by, each 1 for the panel's value as it is.
    struct Frame: Equatable {
        var level: Float = 1
        var weight: Float = 1
        var share: Float = 1
        var seconds: Float = 1
        var endSpeed: Float = 1
        var fade: Float = 1
        var dark: Float = 1
    }

    /// The level a track leans to at full calm and at none, and the most a track that isn't
    /// calm reaches, so its trails stay thin.
    static let calmLean: Float = 0.8
    static let restlessLean: Float = 0.1
    static let restlessMost: Float = 0.55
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
    private(set) var shown: Float

    init(seed: UInt32) {
        appetite = Self.appetite(seed)
        shown = appetite
    }

    private static func appetite(_ seed: UInt32) -> Float {
        var random = SeededRandom(seed: seed ^ 0x0257_7A11)
        return random.next()
    }

    mutating func reseed(_ seed: UInt32) { appetite = Self.appetite(seed) }

    /// The appetite eased over `dt`.
    mutating func step(dt: Float) {
        shown += (appetite - shown) * SongCues.share(dt, Self.reseedSeconds)
    }

    /// The trail level for a `calm` track, the trail `wander` of -1 to 1 and the panel's values.
    func level(calm: Float, wander: Float, base: TuningValues) -> Float {
        let gate = TrackCharacter.smooth(calm, Ambience.calmRange)
        let lean = Self.restlessLean + (Self.calmLean - Self.restlessLean) * gate
        let variety = base.float(.trailVariety)
        let raw =
            lean + variety * (Self.appetiteReach * (shown - 0.5) + Self.wanderReach * wander)
            + Self.biasReach * base.float(.trailBias)
        let most = Self.restlessMost + (1 - Self.restlessMost) * gate
        return min(max(raw, 0), most)
    }

    func frame(calm: Float, wander: Float, base: TuningValues) -> Frame {
        let variety = base.float(.trailVariety)
        let gate = TrackCharacter.smooth(calm, Ambience.calmRange)
        let level = level(calm: calm, wander: wander, base: base)
        let weight = TrackCharacter.smooth(level, Self.lightRange)
        let calmShare = 0.5 + 0.5 * gate
        let graded = Frame(
            level: level, weight: weight, share: (0.25 + 0.75 * level) * calmShare,
            seconds: exp2(Self.lengthOctaves * (level - 0.6)) * (0.55 + 0.45 * gate),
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
