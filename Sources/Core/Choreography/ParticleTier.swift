/// How many particles a Mac draws when the panel's Particles is Device tier (ADR 0248, ADR
/// 0251). A count picked in the panel is drawn as picked; this is only the default, the most
/// that holds 120 frames a second at the screen's own size. Apple silicon scales with its
/// GPU's cores and generation, 2,000,000 on an M1 Max, which holds them at its 3456×2234; any other GPU, such as the 2015 MacBook
/// Pro's Iris, keeps 150,000.
package enum ParticleTier {
    package static let otherGPU = 150_000
    static let appleBase = 2_000_000
    /// The M1 Max's GPU cores, which draw `appleBase`.
    static let baseCores = 32
    /// The cores taken for an Apple GPU that doesn't say: a base M1's. Too many particles
    /// late-frames every frame, while a pick of more in the panel is one click, so an
    /// unreadable Max gets the least that is safe (ADR 0251).
    package static let unknownCores = 8
    /// The most it picks: 5,000,000 would take an M5 Max some 8.6 ms a frame at 5120×2880,
    /// by the M1 Max's 21.5 ms over the M5 Max's 2.5 times its speed.
    package static let most = 4_000_000

    /// How much faster than an M1's a core of each generation draws the flock, from the
    /// clips: an M1 Max draws 1M in its hardest state at 1920×1080 in 6.9 ms; an M5 Max drew
    /// 1.25M at 5120×2880 in 6.15 ms.
    private static func speed(generation: Int) -> Double {
        switch generation {
        case ...7: 1
        case 8: 1.15
        case 9: 1.5
        default: 2
        }
    }

    /// The default for an Apple GPU of `generation` with `cores`, nil when not known, or for
    /// another GPU when `generation` is nil: `appleBase` times the generation's speed times
    /// the cores over the M1 Max's, since the frame's cost is all but proportional to the
    /// particles, rounded down to one of the panel's counts.
    package static func count(generation: Int?, cores: Int?) -> Int {
        guard let generation else { return otherGPU }
        let scale =
            speed(generation: generation) * Double(cores ?? unknownCores) / Double(baseCores)
        let wanted = min(Int(Double(appleBase) * scale), most)
        return ParticleChoice.allCases.compactMap(\.count).filter { $0 <= wanted }.max()
            ?? otherGPU
    }
}
