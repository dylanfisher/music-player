import Choreography

/// The snare's throw with a spread (ADR 0430, `snareAxis.w` above 0): the share along the
/// throw's way and its fan falls as the spread grows, and each particle's own turn aside grows,
/// so at the whole spread every particle is thrown its own way, a little every way at once, and
/// no part of the push is along one way. A spread of 0 takes `SnareThrow`'s own path, as
/// before ADR 0430, so the default throw is bit for bit the old one.
enum SnareSpread {
    /// How much the turn aside grows at the whole spread, over `SnareThrow.aside`.
    static let wholeAside: Float = 1

    static let source = """
        // The way of the snare's throw for particle `p`, turned aside by its own `aside`, with
        // the throw's spread in `u.snareAxis.w`, 0 to 1 (ADR 0430).
        static float3 sprayWay(float3 p, float3 aside, constant FlockUniforms &u) {
            float spread = u.snareAxis.w;
            float3 along = u.snareWay.xyz
                + \(SnareThrow.fan) * dot(p, u.snareAxis.xyz) / \(FlockSpace.sphereRadius)
                    * u.snareAxis.xyz;
            return (1.0 - spread) * along + (\(SnareThrow.aside) + \(wholeAside) * spread) * aside;
        }

        """
}
