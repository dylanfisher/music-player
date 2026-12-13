import simd

/// The attractor's Lorenz flow per showing (ADR 0303): its σ and ρ drawn from the track's seed
/// as the attractor comes in, values on ranges, not the textbook 10 and 28. The music moves
/// them within the showing: the intensity raises ρ, which opens the wings and spreads the
/// figure, and the build raises σ, which hurries the flow from one wing to the other. ρ stays
/// past where the flow stops being chaotic for the σ shown, so the figure never settles into a
/// point. Both ease, so nothing snaps. `ShapeMusic` owns one.
struct LorenzForm {
    /// A showing's values.
    struct Draw: Equatable {
        var sigma: Float
        var rho: Float

        /// The textbook flow the attractor drew before.
        static let rest = Draw(sigma: 10, rho: 28)
    }

    static let sigmas: ClosedRange<Float> = 8...14
    /// ρ past the flow's chaotic threshold for the drawn σ, `rhoOver(sigma)`.
    static let rhoMargins: ClosedRange<Float> = 3...14
    /// The least ρ the music may take it to past the threshold.
    static let rhoFloor: Float = 1.5
    /// What the intensity's distance from a half adds to ρ, and the build to σ.
    static let rhoPerIntensity: Float = 8
    static let sigmaPerBuild: Float = 2
    /// The flow's β, which stays the textbook 8/3: the shader takes σ and ρ alone.
    static let beta: Float = 8.0 / 3
    static let easeSeconds: Float = 2.5

    /// The ρ past which the Lorenz flow with `sigma` and `beta` is chaotic: its two outer fixed
    /// points lose their stability there.
    static func rhoOver(_ sigma: Float) -> Float {
        sigma * (sigma + beta + 3) / (sigma - beta - 1)
    }

    private var random: SeededRandom
    /// A draw every showing takes in place of its own, the music left out.
    var pinned: Draw?
    private(set) var drawn = Draw.rest
    private(set) var shown = Draw.rest

    init(seed: UInt32 = 1) {
        random = SeededRandom(seed: seed ^ 0x0303_10E2)
    }

    /// A new track: the stream its showings draw from. What shows keeps its draw.
    mutating func reseed(_ seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0x0303_10E2)
    }

    /// A new showing of the attractor.
    mutating func draw() {
        func within(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + random.next() * (range.upperBound - range.lowerBound)
        }
        let sigma = within(Self.sigmas)
        drawn = Draw(sigma: sigma, rho: Self.rhoOver(sigma) + within(Self.rhoMargins))
    }

    /// Steps the values a frame: `intensity` and `build` 0 to 1.
    mutating func advance(dt: Float, intensity: Float, build: Float) {
        guard dt > 0 else { return }
        var aim = pinned ?? drawn
        if pinned == nil {
            aim.sigma = min(aim.sigma + Self.sigmaPerBuild * build, Self.sigmas.upperBound)
            aim.rho = max(
                aim.rho + Self.rhoPerIntensity * (intensity - 0.5),
                Self.rhoOver(aim.sigma) + Self.rhoFloor)
        }
        let share = SongCues.share(dt, Self.easeSeconds)
        shown.sigma += (aim.sigma - shown.sigma) * share
        shown.rho += (aim.rho - shown.rho) * share
    }

    /// For the shader: x ρ less 28, y σ less 10; 0 is the textbook flow.
    var offsets: SIMD2<Float> {
        SIMD2(shown.rho - Draw.rest.rho, shown.sigma - Draw.rest.sigma)
    }
}
