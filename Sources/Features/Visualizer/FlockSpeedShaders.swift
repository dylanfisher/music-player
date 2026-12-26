import Choreography

/// The soft speed limits in Metal (ADR 0294), the steer kernel's path with Soft Speed Limits on;
/// off, the hard clamp holds every speed between the lowest and the top speed. Most particles
/// are held so too, between the lowest speed and the flock's pace, the top speed times Force
/// Scale, and a speed left past a pace that fell eases down to it within a few frames. The few
/// `softCeiling` picks run up to Speed Headroom times the top: a speed passes unchanged up to
/// the knee, Speed Knee times the pace, and past it a drag takes the excess, which is the
/// ceiling's room times `tanh(z)`, z a drive the step's push raises and the drag lets decay. A
/// steady push settles where the old drag would have put it, bent toward the ceiling, which
/// nothing passes; while a hit lights them or on calm music, their drive decays slower the
/// higher their ceiling, so they keep a push's speed longer. The step integrates the decay
/// exactly, so the speed a push settles at is the same at any frame rate. Under the lowest
/// speed their shortfall eases away at the same rate, so one dips under
/// the floor and comes back rather than being lifted to it at once. Before the clip, a force's
/// part along the velocity is scaled by the particle's top speed over the panel's, up to 1, and
/// its part across is kept whole (`turnAndSpeed`), so a lower top speed slows the flock's speeding up
/// without stiffening its turns. Every steering force but the bound's wall and band, a
/// macro-event's spring, the haze's wind, the formations' and shapes' pulls and the events is
/// first multiplied by Force Scale, which the director lowers for calm music (`CalmForces`).
enum FlockSpeedShaders {
    /// How fast the drive past the knee decays, a second: the old drag's default. A fast
    /// particle that coasts decays at this times the cube of the pace over its ceiling.
    static let rate: Float = 8
    /// A hit's light, `struck`, past which a particle coasts fully: below it the coast eases
    /// back to `rate` as the light fades.
    static let coastHit: Float = 4
    /// How far calm music's cut to the force scale lets every fast particle coast, struck or
    /// not: fully once the force scale has fallen by a third. At Force Scale 1 only a hit's
    /// speed coasts.
    static let coastCalm: Float = 3
    /// How fast a fast particle's speed past its ceiling, left there by a fall of the top
    /// speed or the end of a hit's lift, eases down to it, a second.
    static let ceilingRate: Float = 16
    /// How fast a bulk particle's speed past the pace, left by a fall of the top speed, eases
    /// down to it, a second: near the hard clamp's cut, which takes it at once.
    static let paceRate: Float = 64

    /// The steer kernel's guard, as a share of the grid's half width: a particle past it is
    /// put back on it, with no speed outward.
    static let gridEdge: Float = 0.98
    /// Where a particle moving out starts to be braked toward the guard, as a share of the
    /// grid's half width: past the flock's bound, so only a thrown particle feels it.
    static let edgeBrakeStart: Float = 0.75
    /// The share of the particles, by their own number, whose ceiling under the soft limits is
    /// past the flock's pace: the rest stop at it.
    static let fastShare: Float = 0.25
    /// The hit's light, `struck`, from which a particle moves at the pace it has without Slow
    /// Body (`accentGiven`): under a piano swell's at its place.
    static let accentWhole: Float = 0.1

    /// How far an event's top speed `tune` (Top Speed when Hit, Top Speed in a Scatter) raises
    /// the top speed, as a share of it. A hit and a scatter raise the top before the clip, so
    /// every particle's ceiling follows them; a fast one's room past the top isn't lifted
    /// again (`softCeiling`).
    @inline(never)
    static func lift(_ tune: Tune, _ t: some TuningReading) -> Float { t.float(tune) - 1 }

    /// `FlockUniforms.softSpeed` for the frame, with the panel's top speed, unmoved by the
    /// director, in `base`, and the factor a scatter of `scatter` raises the top speed by.
    @inline(never)
    static func uniform(_ t: some TuningReading, base: TuningValues, scatter: Float)
        -> SIMD4<Float>
    {
        SIMD4(
            t.float(.speedKnee), t.float(.forceScale), base.float(.topSpeed),
            1 + lift(.burstSpeed, t) * scatter)
    }

