import Choreography

/// The voice's figure in Metal (99w4b, `VoiceFigure`), read from `FlockUniforms.voice` and
/// `voiceShape`: a force in the steer pass (rule 17). A share of the particles, by their own
/// number and apart from the melody path's, is pulled toward a place of its own in a ball
/// round the voice's point, so they gather in a loose cloud with no edge. The ball's radius is
/// `voiceShape.x`, swollen by the syllables; each particle's place breathes in and out at the
/// vibrato's 6 Hz, by `voiceShape.y`, at a phase of its own, so the cloud shimmers. At a
/// weight of 0 the steer pass doesn't call it, and the flock moves as before.
enum FlockVoiceShaders {
    /// The share of the particles the voice pulls.
    static let share: Float = 0.12
    /// The ball's radius round the point, in the flock's radii, before the syllables swell it,
    /// how much a full syllable swells it, and the spring's rate, 1/s².
    static let core: Float = 0.3
    static let swell: Float = 0.6
    static let pull: Float = 12
    /// How far a full vibrato moves each particle's place in and out, as a share of it, and
    /// at what rate, Hz.
    static let shimmer: Float = 0.25
    static let shimmerHz: Float = 6

    /// What the light is multiplied by away from a voice's part, and at it.
    static let dimmed: Float = 0.75
    static let lifted: Float = 3
    static let lightFall: Float = 6

    static let source = """
        // The voice figure's acceleration of the particle `identity` at `p`: 0 when it is off
        // or unless it is among the figure's share.
        static float3 voicePull(float3 p, uint identity, constant FlockUniforms &u) {
            if (!steerSeldom || u.voice.w <= 0.0 || random01(identity * 29u + 1301u) >= \(share)) return float3(0.0);
            float3 own = inBall(random01(identity * 29u + 1302u), random01(identity * 29u + 1303u),
                                random01(identity * 29u + 1304u)) * u.voiceShape.x;
            float phase = random01(identity * 29u + 1305u) + \(shimmerHz) * u.motion.w;
            float breathe = 1.0 + u.voiceShape.y * sin(6.2831853 * phase);
            return u.voice.w * \(pull) * (u.voice.xyz + own * breathe - p);
        }

        // `light` round a voice's part: along it the light gains, the more the further out, and the
        // rest dims.
        static float3 voiceLight(float3 light, float3 p, constant FlockUniforms &u) {
            if (!steerSeldom || u.voiceShape.w <= 0.0) return light;
            float3 q = canvasIn(p, u) - u.voiceLit[0].xyz;
            float3 half3 = u.voiceLit[1].xyz;
            float along = clamp(dot(q, half3) / max(dot(half3, half3), 1e-4), -0.6, 1.2);
            float off = length(q - along * half3) / u.reach.x;
            float near = exp(-\(lightFall) * off * off) * smoothstep(-0.6, 0.3, along);
            return light * mix(1.0, mix(\(dimmed), \(lifted), near), u.voiceShape.w);
        }

        """
}

extension FlockRenderer {
    /// The voice's figure from `direction` under the panel's Voice figure, none with the
    /// director off. Out of `makeUniforms`'s frame, which a test's stack holds whole.
    @inline(never)
    static func encodeVoice(
        _ uniforms: inout FlockUniforms, _ direction: Direction?, lever: Float,
        lit: (middle: SIMD3<Float>, half: SIMD3<Float>)? = nil
    ) {
        guard let direction, lever > 0 else { return }
        uniforms.voiceShape.w = lit == nil ? 0 : direction.voiceLead * min(lever, 1)
        if let lit, uniforms.voiceShape.w > 0 {
            uniforms.voiceLit = (SIMD4(lit.middle, 0), SIMD4(lit.half, 0))
        }
        uniforms.voiceLit.0.w =
            VoicePuffShaders.room * uniforms.reach.x * direction.voicePuffs.room
        guard direction.voice.w > 0 else { return }
        let (point, shape) = (direction.voice, direction.voiceShape)
        uniforms.voice = SIMD4(
            point.x * sphereRadius, point.y * sphereRadius, point.z * sphereRadius,
            point.w * lever)
        uniforms.voiceShape = SIMD4(
            FlockVoiceShaders.core * (1 + FlockVoiceShaders.swell * shape.x) * sphereRadius,
            FlockVoiceShaders.shimmer * shape.y, 0, uniforms.voiceShape.w)
    }
}
