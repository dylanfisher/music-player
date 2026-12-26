import Foundation

/// The dark a hard kick leaves in the body (ADR 0607). The owner, on "Windowlicker" at 2:14: "the
/// flashing to black the main pixels isn't working well here [...] i'd rather it look more organic -
/// like you de-energize the cells very quickly and it radiates to close cells, like the chain
/// lighting does". So the cells near the kick lose their light at once and pass the loss to the dense
/// cells beside them, less at each (`LightDrainField`); the rest of the body stays lit.
///
/// By how hard and how driven the music is, never on softer music; the kicks differ in depth and
/// some have none, by a lean that wanders over bars. Under Light Drain; at 0 nothing changes. Values
/// in, values out.
struct LightDrain {
    /// The hardness, and the size of the director's kick, from which a kick drains and at which it
    /// wholly may; one that leads the music (`BrutalKick`) may at any size.
    static let hards: ClosedRange<Float> = 0.6...0.85
    static let kicks: ClosedRange<Float> = 0.55...0.95
    static let calms: ClosedRange<Float> = 0.15...0.4
    /// The bars its lean wanders over.
    static let bars: ClosedRange<Float> = 5...12
    private static let salt: UInt32 = 0x0603_DA2C

    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?
    private var rate: Float = 0
    private var phase: Float = 0
    private var passed: Float = 0
    private var since = Float.infinity
    /// Whether the last dark was the strobe's, which keeps its own time.
    private var isStrobes = false

    /// How deep a kick of size `kick`, which leads the music by `lead`, may drain music this hard
    /// and calm, 0 to 1.
    static func depth(kick: Float, lead: Float = 0, hardness: Float, calm: Float) -> Float {
        TrackCharacter.smooth(hardness, hards) * max(TrackCharacter.smooth(kick, kicks), lead)
            * (1 - TrackCharacter.smooth(calm, calms))
    }

    /// A drop's strobe has the cells while it runs: no kick drains them, and none within a flash
    /// of its last dark. A `dark` of its own within a flash of a kick's is left out.
    mutating func giveWay(to dark: inout SIMD4<Float>) {
        guard dark.w > 0 else { return }
        if !isStrobes, since * DropVerbs.strobeRate < 1 {
            dark.w = 0
        } else {
            (since, isStrobes) = (0, true)
        }
    }

    /// The drain to start this step, 0 for none, where a kick `struck` may drain to `depth`.
    mutating func step(
        struck: Bool, depth: Float, lever: Float, seed: UInt32, beat: Float, dt: Float
    )
        -> Float
    {
        if seed != self.seed {
            self = Self()
            self.seed = seed
            random = SeededRandom(seed: seed ^ Self.salt)
            let bars = Self.bars
            rate =
                2 * .pi / (bars.lowerBound + (bars.upperBound - bars.lowerBound) * random.next())
            phase = 2 * .pi * random.next()
        }
        passed += dt / (Float(Director.barBeats) * max(beat, 0.1))
        since += dt
        guard struck, lever > 0, depth > 0, since * DropVerbs.strobeRate >= 1 else { return 0 }
        let lean = 0.5 + 0.35 * sin(rate * passed + phase) + 0.5 * (random.next() - 0.5)
        let size = lever * depth * TrackCharacter.smooth(lean, 0.25...0.75)
        guard size > 0.05 else { return 0 }
        (since, isStrobes) = (0, false)
        return size
    }
}
