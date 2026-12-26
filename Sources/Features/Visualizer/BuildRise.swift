import Choreography

/// The build's rise as `FlockUniforms.pulse` holds it (ADR 0325, rule 17): over a build the
/// flock is pulled toward a center that climbs along the camera's up with the rise
/// (`FlockUniforms.lift`), in proportion to each particle's distance from it and to a strength
/// of its own (ADR 0392), so the body is drawn in unevenly, not shrunk as one sheet, and wound
/// about the line of sight, both growing with the rise, so the body draws in, climbs in the frame and
/// turns faster toward the drop. At the drop the rise falls to 0 and the release throws the
/// flock's particles out from the center, each its own way and strength, as hard as the rise
/// had gathered it, easing out over two beats. Against the
/// kick's wave and the snare's throw, which pass in a fraction of a second, it acts over the
/// build's bars.
enum BuildRise {
    /// The pull toward the center at a rise of 1, in its distances a second squared, on a
    /// particle of the mean strength.
    static let gather: Float = 24
    /// How far from the center, along each axis at most, the point a particle is drawn to
    /// lies, in units (ADR 0392): one for a patch of the body, by where the particle is, and a
    /// little of its own.
    static let gatherAside: Float = 0.65
    static let gatherOwn: Float = 0.06
    /// The patches' length, in units: how far apart two places drawn to the same side are.
    static let gatherPatch: Float = 0.7
    /// How far the gather's strengths spread about their mean of 1 (`spreadStrength`). Its
    /// whole spread, or a point of its own a unit out, left the body no smaller after a build,
    /// since most particles are pulled weakly, and the point's spread does more of the work.
    static let gatherSpread: Float = 0.3
    /// The turn about the line of sight at a rise of 1, in radians a second squared, which the
    /// top speed holds to a turn of a steady pace.
    static let swirl: Float = 18

    /// How far the center climbs along the camera's up at a rise of 1, in units.
    static let lift: Float = 0.6

    /// The lanes for `rise` (`Direction.rise`): x the pull, y the turn, 0 for none.
    static func uniform(rise: Float) -> SIMD2<Float> {
        SIMD2(gather, swirl) * max(rise, 0)
    }

    /// The release's throw (ADR 0387): at a release of 1, a particle of strength 1 is pushed
    /// at `throwing` units a second squared along its own way, out from the center and turned
    /// aside by up to `aside` along each axis, and may pass the top speed by `throwSpeed` units
    /// a second. Its strength is `throwStrength`'s, the snare's spread (ADR 0370), so some fly
    /// far, many a little and some not at all, and the body is never scaled as one sheet: a
    /// push of every particle alike read as a zoom. Against a top speed of 0.45, a strong
    /// particle flies out across the sphere within a beat.
    static let throwing: Float = 10
    static let throwSpeed: Float = 1.5
    static let aside: Float = 1

    /// The lane for `release` (`Direction.release`), the drop's `number`th: x the push, y the
    /// speed past the top, w the number, which picks its strengths and ways; 0 for none. One
    /// that takes the outer shell alone is `ReleaseShell.lane`'s.
    static func release(_ release: Float, number: UInt32) -> SIMD4<Float> {
        guard release > 0 else { return .zero }
        return SIMD4(throwing * release, throwSpeed * release, 0, Float(number % 4096))
    }

    /// The lane for the center the rise gathers to and the release throws from: `up`, the
    /// camera's, times `lift` and the rise, or the release while it is larger, so the throw
    /// starts where the build left the body and the center comes down as it eases out; w the
    /// drops' releases before this build's, `releases`, which picks the gather's strengths.
    static func center(rise: Float, release: Float, up: SIMD3<Float>, releases: UInt32)
        -> SIMD4<Float>
    {
        SIMD4(up * lift * min(max(rise, release, 0), 1), Float(releases % 4096))
    }

    static let source = """
        // The side of the center the patch of the body at `p` is drawn to, -1 to 1 on each axis,
        // smooth over the place, so neighbors go together and the body gathers in folds: with a
        // point of each particle's own it went to an even cloud. Along each axis a smoothed
        // triangle wave across its own way, picked by the build's `number`, not a sine, for the
        // reason `throwStrength` gives.
        static float3 gatherPatch(float3 p, uint number) {
            uint seed = number * 6151u + 71u;
            float3 at = float3(dot(p, normalize(throwTurn(seed) + 1e-3)),
                               dot(p, normalize(throwTurn(seed + 1u) + 1e-3)),
                               dot(p, normalize(throwTurn(seed + 2u) + 1e-3)));
            float3 tip = abs(2.0 * fract(at / \(gatherPatch) + random3(seed + 3u)) - 1.0);
            return 2.0 * tip * tip * (3.0 - 2.0 * tip) - 1.0;
        }

        // The acceleration the build's rise gives particle `identity` at `p`: in toward the
        // climbing center in proportion to its distance and to its own strength (ADR 0392), and
        // around the line of sight, which `u.noteShape` holds.
        static float3 risePull(float3 p, uint identity, constant FlockUniforms &u) {
            float3 view = u.noteShape.xyz;
            float3 from = p - u.lift.xyz;
            uint number = uint(u.lift.w);
            float strength = spreadStrength(p, identity, number * 7883u + 31u, \(gatherSpread));
            float3 own = \(gatherAside) * gatherPatch(p, number)
                + \(gatherOwn) * throwTurn(identity * 53u + number * 3001u);
            return -u.pulse.x * strength * (from - own) + u.pulse.y * cross(view, from);
        }

        // The release's throw on particle `identity` at `p` (ADR 0387): xyz its push, out from
        // the climbed center and turned aside its own way, w the speed it may add past the top
        // speed; each particle its own strength.
        static float4 releaseThrow(float3 p, uint identity, constant FlockUniforms &u) {
            uint number = uint(u.release.w);
            float3 out = p - u.lift.xyz;
            float3 way = out / max(length(out), 1e-4)
                + \(aside) * throwTurn(identity * 43u + number * 5003u);
            float strength = throwStrength(p, identity, number * 7907u + 13u);
            return float4(u.release.x * strength * way, u.release.y * strength * length(way));
        }

        """
}
