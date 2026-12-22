import Choreography

/// The kick's waves in Metal (ADR 0286, 0292), read from `FlockUniforms.kickWaves`. A wave is a
/// force in the steer pass (rule 17): its front carries what it passes outward at a speed
/// `exp(-x²)` of its distance x from the front in widths, so the push is out ahead of the front
/// and back in behind it, and a free particle ends the wave's depth farther out at the speed it
/// had, which the flock's own forces then answer. The push rises from 0 as the front leaves its
/// start, so the core moves at the kick. The steer pass also lights the band at the front, a
/// glow it keeps no hit of. With Kick Wave at 0 every wave's slot is 0, so the push and the glow
/// are none and the flock moves as before.
enum FlockWaveShaders {
    /// How far the front goes, in its widths, while its move rises to 1 - 1/e.
    static let rise: Float = 0.5
    /// The most waves drawn at once: a wave crosses the flock in about a second, and at
    /// 175 BPM four kicks fall in one.
    static let drawn = 4

    /// The waves among `shocks`, the youngest `drawn` of them, as `FlockUniforms.kickWaves`
    /// holds them: each its center and its shape, a slot with none all 0.
    static func uniform(_ shocks: [Shock]) -> FlockUniforms.KickWaves {
        let waves = shocks.filter { $0.shape.w > 0 }.sorted { $0.center.w < $1.center.w }
        var slots = [SIMD4<Float>](repeating: .zero, count: 2 * drawn)
        for (index, wave) in waves.prefix(drawn).enumerated() {
            (slots[2 * index], slots[2 * index + 1]) = (wave.center, wave.shape)
        }
        return (slots[0], slots[1], slots[2], slots[3], slots[4], slots[5], slots[6], slots[7])
    }

    static let source = """
        // xyz the acceleration the kick's waves give a particle at `p`, w the speed they add
        // to it, which the speed allowance lets past the top speed. A wave of depth D crossing
        // at `pace` widths a second carries a particle at `K · exp(-x²)`, K = D · pace / √π,
        // so it moves D in all; the acceleration is that speed's change as the front passes.
        static float4 wavePush(float3 p, constant FlockUniforms &u) {
            float4 push = 0.0;
            #pragma clang loop unroll(disable)
            for (uint index = 0; index < \(drawn); index++) {
                float4 center = u.kickWaves[2 * index];
                float4 shape = u.kickWaves[2 * index + 1];
                if (shape.w <= 0.0) continue;
                float3 offset = p - center.xyz;
                float distance = length(offset);
                float across = (distance - center.w) / shape.y;
                float risen = 1.0 - exp(-center.w / (\(rise) * shape.y));
                float pace = shape.w / shape.y;
                float carried = u.kick.x * risen * shape.x * pace * \(1 / Float.pi.squareRoot());
                float bump = exp(-across * across);
                push.xyz += carried * 2.0 * across * bump * pace * offset / max(distance, 1e-4);
                push.w += carried * bump;
            }
            return push;
        }

        // The light of the band the kick's waves compress at `p`, the most of any wave's: by
        // the move's slope across the front, where it is positive.
        static float waveGlow(float3 p, constant FlockUniforms &u) {
            float glow = 0.0;
            #pragma clang loop unroll(disable)
            for (uint index = 0; index < \(drawn); index++) {
                float4 center = u.kickWaves[2 * index];
                float4 shape = u.kickWaves[2 * index + 1];
                if (shape.w <= 0.0) continue;
                float across = (length(p - center.xyz) - center.w) / shape.y;
                float risen = 1.0 - exp(-center.w / (\(rise) * shape.y));
                float slope = (1.0 - 2.0 * across * across) * exp(-across * across);
                glow = max(glow, shape.z * risen * max(slope, 0.0));
            }
            return glow;
        }

        """
}
