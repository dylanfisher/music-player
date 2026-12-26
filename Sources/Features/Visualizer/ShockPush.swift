/// What the shocks' shells push in the steer pass (rule 17). An orb's shock pushes what its
/// shell passes straight out along the line from its start. A burst's (ADR 0391) passes the
/// whole flock from a point near the center and pushes each particle with a strength and a way
/// of its own, the release's spread (ADR 0387), so some fly far, many a little and a band of
/// the body barely moves: the same push out for every particle dilated the body as one sheet,
/// which read as a zoom.
enum ShockPush {
    /// How far a burst turns a particle's way aside at most, along each axis.
    static let aside: Float = 1
    /// How far a burst's strengths spread about their mean of 1 (`spreadStrength`): the whole
    /// spread sent the strong particles past the top speed, which cut the push out to a third,
    /// and at 0.3 the strongest reached the grid's edge faster than its brake slows them.
    static let spread: Float = 0.15

    static let source = """
        // The way shock `shock` pushes particle `identity` at `p`, `out` the unit way from its
        // start: `out` for an orb's shock, and for a burst's (`shape.w` below 0, less its
        // number and 1) turned aside its own way and scaled by its own strength.
        static float3 shockWay(Shock shock, float3 out, float3 p, uint identity) {
            if (shock.shape.w >= 0.0) return out;
            uint number = uint(-shock.shape.w);
            float3 way = out + \(aside) * throwTurn(identity * 47u + number * 4001u);
            return way * spreadStrength(p, identity, number * 7901u + 29u, \(spread));
        }

        // The acceleration the shocks' shells give particle `identity` at `p`; `hit` is raised
        // by their light. A kick's wave (`shape.w` above 0) pushes in `waveAt` instead.
        static float3 shockPush(
            float3 p, uint identity, constant Shock *shocks, thread float &hit
        ) {
            float3 pushed = 0.0;
            #pragma clang loop unroll(disable)
            for (uint index = 0; index < shockCount; index++) {
                // Those there are come first (`shellsFirst`).
                if (shocks[index].shape.z <= 0.0) break;
                Shock shock = shocks[index];
                float3 offset = p - shock.center.xyz;
                float distance = length(offset);
                float across = (distance - shock.center.w) / shock.shape.y;
                float shell = exp(-across * across);
                pushed += shock.shape.x * shell
                    * shockWay(shock, offset / max(distance, 1e-4), p, identity);
                hit = max(hit, shock.shape.z * shell);
            }
            return pushed;
        }

        """
}
