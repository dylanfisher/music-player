/// The kick's wave in Metal (ADR 0286), which `steerParticles` calls for a shock whose
/// `shape.w` flags it. A wave doesn't accelerate what it passes: under the speed limit a push
/// the size of the top speed would be clipped away. It moves the particle itself, by the
/// change of a displacement shaped as a Gaussian of its distance from the front, so the
/// particle goes out as the front comes, back as it leaves, and ends where it started: a
/// compression that crosses the flock and releases behind it. Nothing calls it with Kick Wave
/// at 0, so the flock moves as before.
enum FlockWaveShaders {
    static let source = """
        // The velocity a kick's wave carries a particle at, `offset` from its start and
        // `across` front widths ahead of its front, where `shell` is the front's Gaussian
        // there. Within a width of the start it fades in, so the centre doesn't empty.
        static float3 waveCarry(Shock shock, float3 offset, float distance, float across,
                                float shell) {
            float3 outward = offset / max(distance, 1e-4);
            float start = saturate(distance / shock.shape.y);
            return shock.shape.x * 2.0 * across * shell * start * outward;
        }

        """
}
