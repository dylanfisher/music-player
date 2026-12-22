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
        uniforms.localOrder.y = lever
    }
}

/// Order against the flow (plan entry 6, step 4, ADR 0480). With the flow on, every cell moves
/// with the current, so a cell's own agreement reads as ordered everywhere and the noise is one
/// value everywhere. Under Flock Order the steer pass reads the flow at four points a radius of
/// the flow's scale around a particle: where they agree, a current, its noise falls, and where
/// they don't, an eddy or a slack, it rises, so streams lock in a current and boil in an eddy;
/// and Local Order reads a cell's agreement against their mean, so a stream inside the current
/// still counts. The flow is the analytic one, not the flock's own mean motion: read from the
/// density grid's mip, the lock fed itself and ordered the whole flock.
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

        // What a particle's noise is multiplied by: under Flock Order, by how well the flow
        // agrees around it, and Local Order's measure of how well its cell agrees, 1 in a
        // stream and near 0 in a boil, against the flow there. Where the flock is thin a
        // particle mostly reads itself, so its cell counts as half agreed.
        static float localOrderGain(float3 q, float3 w, float3 mean, float density, float settle,
                                    constant FlockUniforms &u) {
            float gain = 1.0;
            float3 current = 0.0;
            if (u.localOrder.y > 0.0 && u.steer.w > 0.0) {
                float reach = 0.577 / max(u.flock.y, 0.1);
                float3 sum = 0.0;
                float lengths = 0.0;
                #pragma clang loop unroll(disable)
                for (int i = 0; i < 4; i++) {
                    float3 corner = float3(i & 1 ? 1.0 : -1.0, i & 2 ? 1.0 : -1.0,
                                           (i == 1 || i == 2) ? 1.0 : -1.0);
                    float3 f = flowAt(q + reach * corner, u.motion.w, u.flock.y);
                    sum += f;
                    lengths += length(f);
                }
                float coherent = length(sum) / max(lengths, 1e-4);
                gain = exp2(u.localOrder.y * (flockOrderMedian - coherent) / flockOrderDoubling);
                current = u.localOrder.y * 0.25 * sum * u.bounds.w;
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
