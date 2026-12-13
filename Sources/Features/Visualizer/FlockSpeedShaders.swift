import Choreography

/// The soft speed limits in Metal (ADR 0294), the steer kernel's path with Soft Speed Limits on;
/// off, the hard clamp holds every speed between the lowest and the top speed. A speed passes
/// unchanged up to the knee, Speed Knee times the top speed. Past it a drag takes the excess,
/// and the excess is the ceiling's room times `tanh(z)`, z a drive the step's push raises and the
/// drag lets decay at `rate`: a steady push settles where the old drag would have put it, bent
/// toward the ceiling, Speed Headroom times the top speed, which nothing passes. The step
/// integrates the decay exactly, so the speed a push settles at is the same at any frame rate.
/// Under the lowest speed the shortfall eases away at the same rate, so a particle dips under
/// the floor and comes back rather than being lifted to it at once. Before the clip, a force's
/// part along the velocity is scaled by the particle's top speed over the panel's, up to 1, and
/// its part across is kept whole (`turnAndSpeed`), so a lower top speed slows the flock's speeding up
/// without stiffening its turns. Every steering force but the bound's wall, a macro-event's
/// spring and the events is first multiplied by Force Scale, which the director lowers for
/// calm music (`CalmForces`).
enum FlockSpeedShaders {
    /// How fast the drive past the knee decays, a second: the old drag's default.
    static let rate: Float = 8
    /// How fast a speed past the ceiling, left there by a fall of the top speed or the end of
    /// a hit's lift, eases down to it, a second.
    static let ceilingRate: Float = 16

    /// The steer kernel's guard, as a share of the grid's half width: a particle past it is
    /// put back on it, with no speed outward.
    static let gridEdge: Float = 0.98
    /// Where a particle moving out starts to be braked toward the guard, as a share of the
    /// grid's half width: past the flock's bound, so only a thrown particle feels it.
    static let edgeBrakeStart: Float = 0.75

    /// How far an event's top speed `tune` (Top Speed when Hit, Top Speed in a Scatter) raises
    /// the top speed, as a share of it. A hit and a scatter raise the top before the clip, so
    /// the ceiling follows them; under the soft limits their factor is taken over the headroom,
    /// so the ceiling they raise is where the hard clamp's top would be.
    @inline(never)
    static func lift(_ tune: Tune, _ t: some TuningReading, soft: Bool) -> Float {
        soft ? max(t.float(tune) / t.float(.headroom), 1) - 1 : t.float(tune) - 1
    }

    /// `FlockUniforms.softSpeed` for the frame, with the panel's top speed, unmoved by the
    /// director, in `base`.
    @inline(never)
    static func uniform(_ t: some TuningReading, base: TuningValues) -> SIMD4<Float> {
        SIMD4(t.float(.speedKnee), t.float(.forceScale), base.float(.topSpeed), 0)
    }

    static let source = """
        constant float softRate = \(rate);
        constant float softCeilingRate = \(ceilingRate);
        constant float gridEdge = \(gridEdge);
        constant float edgeBrakeStart = \(edgeBrakeStart);

        // The grid's edge as a force, which acts whole: a particle moving out past
        // `edgeBrakeStart` is slowed at the rate that stops it at the guard, its outward speed
        // squared over twice the distance left, so a thrown particle slows over the frames
        // before the edge, not in the step that reaches it (rule 4). Never more than its
        // outward speed in a step, and eased in past the start.
        static float3 gridEdgeBrake(float3 p, float3 v, float dt, constant FlockUniforms &u) {
            float r = length(p);
            float start = edgeBrakeStart * u.grid.z;
            if (r <= start || dt <= 0.0) return 0.0;
            float3 outward = p / r;
            float out = dot(v, outward);
            if (out <= 0.0) return 0.0;
            float left = max(gridEdge * u.grid.z - r, 1e-4);
            float rate = min(out * out / (2.0 * left), out / dt);
            return smoothstep(start, start + 0.05 * u.grid.z, r) * rate * outward;
        }

        // The force `a` split into turn and speed: its part across the velocity `v` whole,
        // its part along it scaled by the particle's top speed over the panel's, up to 1, so
        // on calm music a force bends a path as far without speeding it up as much. A top
        // raised past the panel's, by hard music, a hit or a hold, raises the ceiling but
        // doesn't strengthen the push: scaled past 1 it loosened hard techno's forms and
        // halved their order. From rest all of it is along.
        static float3 turnAndSpeed(float3 v, float3 a, float top, constant FlockUniforms &u) {
            float scale = min(top / max(u.softSpeed.z, 1e-6), 1.0);
            float speed = length(v);
            if (speed <= 1e-6) return scale * a;
            float3 way = v / speed;
            float along = dot(a, way);
            return a + (scale - 1.0) * along * way;
        }

        // The velocity a step of `dt` gives a particle moving at `v`, under the soft limits:
        // `a` the forces it splits into turn and speed, `held` those that act whole (the
        // bound's wall, a macro-event's spring), `top` its top speed, `floorSpeed` its lowest.
        static float3 softSpeed(float3 v, float3 a, float3 held, float top, float floorSpeed,
                                float dt, constant FlockUniforms &u) {
            if (dt <= 0.0) return v;
            float was = length(v);
            float3 moved = v + (turnAndSpeed(v, a, top, u) + held) * dt;
            float speed = length(moved);
            float3 way = speed > 1e-6 ? moved / speed : float3(0, 0, 1);
            float keep = exp(-softRate * dt);
            // The share of a steady push's change the exact decay over the step keeps.
            float share = (1.0 - keep) / (softRate * dt);
            float knee = u.softSpeed.x * top;
            float room = max(u.limits.x * top - knee, 1e-6);
            float next = speed;
            if (speed < floorSpeed) {
                float before = max(floorSpeed - was, 0.0);
                next = floorSpeed - (before * keep + (floorSpeed - speed - before) * share);
            } else if (speed > knee) {
                float before = max(was - knee, 0.0);
                float pushed = speed - knee - before;
                if (before >= room) {
                    // Past the ceiling, the excess eases away and no push adds to it.
                    next = knee + room + (before - room) * exp(-softCeilingRate * dt)
                        + min(pushed, 0.0);
                } else {
                    float drive = atanh(before / room) * keep + pushed / room * share;
                    next = knee + room * (drive > 0.0 ? tanh(drive) : drive);
                }
            }
            return way * max(next, 0.0);
        }

        """
}
