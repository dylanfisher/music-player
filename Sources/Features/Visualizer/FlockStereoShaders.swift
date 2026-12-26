import Choreography

/// The stereo sides in Metal (ADR 0322), read from `FlockUniforms.stereoSides` and `stereoPan`:
/// a force in the steer pass (rule 17). Each particle belongs, by its own number, to one of the
/// three band groups the analysis reads a pan of, and is pushed along the camera's right toward
/// the side its group is panned to, so a hard-panned hat draws a third of the flock its way;
/// and a mix wider than a usual master's pushes the flock's two sides apart along the same
/// line, each particle away from the middle by a push that levels off a radius out, so it never
/// grows with the distance and the bound's pull holds the flock in the sphere. At a push of 0
/// the steer pass doesn't call it, and the flock moves as before.
enum FlockStereoShaders {
    /// The push at a pan of 1, in the flock's radii a second squared: about a third of a radius
    /// against the formation's pull at its default.
    static let push: Float = 14
    /// The share of `push` that pushes the sides apart for each unit of width over a usual
    /// master's, at most `push` itself.
    static let apartPerWidth: Float = 2

    static let source = """
        // The stereo sides' acceleration of the particle `identity` at `p`, 0 when off.
        static float3 stereoPull(float3 p, uint identity, constant FlockUniforms &u) {
            if (!steerSeldom || u.stereoSides.w <= 0.0) return float3(0.0);
            float3 right = u.stereoSides.xyz;
            float group = random01(identity * 31u + 1501u) * 3.0;
            float pan = group < 1.0 ? u.stereoPan.x : (group < 2.0 ? u.stereoPan.y : u.stereoPan.z);
            return right * (u.stereoSides.w * pan + u.stereoPan.w * tanh(dot(p, right) / u.bounds.x));
        }

        \(StereoSideShaders.source)
        """
}

extension FlockRenderer {
    /// The stereo sides from `direction`, which the panel's Stereo pulls the sides scaled,
    /// along `right`, the camera's; none with the director off, a mono image or the lever at
    /// 0, so the steer pass skips them. Out of `makeUniforms`'s frame, which a test's stack
    /// holds whole.
    @inline(never)
    static func encodeStereoSides(
        _ uniforms: inout FlockUniforms, _ direction: Direction?, right: SIMD3<Float>
    ) {
        guard let sides = direction?.stereoSides, sides != .zero else { return }
        uniforms.stereoSides = SIMD4(right, FlockStereoShaders.push * sphereRadius)
        uniforms.stereoPan = SIMD4(
            sides.x, sides.y, sides.z,
            min(FlockStereoShaders.apartPerWidth * sides.w, 1) * FlockStereoShaders.push
                * sphereRadius)
    }
}
