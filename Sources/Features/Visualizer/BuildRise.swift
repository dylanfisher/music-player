import Choreography

/// The build's rise as `FlockUniforms.pulse` holds it (ADR 0325, rule 17): over a build the
/// flock is pulled toward a center that climbs along the camera's up with the rise
/// (`FlockUniforms.lift`), in proportion to each particle's distance from it, and wound about
/// the line of sight, both growing with the rise, so the body draws in, climbs in the frame and
/// turns faster toward the drop. At the drop the rise falls to 0 and the release throws the flock out from
/// the center, as hard as the rise had gathered it, easing out over two beats. Against the
/// kick's wave and the snare's sweep, which pass in a fraction of a second, it acts over the
/// build's bars.
enum BuildRise {
    /// The pull toward the center at a rise of 1, in its distances a second squared.
    static let gather: Float = 24
    /// The turn about the line of sight at a rise of 1, in radians a second squared, which the
    /// top speed holds to a turn of a steady pace.
    static let swirl: Float = 18

    /// How far the center climbs along the camera's up at a rise of 1, in units.
    static let lift: Float = 0.6

    /// The lanes for `rise` (`Direction.rise`): x the pull, y the turn, 0 for none.
    static func uniform(rise: Float) -> SIMD2<Float> {
        SIMD2(gather, swirl) * max(rise, 0)
    }

    /// The release's throw out from the center at a release of 1, in units a second squared,
    /// and the speed it may add past the top speed, in units a second: against a top speed of
    /// 0.45, a gathered flock flies out across the sphere within a beat.
    static let throwing: Float = 10
    static let throwSpeed: Float = 1.5

    /// The lane for `release` (`Direction.release`): x the throw, y the speed past the top.
    static func release(_ release: Float) -> SIMD4<Float> {
        let size = max(release, 0)
        return SIMD4(throwing * size, throwSpeed * size, 0, 0)
    }

    /// The lane for the center the rise gathers to and the release throws from: `up`, the
    /// camera's, times `lift` and the rise, or the release while it is larger, so the throw
    /// starts where the build left the body and the center comes down as it eases out.
    static func center(rise: Float, release: Float, up: SIMD3<Float>) -> SIMD4<Float> {
        SIMD4(up * lift * min(max(rise, release, 0), 1), 0)
    }

    static let source = """
        // The acceleration the build's rise gives a particle at `p`: in toward the climbing
        // center in proportion to its distance, and around the line of sight, which
        // `u.noteShape` holds.
        static float3 risePull(float3 p, constant FlockUniforms &u) {
            float3 view = u.noteShape.xyz;
            float3 from = p - u.lift.xyz;
            return -u.pulse.x * from + u.pulse.y * cross(view, from);
        }

        // The release's throw at `p`, out from the climbed center.
        static float3 releaseThrow(float3 p, constant FlockUniforms &u) {
            float3 out = p - u.lift.xyz;
            return u.release.x * out / max(length(out), 1e-4);
        }

        """
}
