/// The melody's path in Metal (99v-c, `MelodyPath`), read from `FlockUniforms.melodyPath`: a
/// force in the steer pass (rule 17). A few percent of the particles, by their own number, are
/// pulled toward the point, each toward a place of its own in a wide ball round it, so they
/// gather in a loose cloud that follows the note, with no line and no edge. The pull is a
/// spring, weaker than the formation's, so the form keeps the rest and the path's particles
/// lean out of it. At a weight of 0 the steer pass doesn't call it, and the flock moves as
/// before.
enum FlockPathShaders {
    /// The share of the particles the path pulls.
    static let share: Float = 0.04
    /// The ball's radius round the point, in the flock's radii, and the spring's rate, 1/s².
    static let core: Float = 0.3
    static let pull: Float = 12

    static let source = """
        // The melody path's acceleration of the particle `identity` at `p`: 0 unless it is
        // among the path's share.
        static float3 melodyPathPull(float3 p, uint identity, constant FlockUniforms &u) {
            if (random01(identity * 23u + 911u) >= \(share)) return float3(0.0);
            float3 own = inBall(random01(identity * 23u + 912u), random01(identity * 23u + 913u),
                                random01(identity * 23u + 914u)) * \(core);
            return u.melodyPath.w * \(pull) * (u.melodyPath.xyz + own - p);
        }

        """
}
