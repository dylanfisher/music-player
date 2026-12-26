import Choreography
import Foundation

/// The one body the flock is while someone speaks (ADR 0598, `SpokenWord`), read from
/// `FlockUniforms.spoken`: a force in the steer pass (rule 17). Each particle has a depth of its own
/// in a tall, soft body that bends and leans, and is drawn to that depth and no further, so where it
/// goes on it is the flock's to say, and the texture runs on through the body. What is outside comes
/// in harder than what is inside goes out. The words run up its surface as slow swellings, uneven
/// round it. A few particles take no part. With an amount of 0 it adds nothing.
enum SpokenBodyShaders {
    /// How fast a particle is drawn to its depth from a body's radius off, in body radii a second,
    /// and how fast it takes that; and the share of both that lets it out.
    static let pace: Float = 4
    static let grip: Float = 14
    static let outward: Float = 0.7
    /// The share that takes no part.
    static let strays: Float = 0.04
    /// How far the surface swells and sinks with no words, and with them, as a share of its radius.
    static let still: Float = 0.12
    static let moved: Float = 0.45
    /// What the light is multiplied by in a pause and in the hollows between the swellings, and how
    /// much each swelling gains.
    static let hushed: Float = 0.6
    static let said: Float = 1.1

    static let source = """
        // The swellings that go up the spoken body as the words come, each side its own, about -1 to
        // 1, at a place in its radii.
        static float spokenWave(float3 at, constant FlockUniforms &u) {
            return organicWave(1.5 * at - float3(0.0, 0.8 * u.spoken[0].w, 0.0), 0.0, 1.3);
        }

        // `light` as the words light the body: each swelling, and less in a pause.
        static float3 spokenLight(float3 light, float3 p, constant FlockUniforms &u) {
            if (!steerSeldom || u.spoken[1].w <= 0.0) return light;
            float wave = spokenWave((canvasIn(p, u) - u.thrown.xyz) / u.spoken[0].y, u);
            float lit = \(hushed) + u.spoken[1].z * \(said) * smoothstep(-0.5, 0.7, wave);
            return light * mix(1.0, lit, u.spoken[1].w);
        }

        // The spoken body's acceleration of the particle `identity` at `p` moving at `v`.
        static float3 spokenPull(float3 p, float3 v, uint identity, constant FlockUniforms &u) {
            float amount = u.spoken[1].w;
            if (amount <= 0.0 || random01(identity * 53u + 2101u) < \(strays)) return float3(0.0);
            float height = u.spoken[0].x, radius = u.spoken[0].y;
            float3 q = canvasIn(p, u) - u.thrown.xyz;
            float up = clamp(q.y / height, -1.3, 1.3);
            // It leans the more the higher up, and its middle bows the other way.
            float rise = 0.5 * (up + 1.0);
            float2 lean = u.spoken[1].xy;
            float2 bowed = u.spoken[0].z * float2(0.8, 0.6) * (1.0 - up * up);
            float3 across = float3(q.x - lean.x * rise * rise - bowed.x, 0.0,
                                   q.z - lean.y * rise * rise - bowed.y);
            float3 at = float3(across.x, q.y, across.z) / radius;
            float wave = spokenWave(at, u);
            float slow = organicWave(1.1 * at + 7.0, 0.05 * u.motion.w, 0.4);
            float swell = 1.0 + \(still) * slow + \(moved) * u.spoken[1].z * wave;
            // Narrower toward the top than a ball is, so it stands.
            float wide = radius * max(swell, 0.4) * (1.0 - 0.28 * up);
            float3 out = float3(across.x / wide, q.y / height, across.z / wide);
            float depth = length(out);
            float own = pow(random01(identity * 53u + 2102u), 0.45);
            float off = depth - own;
            float3 way = float3(out.x / wide, out.y / height, out.z / wide);
            way /= max(length(way), 1e-4);
            float pace = clamp(off, -0.6, 1.0) * \(pace) * radius;
            float share = off > 0.0 ? 1.0 : \(outward);
            return amount * \(grip) * share * (-pace - dot(canvasIn(v, u), way)) * way
                * smoothstep(0.0, 0.12, abs(off));
        }

        // What the voice's figure, the stereo image and the spoken body add.
        static float3 sidePulls(float3 p, float3 v, uint identity, constant FlockUniforms &u) {
            float3 pulls = voicePull(p, identity, u) + stereoPull(p, identity, u);
            if (steerSeldom && u.spoken[1].w > 0.0) pulls += spokenPull(p, v, identity, u);
            return pulls;
        }

        """

    /// How much of half the frame's height the body may stand, and the least of its own size that
    /// makes it.
    static let fits: Float = 0.8
    static let leastSize: Float = 0.5

    /// `frame` in the uniforms, its lengths in the world's, shrunk toward what `pose`'s camera sees
    /// whole when it looks at the body's middle.
    static func encode(
        _ uniforms: inout FlockUniforms, _ frame: SpokenWord.Frame?, seenBy pose: CameraRig.Pose?
    ) {
        guard let frame, frame.amount > 0 else { return }
        var sphere = FlockRenderer.sphereRadius
        if let pose {
            // Its near side is seen the largest.
            let away = max(pose.camera.distance - frame.radius * sphere, 0)
            let seen = away * tan(pose.fieldOfView / 2)
            sphere *= min(max(fits * seen / (frame.height * sphere), leastSize), 1)
        }
        uniforms.spoken = (
            SIMD4(frame.height * sphere, frame.radius * sphere, frame.bow * sphere, frame.run),
            SIMD4(frame.lean.x * sphere, frame.lean.y * sphere, frame.stir, frame.amount)
        )
    }
}
