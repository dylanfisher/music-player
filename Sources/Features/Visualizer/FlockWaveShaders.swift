import Choreography

/// The kick's waves in Metal (ADR 0286), read from `FlockUniforms.kickWaves`. A wave moves
/// where a particle is drawn, as the thump does, not where it is: a front that moved the
/// particles themselves loosened the forms they hold (the flock's forces answer a move and
/// keep the answer), which spread hard techno's rings past their bound. Each particle is drawn
/// moved by `-a · x · exp(-x²)` of its distance x from the front in widths: in ahead of the
/// front and out behind it, so the band at the front is drawn dense, and the particle is drawn
/// where it is again once the front has passed. The move rises from 0 as the front leaves its
/// start, so the core draws in at the kick. The steer pass lights the band by the compression,
/// a glow it keeps no hit of. With Kick Wave at 0 every wave's slot is 0, the move is 0 and the
/// glow none, so the picture is as before.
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
        // How far the kick's waves move where the point `p` is drawn.
        static float3 waveShift(float3 p, constant FlockUniforms &u) {
            float3 shift = 0.0;
            for (uint index = 0; index < \(drawn); index++) {
                float4 center = u.kickWaves[2 * index];
                float4 shape = u.kickWaves[2 * index + 1];
                if (shape.w <= 0.0) continue;
                float3 offset = p - center.xyz;
                float distance = length(offset);
                float across = (distance - center.w) / shape.y;
                float risen = 1.0 - exp(-center.w / (\(rise) * shape.y));
                shift -= risen * shape.x * across * exp(-across * across) * offset
                    / max(distance, 1e-4);
            }
            return shift;
        }

        // The light of the band the kick's waves compress at `p`, the most of any wave's: by
        // the move's slope across the front, where it is positive.
        static float waveGlow(float3 p, constant FlockUniforms &u) {
            float glow = 0.0;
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
