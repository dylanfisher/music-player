import Choreography

/// A mingle in patches in Metal (ADR 0495, `LookMingle.Patch`), read from
/// `FlockUniforms.minglePatch`: each particle's share of the change is the mingle's share
/// moved by the snare's two-octave value noise (`SnarePartMask`) at its place, drifting, so
/// one region of the body has become the new look while another still holds the old, and the
/// front between them is uneven and wanders. A dissolve over the noise: the share `s` becomes
/// `saturate(s (1 + k) - k n)` for the noise `n` stretched to 0 to 1, which is 0 everywhere at
/// share 0 and 1 everywhere at share 1. With the weight 0 the share is the mingle's, as before.
///
/// The new look assembles (ADR 0553): the noise is lower where the flock is crowded, so it
/// gathers there first and the sparse places leave last, and it is drawn out along the lines the
/// old and the new look have, a column, a ring, a sheet, so one strand turns after another.
enum MinglePatchShaders {
    /// How far the noise is stretched about its middle before it is clamped to 0 to 1: the
    /// two octaves' sum seldom leaves 0.25 to 0.75.
    static let stretch: Float = 2.5
    /// The dissolve's spread at weight 1: a region where the noise is 0 has turned by share
    /// 0.4, one where it is 1 starts at share 0.6.
    static let spread: Float = 1.5
    /// The noise's own seed, apart from the snare's and the strands'.
    static let seed = 4951

    /// How much finer the noise is across the strands than the patches' own scale, and what is
    /// left of it along them.
    static let across: Float = 2.2
    static let along: Float = 0.3
    /// How far the crowding moves the noise, and the crowding, against the settling density,
    /// it runs over.
    static let gathers: Float = 0.55
    static let crowds: ClosedRange<Float> = 0.25...1.8

    static let source = """
        static float partNoise(float3 x, uint seed);

        // `p` with the way along each strand of the looks' formations drawn in: a sheet's plane,
        // a line's or a column's length, a ring's round; with none, along the axis.
        static float3 strandPlace(float3 p, constant FlockUniforms &u) {
            float3 a = u.axis.xyz;
            float3 b = sideOf(a);
            float3 local = float3(dot(p, a), dot(p, b), dot(p, cross(a, b)));
            float4 form = max(u.form, 0.0);
            float sum = form.x + form.y + form.z + form.w;
            float3 line = \(across) * float3(\(along) * local.x, local.yz);
            float3 sheet = \(across) * float3(local.x, \(along) * local.yz);
            float3 ring = \(across)
                * float3(local.x, length(local.yz), \(along) * local.y);
            float3 free = float3(\(along) * local.x, 1.3 * local.yz);
            float3 formed = (form.x * sheet + (form.y + form.w) * line + form.z * ring)
                / max(sum, 1e-3);
            return mix(free, formed, sum / (sum + 0.5));
        }

        // The mingle's share where particle `p` is with patches (ADR 0495): `u.mingle.x` moved
        // by a drifting noise of the place, exact at 0 and 1.
        // `crowd` is the density there against the settling density.
        static float mingleShareAt(float3 p, float crowd, constant FlockUniforms &u) {
            float4 patches = u.minglePatch[0];
            float3 place = patches.w > 0.0 ? mix(p, strandPlace(p, u), patches.w) : p;
            float3 q = place * patches.y + u.minglePatch[1].xyz;
            float n = saturate(0.5 + \(stretch) * (partNoise(q, \(seed)u) - 0.5));
            n = saturate(n + \(gathers) * patches.z
                * (1.0 - 2.0 * smoothstep(\(crowds.lowerBound), \(crowds.upperBound), crowd)));
            float k = \(spread) * patches.x;
            return saturate(u.mingle.x * (1.0 + k) - k * n);
        }

        """
}
