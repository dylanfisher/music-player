import simd

/// The nova's body per showing (ADR 0350): its core's radius, how far a burst throws its lobes
/// and how lobed they are, each drawn from the track's seed as the nova comes in, values on
/// ranges, not constants. The music moves them within the showing: the bass swells the core,
/// the intensity on music that isn't calm throws the lobes further, and the lobing wanders
/// slowly. All ease, so nothing snaps. `ShapeMusic` owns one.
package struct NovaForm {
    /// A showing's values, in the shapes' radius but the lobing, 0 to 1.
    package struct Draw: Equatable {
        package var core: Float
        package var reach: Float
        package var lobing: Float

        /// The values the shader's constants hold, which a lever of 0 shows.
        package static let rest = Draw(core: 0.4, reach: 0.85, lobing: 0.5)
    }

    static let cores: ClosedRange<Float> = 0.32...0.5
    static let reaches: ClosedRange<Float> = 0.7...1
    static let lobings: ClosedRange<Float> = 0...1
    /// The most the bass swells the core and the intensity throws the lobes further, as shares.
    static let breath: Float = 0.3
    static let opening: Float = 0.2
    /// The lobing's slow wander: its depth each way and its period in seconds.
    static let wanderDepth: Float = 0.2
    static let wanderSeconds: Float = 30
    /// How long the values take to ease to their aims, and the bass's breath to its.
    static let easeSeconds: Float = 2.5
    static let breathSeconds: Float = 0.4

    private var random: SeededRandom
    /// A draw every showing takes in place of its own, the music and the wander left out.
    var pinned: Draw?
    private(set) var drawn = Draw.rest
    private(set) var shown = Draw.rest
    private var breathing: Float = 0
    private var seconds: Float = 0
    private var phase: Float = 0

    init(seed: UInt32 = 1) {
        random = SeededRandom(seed: seed ^ 0x0350_A0BA)
    }

    /// A new track: the stream its showings draw from. What shows keeps its draw.
    mutating func reseed(_ seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0x0350_A0BA)
    }

    /// A new showing of the nova.
    mutating func draw() {
        func within(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + random.next() * (range.upperBound - range.lowerBound)
        }
        drawn = Draw(
            core: within(Self.cores), reach: within(Self.reaches), lobing: within(Self.lobings))
        phase = within(0...(2 * .pi))
        seconds = 0
    }

    /// Steps the values a frame: `intensity`, `calm` and `bass` 0 to 1.
    mutating func advance(dt: Float, intensity: Float, calm: Float, bass: Float) {
        guard dt > 0 else { return }
        seconds += dt
        var aim = pinned ?? drawn
        if pinned == nil {
            aim.reach *= 1 + Self.opening * intensity * (1 - calm)
            let wander = Self.wanderDepth * sin(2 * .pi * seconds / Self.wanderSeconds + phase)
            aim.lobing = min(
                max(aim.lobing + wander, Self.lobings.lowerBound), Self.lobings.upperBound)
        }
        let share = SongCues.share(dt, Self.easeSeconds)
        shown.core += (aim.core - shown.core) * share
        shown.reach += (aim.reach - shown.reach) * share
        shown.lobing += (aim.lobing - shown.lobing) * share
        let breath = pinned == nil ? Self.breath * bass : 0
        breathing += (breath - breathing) * SongCues.share(dt, Self.breathSeconds)
    }

    /// For the shader: x the core with its breath and y the reach over their rest less 1, z the
    /// lobing less its rest's; 0 is the rest. w is the burst's throw, which `ShapeMusic` sets.
    var offsets: SIMD3<Float> {
        SIMD3(
            shown.core * (1 + breathing) / Draw.rest.core - 1, shown.reach / Draw.rest.reach - 1,
            shown.lobing - Draw.rest.lobing)
    }
}
