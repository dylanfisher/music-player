import Choreography

extension FlockRenderer {
    /// Flock Order (ADR 0469): the steer pass's alignment and noise moved toward the flock's
    /// transition, after the swarm's values are in. At 0 the uniforms are left as they are.
    func encodeFlockOrder(_ uniforms: inout FlockUniforms, t: DirectedTuning) {
        let lever = t.float(.flockOrder)
        guard lever > 0 else { return }
        let swarm = direction?.swarm ?? self.swarm
        (uniforms.steer.x, uniforms.order.x) = FlockOrder.lifted(
            alignment: uniforms.steer.x, multiplier: 1 + uniforms.order.y,
            noise: uniforms.order.x, share: swarm.noise, lever: lever,
            particles: particleCount, flow: uniforms.steer.w)
    }
}
