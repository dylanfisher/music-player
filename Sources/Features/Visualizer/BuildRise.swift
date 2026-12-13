import Choreography

/// The build's rise as `FlockUniforms.pulse` holds it (ADR 0325, rule 17): over a build the
/// flock is pulled toward its center, in proportion to each particle's distance, and wound
/// about the line of sight, both growing with the rise, so the body draws in and turns faster
/// toward the drop. At the drop the rise falls to 0 and the flock's own forces spread it out
/// again. Against the kick's wave and the snare's sweep, which pass in a fraction of a second,
/// it acts over the build's bars.
enum BuildRise {
    /// The pull toward the center at a rise of 1, in its distances a second squared.
    static let gather: Float = 24
    /// The turn about the line of sight at a rise of 1, in radians a second squared, which the
    /// top speed holds to a turn of a steady pace.
    static let swirl: Float = 18

    /// The lanes for `rise` (`Direction.rise`): x the pull, y the turn, 0 for none.
    static func uniform(rise: Float) -> SIMD2<Float> {
        SIMD2(gather, swirl) * max(rise, 0)
    }

    static let source = """
        // The acceleration the build's rise gives a particle at `p`: in toward the center in
        // proportion to its distance, and around the line of sight, which `u.noteShape` holds.
        static float3 risePull(float3 p, constant FlockUniforms &u) {
            float3 view = u.noteShape.xyz;
            return -u.pulse.x * p + u.pulse.y * cross(view, p);
        }

        """
}
