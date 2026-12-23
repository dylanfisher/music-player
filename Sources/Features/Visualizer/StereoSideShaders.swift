import Choreography

/// The stereo image shown (ADR 0444, `StereoShow`) in Metal, read from `FlockUniforms.stereoSide`
/// and `stereoLight`: a panned hit's light on its side of the body, the sides' hue turned apart
/// by the width, and the hat's share and the snare's throw weighted toward their side. No force
/// of its own (rule 17): the light and the hue are drawn, and the hits move by their own forces.
/// A particle's side is soft over the whole body and bent by slow waves through it, so the
/// sides follow the form's own particles and no line divides them. With every lane 0 the steer
/// pass takes the old expressions.
enum StereoSideShaders {
    /// How sharply the side turns from one to the other across the body: tanh of this times
    /// the place along the camera's right in radii.
    static let sharpness: Float = 1.8
    /// How far the waves through the body bend the sides, in radii.
    static let bend: Float = 0.3
    /// A sparked particle's light at most, over the side's mean of 1: a few particles take most
    /// of the light, so a side sparks rather than glows as one sheet.
    static let spark: Float = 2.6

    static let source = """
        // Particle `p`'s side along the camera's right, -1 to 1 (ADR 0444): soft over the
        // body, bent by two slow waves through it.
        static float stereoSideOf(float3 p, constant FlockUniforms &u) {
            float3 q = (p - u.thrown.xyz) / \(FlockSpace.sphereRadius);
            float bent = \(bend) * (0.6 * sin(3.1 * q.y + 1.7 * q.z)
                                    + 0.4 * sin(5.3 * q.z - 2.3 * q.x + 0.7));
            return tanh(\(sharpness) * (dot(q, u.stereoSide.xyz) + bent));
        }

        static float snarePlace(float3 p, constant FlockUniforms &u);

        // Whether a hit or the stereo image reads where a particle lies: `hitPlaceOf`.
        static bool hitPlaced(constant FlockUniforms &u) {
            return u.snarePart.x > 0.0 || u.stereoSide.w != 0.0 || any(u.stereoLight != 0.0);
        }

        // Where `p` lies for the hits: x against the snare's part, y its stereo side. The steer
        // reads it from the cells (`CellForces`); the passes with few of the hits work it out.
        static float2 hitPlaceOf(float3 p, constant FlockUniforms &u) {
            return hitPlaced(u) ? float2(snarePlace(p, u), stereoSideOf(p, u)) : 0.0;
        }

        // The light a panned hit gives particle `identity` on side `side`: the left side's or the
        // right's by its side, most on the particles a hash of its number picks, 0 for none.
        static float stereoGlow(float side, uint identity, constant FlockUniforms &u) {
            if (u.stereoLight.x <= 0.0 && u.stereoLight.y <= 0.0) return 0.0;
            float toward = u.stereoLight.x * saturate(0.5 - 0.5 * side)
                + u.stereoLight.y * saturate(0.5 + 0.5 * side);
            float picked = random01(identity * 53u + 4409u);
            return toward * toward / max(u.stereoLight.x + u.stereoLight.y, 1e-4)
                * (1.0 - 0.25 * \(spark) + \(spark) * picked * picked * picked);
        }

        // A hit's weight on side `side` leaning `lean` toward its own, -1 to 1 along the camera's
        // right: more on the side it leans to, less on the other, 1 at the middle.
        static float stereoHitSide(float side, float lean) { return 1.0 + lean * side; }

        // `light` with its hue turned about the gray by the sides' turn times `side`: the
        // right one way, the left the other, the gray and the brightness kept.
        static float3 stereoTone(float3 light, float side, constant FlockUniforms &u) {
            if (u.stereoSide.w == 0.0) return light;
            float turn = u.stereoSide.w * side;
            float c = cos(turn);
            float3 k = float3(0.57735027);
            float3 turned = light * c + cross(k, light) * sin(turn) + k * dot(k, light) * (1.0 - c);
            return max(turned, 0.0);
        }

        """
}

extension FlockRenderer {
    /// The stereo image shown from `direction` (ADR 0444) along `right`, the camera's: the
    /// sides' hue turn and the light and the hits' lean, each scaled by its panel lever; none
    /// with the director off or every lever at 0, so the steer pass takes the old expressions.
    @inline(never)
    static func encodeStereoShow(
        _ uniforms: inout FlockUniforms, _ direction: Direction?, right: SIMD3<Float>
    ) {
        guard let direction, direction.stereoLight != .zero || direction.stereoTone != 0
        else { return }
        uniforms.stereoSide = SIMD4(right, direction.stereoTone)
        uniforms.stereoLight = direction.stereoLight
    }
}
