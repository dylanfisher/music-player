/// Fine structure at high counts (ADR 0416). Past `FlockRenderer.grainCount` particles the
/// strands, sheets and shells a look draws are as thick as at that count, each particle an
/// eighth as bright at eight times it, so they merge into felt. The wander that thickens them
/// shrinks with the count instead: the particles' jitter by `jitter` of the lever toward the
/// square root of `grainCount` over the count, and the formations' pull stiffens by the
/// inverse of `formation`'s share. The settling density, which sets the body's size, and the
/// field forms' girth, whose scale moved the shape kernels' rounding at 1, are left alone.
enum FineStructure {
    /// Each part's share of the lever. The formations' at its whole thinned a calm sheet's body
    /// to a third of the frame from a half.
    static let jitter: Float = 1
    static let formation: Float = 0.5

    /// The uniform for `count` particles at Fine Structure `lever`: x the share of their
    /// jitter the particles keep, y what the formations' pull is multiplied by; z and w unused.
    /// At `grainCount` or fewer, (1, 1, 0, 0) exactly.
    static func uniform(count: Float, lever: Float) -> SIMD4<Float> {
        let reach = 1 - min(1, FlockRenderer.grainCount / count).squareRoot()
        func kept(_ part: Float) -> Float { 1 - lever * part * reach }
        return SIMD4(kept(jitter), 1 / kept(formation), 0, 0)
    }
}
