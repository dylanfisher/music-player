import Choreography

extension FlockRenderer {
    /// Flock Order (ADR 0469): the steer pass's alignment and noise moved toward the flock's
    /// transition, after the swarm's values are in, and the lever itself, for the order
    /// against the flow (ADR 0480). At 0 the uniforms are left as they are.
    func encodeFlockOrder(_ uniforms: inout FlockUniforms, t: DirectedTuning) {
        let lever = t.float(.flockOrder)
        guard lever > 0 else { return }
        let swarm = direction?.swarm ?? self.swarm
        // The cells look sets the low noise and the alignment its cells stream on (ADR 0275),
        // which the transition's higher noise would undo: the lever gives way by its weight too.
        let cells = min(max(direction?.look.shape.cells ?? 0, 0), 1)
        let foam = SwarmPhysics.foamShare(species: swarm.species)
        (uniforms.steer.x, uniforms.order.x) = FlockOrder.lifted(
            alignment: uniforms.steer.x, multiplier: 1 + uniforms.order.y,
            noise: uniforms.order.x, share: swarm.noise, lever: lever,
            particles: particleCount, flow: uniforms.steer.w,
            foam: 1 - (1 - foam) * (1 - cells))
        uniforms.localOrder.y = lever * (1 - foam)
    }
}

/// Order against the flow (plan entry 6, step 4, ADR 0480). With the flow on, every cell moves
/// with the current, so a cell's own agreement reads as ordered everywhere and the noise is one
/// value everywhere. Under Flock Order the steer pass reads the flow at four points a radius of
/// the flow's scale around a particle: where they agree, a current, its noise falls, and where
/// they don't, an eddy or a slack, it rises, so streams lock in a current and boil in an eddy;
/// and Local Order reads a cell's agreement against their mean, so a stream inside the current
/// still counts. The flow is the analytic one, not the flock's own mean motion: read from the
/// density grid's mip, the lock fed itself and ordered the whole flock. The agreement is worked
/// out once a cell, in the gradient's pass, whose fourth channel carries it to the steer: it
/// turns over the flow's scale, many cells.
enum FlockOrderShaders {
    /// The flow's coherence over the four points, the length of their sum over the sum of their
    /// lengths, at its median over the ball at the default Flow Scale, and the spread from it
    /// that halves or doubles the noise at Flock Order 1: its 10th and 90th centiles are about
    /// 0.5 and 0.85.
    static let medianCoherence: Float = 0.72
    static let doubling: Float = 0.15

    static let source = """
        constant float flockOrderMedian = \(medianCoherence);
        constant float flockOrderDoubling = \(doubling);

        // ABC flow, divergence free, so it stirs the flock without bunching it; its phases
        // drift so the stirring never settles. Its large-scale part, less its mean over the
        // unit ball, so it doesn't carry the whole flock off center: the mean of sin(kx + φ)
        // there is sin φ · 3(sin k − k cos k)/k³, and of cos(kx + φ), cos φ times the same.
        static float3 flowAt(float3 p, float t, float k) {
            // Each multiply-add written as `fma`, so every steer kernel rounds it alike. Left to
            // the compiler, a kernel fused them or not by what else it compiled, so two kernels
            // stepping the same particles parted by an ulp here, and the gap grew (ADR 0282).
            float3 phase = float3(0.11, 0.07, 0.05) * t;
            float3 v = float3(sin(fma(p.z, k, phase.x)) + cos(fma(p.y, k, phase.y)),
                              sin(fma(p.x, k, phase.z)) + cos(fma(p.z, k, phase.x)),
                              sin(fma(p.y, k, phase.y)) + cos(fma(p.x, k, phase.z)));
            float ballMean = 3.0 * (sin(k) - k * cos(k)) / (k * k * k);
            v = fma(float3(-ballMean),
                    float3(sin(phase.x) + cos(phase.y), sin(phase.z) + cos(phase.x),
                           sin(phase.y) + cos(phase.z)),
                    v);
            float3 r = fma(p.yzx, float3(4.3), float3(1.7, 0.3, 2.9));
            float3 w = float3(sin(r.z - phase.y) + cos(r.y + phase.z),
                              sin(r.x - phase.x) + cos(r.z + phase.y),
                              sin(r.y - phase.z) + cos(r.x + phase.x));
            return fma(float3(0.15), w.zxy, v) * (1.0 / 2.3);
        }

        // How far from a point the four its flow's agreement is read at lie, along each axis,
        // as a turn of the flow's waves; and the cosine of it.
        constant float flowTurn = 0.577;
        constant float flowTurned = 0.838;

        // How well the flow agrees around `q`: the length of the sum of the flow at four points
        // around it over the sum of their lengths.
        static float flowAgreement(float3 q, constant FlockUniforms &u) {
            float reach = flowTurn / max(u.flock.y, 0.1);
            float3 sum = 0.0;
            float lengths = 0.0;
            for (int i = 0; i < 4; i++) {
                float3 corner = float3(i & 1 ? 1.0 : -1.0, i & 2 ? 1.0 : -1.0,
                                       (i == 1 || i == 2) ? 1.0 : -1.0);
                float3 f = flowAt(q + reach * corner, u.motion.w, u.flock.y);
                sum += f;
                lengths += length(f);
            }
            return length(sum) / max(lengths, 1e-4);
        }

        // `flowAgreement` at the middle of a density `cell`; 0, unread, without Flock Order.
        static float cellAgreement(float3 cell, constant FlockUniforms &u) {
            if (u.localOrder.y <= 0.0 || u.steer.w <= 0.0) return 0.0;
            // The density grid is moved by u.gridShift, so its cell's center lies that far back.
            float3 center = canvasOut(((cell - u.gridShift.xyz + 0.5) / u.grid.x * 2.0 - 1.0)
                                      * u.grid.z, u);
            return flowAgreement(center, u);
        }

        // What a particle's noise is multiplied by: under Flock Order, by how well the flow
        // agrees around it, `coherent`, and Local Order's measure of how well its cell agrees, 1
        // in a stream and near 0 in a boil, against the `flow` there. Where the flock is thin a
        // particle mostly reads itself, so its cell counts as half agreed.
        static float localOrderGain(float3 flowing, float3 w, float3 mean, float density,
                                    float settle, float coherent, constant FlockUniforms &u) {
            float gain = 1.0;
            float3 current = 0.0;
            if (u.localOrder.y > 0.0 && u.steer.w > 0.0) {
                gain = exp2(u.localOrder.y * (flockOrderMedian - coherent) / flockOrderDoubling);
                // The mean of the flow at those four points: their waves either way of the
                // particle add up to those at it, `flowing`, lowered by the cosine of the way
                // between. The flow's small ripples, a seventh of it, are lowered as the rest.
                current = u.localOrder.y * flowTurned * u.bounds.w * flowing;
            }
            if (u.localOrder.x != 0.0) {
                float pace = max(length(w - current), 0.25 * u.motion.y);
                float agreed = saturate(length(mean - current) / pace);
                agreed = mix(0.5, agreed, saturate(density / settle));
                gain *= max(1.0 + 2.0 * u.localOrder.x * (agreed - 0.5), 0.0);
            }
            return gain;
        }

        """
}
