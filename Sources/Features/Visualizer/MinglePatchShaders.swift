import Choreography

/// A mingle in patches in Metal (ADR 0495, `LookMingle.Patch`), read from
/// `FlockUniforms.minglePatch`: each particle's share of the change is the mingle's share
/// moved by the snare's two-octave value noise (`SnarePartMask`) at its place, drifting, so
/// one region of the body has become the new look while another still holds the old, and the
/// front between them is uneven and wanders. A dissolve over the noise: the share `s` becomes
/// `saturate(s (1 + k) - k n)` for the noise `n` stretched to 0 to 1, which is 0 everywhere at
/// share 0 and 1 everywhere at share 1. With the weight 0 the share is the mingle's, as before.
enum MinglePatchShaders {
    /// How far the noise is stretched about its middle before it is clamped to 0 to 1: the
    /// two octaves' sum seldom leaves 0.25 to 0.75.
    static let stretch: Float = 2.5
    /// The dissolve's spread at weight 1: a region where the noise is 0 has turned by share
    /// 0.4, one where it is 1 starts at share 0.6.
    static let spread: Float = 1.5
    /// The noise's own seed, apart from the snare's and the strands'.
    static let seed = 4951

    static let source = """
        static float partNoise(float3 x, uint seed);

        // The mingle's share where particle `p` is with patches (ADR 0495): `u.mingle.x` moved
        // by a drifting noise of the place, exact at 0 and 1.
        static float mingleShareAt(float3 p, constant FlockUniforms &u) {
            float4 patches = u.minglePatch[0];
            float3 q = p * patches.y + u.minglePatch[1].xyz;
            float n = saturate(0.5 + \(stretch) * (partNoise(q, \(seed)u) - 0.5));
            float k = \(spread) * patches.x;
            return saturate(u.mingle.x * (1.0 + k) - k * n);
        }

        """
}