    static let source = """
        constant float softRate = \(rate);
        constant float softCoastHit = \(coastHit);
        constant float softCoastCalm = \(coastCalm);
        constant float softCeilingRate = \(ceilingRate);
        constant float softPaceRate = \(paceRate);
        constant float softDriveMost = 20.0;
        constant float softBelowOne = 0x1.fffffcp-1;
        constant float gridEdge = \(gridEdge);
        constant float edgeBrakeStart = \(edgeBrakeStart);

        // The grid's edge as a force, which acts whole: a particle moving out past
        // `edgeBrakeStart` is slowed at the rate that stops it at the guard, its outward speed
        // squared over twice the distance left, so a thrown particle slows over the frames
        // before the edge, not in the step that reaches it (rule 4). Never more than its
        // outward speed in a step, and eased in past the start.
        static float3 gridEdgeBrake(float3 p, float3 v, float dt, constant FlockUniforms &u) {
            float3 from = canvasIn(p, u);
            float r = length(from);
            float start = edgeBrakeStart * u.grid.z;
            if (r <= start || dt <= 0.0) return 0.0;
            float3 outward = from / r;
            float out = dot(v, outward);
            if (out <= 0.0) return 0.0;
            float left = max(gridEdge * u.grid.z - r, 1e-4);
            float rate = min(out * out / (2.0 * left), out / dt);
            return smoothstep(start, start + 0.05 * u.grid.z, r) * rate * outward;
        }

        // A hit at the top speeds can carry a particle several units in a step, past the
        // grid, where nothing steers it back: it stops at the grid's edge instead, keeping the
        // speed along it.
        static void stopAtTheGuard(thread float3 &p, thread float3 &v, constant FlockUniforms &u) {
            float reach = gridEdge * u.grid.z;
            float3 from = canvasIn(p, u);
            float far = length(from);
            if (far <= reach) return;
            float3 outward = from / far;
            p = canvasOut(outward * reach, u);
            v -= max(dot(v, outward), 0.0) * outward;
        }

        // The bound: a spring past the wall at `r`, `from` the bound's centre, softer by
        // `soft` (`u.body.x`).
        static float3 boundSpring(float3 from, float r, float wall, float soft,
                                  constant FlockUniforms &u) {
            if (r <= wall) return 0.0;
            return u.bounds.y * (1.0 - boundSoftPull * soft) * (r - wall) * from / r;
        }

        // The bound's band (`u.body.w` 1, ADR 0346): the least turn-back radius, as a share of
        // the reach; how far past its turn-back radius a particle moving out is stopped, as a
        // share of the reach; the top speed, over the one the spring stops short of the guard,
        // the band starts and is whole at; and how many times the bound's own pull a particle's
        // spring past its turn-back radius has.
        constant float bandTurnLow = 0.55;
        constant float bandStop = 0.12;
        constant float bandFastFrom = 0.45;
        constant float bandFastTo = 0.8;
        constant float bandPull = 3.0;

        // The bound's band, applied after every other force so the kick's push is met too, a
        // particle at `r` from the bound's centre `from` and moving at `moving` after them: when
        // the `top` speed is more than the bound's spring can stop short of the grid's guard,
        // each particle's outward speed is bled off toward a turn-back radius of its own, by its
        // number, from `bandTurnLow` of the reach to the reach itself, more of them low, and a
        // spring of its own past that radius meets a steady push out. The flock's density then
        // falls away over the outer third of the body instead of piling on the guard, whose
        // shell of particles reads as a hard-edged disc. A flock slow enough for the bound's
        // spring to hold is left as it was.
        static float3 boundBand(float3 from, float r, float3 moving, float wall, float soft,
                                float top, float scale, float number, bool freed, float dt,
                                constant FlockUniforms &u) {
            if (u.body.w <= 0.0 || freed) return 0.0;
            float pull = u.bounds.y * (1.0 - boundSoftPull * soft);
            float holds = sqrt(pull) * max(gridEdge * u.grid.z - wall, 1e-3);
            float fast = saturate((top / holds - bandFastFrom) / (bandFastTo - bandFastFrom));
            if (fast <= 0.0) return 0.0;
            float own = fract(number * 5303.0);
            float reach = u.reach.x * scale;
            float turn = reach * mix(1.0, bandTurnLow + (1.0 - bandTurnLow) * own * own, u.body.w);
            float bled = bandPull * pull * max(r - turn, 0.0);
            float out = dot(moving, from / r);
            float left = max(turn + bandStop * reach - r, 0.02 * reach);
            if (out > 0.0) bled += min(out * out / (2.0 * left), out / max(dt, 1e-4));
            return u.body.w * fast * bled * from / r;
        }

        constant float softFastShare = \(fastShare);

        // How far a particle takes back what Slow Body took from its speed, 0 to 1: whole while
        // a hit lights it by `accentWhole`, and by its share of it under that. It reads the
        // light alone: the steer sums a throw's speed into the top, and reading that too would
        // round the sum another way at Slow Body 0.
        static float accentGiven(float struck, constant FlockUniforms &u) {
            if (!steerBuilds || u.densityDrag.y <= 0.0) return 0.0;
            return smoothstep(0.0, \(accentWhole), struck);
        }

        // `value` raised by `share` of itself. The `max` keeps the compiler from folding a share
        // of 0 into the sums round it, which would round them another way.
        static float givenBack(float value, float share) {
            return max(value, value * (1.0 + share));
        }

        // How far a particle may run under the soft limits, times the top: most stop at the
        // flock's pace, the top times Force Scale, so calm music, which lowers the force
        // scale, slows the bulk; the fastest `softFastShare`, picked by their own number
        // `number`, run up to Speed Headroom times the top, fewer the further: spread evenly,
        // they ran a loud flock looser. `lifted` is what a hit and a scatter raised the top by:
        // they raise every particle's ceiling as they raise the hard clamp's, and a fast
        // particle's room past the unlifted top counts toward its lift, not on top of it.
        // `pace` is the force scale, or what a hit's particle takes back of it.
        static float softCeiling(float number, float lifted, float pace,
                                 constant FlockUniforms &u) {
            float pick = saturate((fract(number * 5323.0) - (1.0 - softFastShare)) / softFastShare);
            return max((pace + (u.limits.x - pace) * pick * pick) / max(lifted, 1.0), pace);
        }

        // The same at the flock's pace.
        static float softCeiling(float number, float lifted, constant FlockUniforms &u) {
            return softCeiling(number, lifted, u.softSpeed.y, u);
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
        // bound's wall, a macro-event's spring), `top` its top speed, `floorSpeed` its lowest,
        // `ceiling` the speed nothing passes and `pace` the bulk's, times the top, `struck` how
        // strongly a hit lights it.
        static float3 softSpeed(float3 v, float3 a, float3 held, float top, float floorSpeed,
                                float ceiling, float pace, float struck, float dt,
                                constant FlockUniforms &u) {
            if (dt <= 0.0) return v;
            float was = length(v);
            float3 moved = v + (turnAndSpeed(v, a, top, u) + held) * dt;
            float speed = length(moved);
            float3 way = speed > 1e-6 ? moved / speed : float3(0, 0, 1);
            float keep = exp(-softRate * dt);
            // The share of a steady push's change the exact decay over the step keeps.
            float share = (1.0 - keep) / (softRate * dt);
            float knee = u.softSpeed.x * pace * top;
            float room = max(ceiling * top - knee, 1e-6);
            float next = speed;
            if (ceiling <= pace) {
                // The bulk is held as the hard clamp holds it, with the pace for the top: eased
                // up to the floor at the few's rate it ran hard music's tunnel tighter, and
                // eased down from a pace that fell at theirs it lit a calm flock brighter
                // against a shock's light (ADR 0294).
                float cap = ceiling * top;
                float over = max(was - cap, 0.0);
                next = speed > cap
                    ? cap + over * exp(-softPaceRate * dt) + min(speed - cap - over, 0.0)
                    : max(speed, floorSpeed);
            } else if (speed < floorSpeed) {
                float before = max(floorSpeed - was, 0.0);
                next = floorSpeed - (before * keep + (floorSpeed - speed - before) * share);
            } else if (speed > knee) {
                // A fast particle's drive decays slower, so a hit carries it longer: the square
                // left hard music's fast few under the cube's. At full force only while a hit
                // lights it, so a steady push settles where the old drag puts it: a fast quarter
                // that always coasted ran a loud flock looser. Calm music's weaker forces leave
                // it slow unless it coasts (ADR 0294).
                float under = pace / max(ceiling, 1e-6);
                float coasting = max(saturate(softCoastHit * struck),
                                     saturate(softCoastCalm * (1.0 - pace)));
                float coast = softRate * pow(under, 3.0 * coasting);
                keep = exp(-coast * dt);
                share = (1.0 - keep) / (coast * dt);
                float before = max(was - knee, 0.0);
                float pushed = speed - knee - before;
                if (before >= room) {
                    // Past the ceiling, the excess eases away and no push adds to it.
                    next = knee + room + (before - room) * exp(-softCeilingRate * dt)
                        + min(pushed, 0.0);
                } else {
                    // Fast math can round the first ratio to 1 or past it a few steps of a
                    // float under the ceiling, where `atanh` has no number; `tanh` is 1 to the
                    // bit well before `softDriveMost`, and fast math's own overflows past about
                    // 44. Either stopped the particle dead. Every value short of them is as it
                    // was.
                    before = min(before, softBelowOne * room);
                    float drive = atanh(before / room) * keep + pushed / room * share;
                    next = knee + room * (drive > 0.0 ? tanh(min(drive, softDriveMost)) : drive);
                }
            }
            return way * max(next, 0.0);
        }

        // The same at the flock's pace.
        static float3 softSpeed(float3 v, float3 a, float3 held, float top, float floorSpeed,
                                float ceiling, float struck, float dt, constant FlockUniforms &u) {
            return softSpeed(v, a, held, top, floorSpeed, ceiling, u.softSpeed.y, struck, dt, u);
        }

        // The same, and for a particle a hit moves under Slow Body, with the body's cut in its
        // top speed and its pace undone (`accentGiven`). A branch of its own: a pace that differs
        // by particle makes the compiler round the sums round it another way at Slow Body 0 too.
        static float3 accentSpeed(float3 v, float3 a, float3 held, float top, float floorSpeed,
                                  float number, float lifted, float speedFactor, float struck,
                                  float dt, constant FlockUniforms &u) {
            float given = accentGiven(struck, u);
            if (given <= 0.0) {
                return softSpeed(v, a, held, top, floorSpeed, softCeiling(number, lifted, u),
                                 struck, dt, u);
            }
            top += u.densityDrag.y * given * u.motion.y * speedFactor * (1.0 + u.hits.y * struck);
            float pace = givenBack(u.softSpeed.y, u.densityDrag.z * given);
            return softSpeed(v, a, held, top, floorSpeed, softCeiling(number, lifted, pace, u),
                             pace, struck, dt, u);
        }

        """
}
