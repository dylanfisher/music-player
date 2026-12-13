import simd

/// The terrains' plate bent in 3D (ADR 0289): each showing of the wave terrain or the spectrum
/// landscape draws how far its plate curls, from flat through a trough and a half-pipe to a
/// nearly closed tube, which way across the plate it curls, a saddle or bowl the other way, a
/// twist along it, and its waves' height and length, all from the track's seed and each a
/// value on a range, not a pick. The music moves them within the showing: the bend wanders,
/// opens with the intensity and the build and breathes with the bass, and its way across
/// drifts. Every value eases, so nothing snaps. The organic treatment owns one and puts what
/// it shows in its frame (`ShapeOrganic.Frame.bend`, `.waves`).
package struct TerrainBend {
    /// A showing's values.
    struct Draw: Equatable {
        /// The angle the plate's diameter turns through, in radians: 0 flat, π a half-pipe.
        var bend: Float
        /// The way across the plate it bends, in radians, and how fast that way drifts, in
        /// radians a second, either way.
        var way: Float
        var drift: Float
        /// The other way's curve as a share of the bend's: 1 a bowl, −1 a saddle.
        var saddle: Float
        /// How far the plate's two ends turn about the way along it, in radians, signed by
        /// the hand.
        var twist: Float
        /// What the waves' height is multiplied by, and their length in shape radii.
        var waves: Float
        var wavelength: Float
        /// How far the song's pulls (ADR 0293) take its particles off their rings, 0 to 1.
        var pulls: Float

        /// The old flat plate: what a pinned draw of no bend shows.
        static let flat = Draw(
            bend: 0, way: 0, drift: 0, saddle: 0, twist: 0, waves: 1, wavelength: 0.8, pulls: 0)
    }

    static let bends: ClosedRange<Float> = 0...(1.7 * .pi)
    static let drifts: ClosedRange<Float> = -0.05...0.05
    static let saddles: ClosedRange<Float> = -1...1
    static let twists: ClosedRange<Float> = (-0.8 * .pi)...(0.8 * .pi)
    static let waveScales: ClosedRange<Float> = 0.5...1.45
    static let wavelengths: ClosedRange<Float> = 0.5...1.3
    static let pullRange: ClosedRange<Float> = 0.6...1
    /// The most the bass's breath adds to the bend, in radians, and the most the bend reaches
    /// with it: short of 2π, where the plate's two ends would meet.
    static let breath: Float = 0.35
    static let most: Float = 1.8 * .pi
    /// The wave terrain's old waves' length, in shape radii.
    static let restWavelength: Float = 0.8
    /// How long the values take to ease to their aims, and the bass's breath to its.
    static let easeSeconds: Float = 2.5
    static let breathSeconds: Float = 0.4
    /// The bend's slow wander: its depth each way as a share of its range, and its period.
    static let wanderDepth: Float = 0.25
    static let wanderPeriods: ClosedRange<Float> = 12...40

    /// The values, behind one reference: the director's debug frames hold many copies of the
    /// shapes' state, and inline they took 7 KB more of the deepest chain, past a test thread's
    /// 512 KB stack (ADR 0288). Copied before a write while shared, so it stays a value.
    private final class State {
        var pinned: Draw?
        var random: SeededRandom
        var drawn = Draw.flat
        /// The bend's wander: its period in seconds and its phase.
        var wander = SIMD2<Float>(20, 0)
        var seconds: Float = 0
        /// The values shown, eased, and the bass's breath.
        var shown = Draw.flat
        var breathing: Float = 0

        init(random: SeededRandom) {
            self.random = random
        }

        func copy() -> State {
            let copy = State(random: random)
            (copy.pinned, copy.drawn, copy.wander) = (pinned, drawn, wander)
            (copy.seconds, copy.shown, copy.breathing) = (seconds, shown, breathing)
            return copy
        }
    }
    private var state: State

    /// The state, copied first if another value shares it.
    private mutating func owned() -> State {
        if !isKnownUniquelyReferenced(&state) { state = state.copy() }
        return state
    }

    /// A pinned draw every showing takes in place of its own, the music and the wander left
    /// out, for stills of one bend.
    var pinned: Draw? {
        get { state.pinned }
        set { owned().pinned = newValue }
    }
    /// The showing's draw and the values shown.
    var drawn: Draw { state.drawn }
    var shown: Draw { state.shown }

    init(seed: UInt32 = 1) {
        state = State(random: SeededRandom(seed: seed ^ 0x0289_7E44))
    }

    /// A new track: the stream its showings draw from, of its own so the treatment's other
    /// draws keep their order. What shows keeps its draw.
    mutating func reseed(_ seed: UInt32) {
        owned().random = SeededRandom(seed: seed ^ 0x0289_7E44)
    }

    /// A new showing of a terrain.
    mutating func draw() {
        let state = owned()
        func within(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + state.random.next() * (range.upperBound - range.lowerBound)
        }
        state.drawn = Draw(
            bend: within(Self.bends), way: within(0...(2 * .pi)), drift: within(Self.drifts),
            saddle: within(Self.saddles), twist: within(Self.twists),
            waves: within(Self.waveScales), wavelength: within(Self.wavelengths), pulls: 0)
        state.wander = SIMD2(within(Self.wanderPeriods), within(0...(2 * .pi)))
        // Drawn last, so the draws before it keep their order.
        state.drawn.pulls = within(Self.pullRange)
        state.seconds = 0
        // The way across starts where the last showing left it, so the plate doesn't turn in
        // a frame.
        state.drawn.way = state.shown.way
    }

    /// Steps the values a frame: `intensity`, `build` and `bass` 0 to 1.
    mutating func advance(dt: Float, intensity: Float, build: Float, bass: Float) {
        guard dt > 0 else { return }
        let state = owned()
        state.seconds += dt
        let pinned = state.pinned
        let target = pinned ?? state.drawn
        var bend = target.bend
        if pinned == nil {
            let span = Self.bends.upperBound - Self.bends.lowerBound
            bend +=
                span
                * (Self.wanderDepth
                    * sin(2 * .pi * state.seconds / state.wander.x + state.wander.y)
                    + 0.3 * (intensity - 0.5) + 0.25 * build)
            bend = min(max(bend, Self.bends.lowerBound), Self.bends.upperBound)
        }
        let share = SongCues.share(dt, Self.easeSeconds)
        var shown = state.shown
        shown.bend += (bend - shown.bend) * share
        shown.saddle += (target.saddle - shown.saddle) * share
        shown.twist += (target.twist - shown.twist) * share
        shown.waves += (target.waves - shown.waves) * share
        shown.wavelength += (target.wavelength - shown.wavelength) * share
        shown.pulls += (target.pulls - shown.pulls) * share
        // A pinned way is eased to; a drawn one drifts, faster on intense music.
        if let pinned {
            shown.way += (pinned.way - shown.way) * share
        } else {
            shown.way = (shown.way + state.drawn.drift * (1 + intensity) * dt)
                .truncatingRemainder(dividingBy: 2 * .pi)
        }
        state.shown = shown
        let breath = pinned == nil ? Self.breath * bass : 0
        state.breathing += (breath - state.breathing) * SongCues.share(dt, Self.breathSeconds)
    }

    /// For the shader: x the bend with the bass's breath, y its way across the plate, z the
    /// saddle, w the twist.
    var bend: SIMD4<Float> {
        SIMD4(min(shown.bend + state.breathing, Self.most), shown.way, shown.saddle, shown.twist)
    }

    /// For the shader: what the wave terrain's old waves' height (x) and how many there are
    /// across it (y) are multiplied by, so 1 leaves each bit for bit as it was, and z the
    /// song's pulls, 0 for the old rings.
    var waves: SIMD4<Float> {
        SIMD4(shown.waves, Self.restWavelength / shown.wavelength, shown.pulls, 0)
    }

    /// The waves before any draw, the old fixed ones.
    package static let restWaves = SIMD4<Float>(1, 1, 0, 0)
}
