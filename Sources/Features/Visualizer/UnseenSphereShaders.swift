import Choreography
import simd

/// The unseen spheres in Metal (ADR 0544, `UnseenSpheres`): the last pass after the steer. Each
/// pulls the particles near it, stops them at its surface along the path they take, and holds a
/// share of them there, each for a time of its own, while they slide round it. What the camera
/// sees behind it loses its light. Nothing of a sphere is drawn: its edge is the particles on it,
/// a thin skin seen along its depth.
///
/// Every change is to the velocity, which the step then carries (rule 17). The contact holds
/// until the particle's next forces, so where the flock is steered by halves (ADR 0536) it holds
/// through the step it coasts. It is worked out in the world's space, or the wide canvas (ADR
/// 0538) would make eggs of them. The pull and the contact are functions of a middle, a radius
/// and a velocity alone, for other masses and surfaces to use.
enum UnseenSphereShaders {
    /// The pass's buffer, free on the steer's encoder.
    static let index = 13
    /// How far a sphere pulls, in its radii: whole to the first, none from the second.
    static let pulls: ClosedRange<Float> = 1.8...4
    /// How far out of a soft sphere its push reaches, in radii: each particle feels its own.
    static let reach: ClosedRange<Float> = 0.015...0.24
    /// How far a soft sphere's sides stand in or out of its radius, in radii, on one wave of three.
    static let lumps: Float = 0.085
    /// How far out its surface is worked out, in radii.
    static let near: Float = 1.6
    /// How fast one of those a sphere may take in must meet it to get through, as a share of the
    /// speed what falls from afar would land at.
    static let enters: Float = 0.2
    /// How many lanes each sphere takes.
    static let lanes = 6
    /// How far off its surface a held particle is drawn onto it, in radii.
    static let skin: Float = 0.16
    /// How fast a held particle takes the speed onto the surface, and its turn round it, a second.
    static let grip: Float = 60
    static let turnGrip: Float = 5
    /// How fast the speed along the surface is lost, a second.
    static let drag: Float = 0.5
    /// The most a particle inside is moved out, in world units a second.
    static let out: Float = 1.6
    /// The light a hit leaves, from which a falling particle takes its raised top speed.
    static let falls: Float = 0.22

    static func runs(_ frame: UnseenSpheres.Frame) -> Bool { !frame.spheres.isEmpty }

    static let source = """
        // The velocity, relative to a ball's middle, of a particle that starts a step of `T`
        // seconds at `d` from it moving at `v`, so that it ends the step no nearer than `rest`:
        // stopped where its path meets the ball, its speed along the surface kept and `bounce` of
        // its speed into it turned back. `landed` is how fast it met it, 0 for not at all. One
        // already inside is moved out no faster than `out`.
        static float3 ballContact(float3 d, float3 v, float T, float rest, float bounce,
                                  float out, thread float &landed) {
            float speed2 = dot(v, v);
            float near = speed2 > 1e-12 ? clamp(-dot(d, v) / speed2, 0.0, T) : 0.0;
            float3 nearest = d + near * v;
            if (dot(nearest, nearest) >= rest * rest) return v;
            float far = length(d);
            if (far < rest) {
                float3 n = far > 1e-5 ? d / far : float3(0.0, 1.0, 0.0);
                float into = dot(v, n);
                float wanted = max(min((rest - far) / T, out), -bounce * into);
                landed = max(landed, -into);
                return into < wanted ? v + (wanted - into) * n : v;
            }
            float b = dot(d, v);
            float met = clamp((-b - sqrt(max(b * b - speed2 * (far * far - rest * rest), 0.0)))
                              / speed2, 0.0, T);
            float3 n = normalize(d + met * v);
            float into = dot(v, n);
            landed = max(landed, -into);
            float3 along = v - into * n;
            // One that bounces turns where it is; one that lands ends the step on the surface.
            if (bounce > 0.12) return along - bounce * into * n;
            return (met * v + (T - met) * along) / T;
        }

        // The pull of a mass at `d` from a particle, `at` a radius: `pull` squared over twice the
        // radius at its surface, falling off as the square of the distance and gone by the far
        // end of its reach, so no pull moves the whole flock.
        static float3 massPull(float3 d, float radius, float pull) {
            float far2 = dot(d, d);
            float far = sqrt(far2);
            float share = 1.0 - smoothstep(\(pulls.lowerBound), \(pulls.upperBound), far / radius);
            return -0.9 * pull * pull * radius * share / ((far2 + 0.1 * radius * radius)
                                                          * max(far, 1e-4)) * d;
        }

        // The surface of a ball on the side `n` of its middle. `x` is where its push is at its
        // most and turns back what comes from outside; `y` is how far out from there a particle
        // whose own share is `own` first feels it; `z` is how frayed that side is. All are uneven round the ball and wander
        // slowly: firm on some sides and frayed on others, `soft` from 0 for a crisp one to 1.
        static float3 ballSurface(float3 n, float radius, float soft, float own, float clock,
                                  float seed) {
            float frays = smoothstep(-0.8, 0.9, organicWave(2.3 * n, 0.11 * clock, seed + 7.0));
            float lump = organicWave(3.7 * n, 0.07 * clock, seed + 11.0);
            float reach = \(reach.lowerBound) + \(reach.upperBound - reach.lowerBound) * soft
                * mix(0.12, 1.0, frays) * own;
            return float3(radius * (1.0 + \(lumps) * soft * lump), radius * reach, soft * frays);
        }

        // The velocity away from a ball's middle, `out`, of a particle `deep` into a push that
        // stops one falling at `meets` within `reach`, after a step of `dt`. Solved at the
        // step's end, so it holds however steep the push is.
        static float ballPush(float out, float deep, float reach, float meets, float dt) {
            float steep = meets / reach;
            return (out + dt * steep * steep * deep) / (1.0 + dt * steep * (2.0 + dt * steep));
        }

        // The velocity, relative to a ball's middle, of one of those kept inside it, after a step
        // of `dt` at `d` from the middle: all that rules in there is here. It falls to the
        // middle as hard as it takes to circle at `pace`, and circles `axis` the faster the
        // nearer it is, so each finds a way round of its own, which wanders in and out and stays
        // clear of the `eye`. `wild` tilts those ways apart and stirs them.
        static float3 ballWithin(float3 d, float3 v, float radius, float3 axis, float pace,
                                 float wild, float eye, float own, float tilt, float clock,
                                 float seed, float dt) {
            float turn = 6.2831853 * tilt;
            float lean = (0.12 + 1.5 * wild) * (own - 0.5);
            float3 over = normalize(cross(axis, float3(0.31, 0.9, 0.3)) + 1e-4);
            float3 about = normalize(axis + lean * (cos(turn) * over
                                                    + sin(turn) * cross(axis, over)));
            float far = max(length(d), 1e-4);
            float3 n = d / far;
            // How far out its way lies now, a slow fall and a throw back out.
            float wave = 0.5 + 0.5 * sin(clock * (0.25 + 0.5 * tilt) + 40.0 * own);
            float home = radius * mix(eye, 0.86, own * mix(0.45, 1.0, wave));
            float turns = pace / radius;
            // Drawn in on some sides and out on others, so the ways are no clean rings.
            home *= 1.0 + 0.3 * organicWave(2.0 * n, 0.3 * turns * clock, seed + 5.0);
            float speed = pace * clamp(home / far, 0.3, 2.5) * smoothstep(0.0, 0.12 * radius, far);
            float3 stir = organicWave3((6.0 / radius) * d + seed, 1.2 * turns * clock)
                * (0.16 + 0.35 * wild) * pace;
            float out = dot(v, n);
            float3 wanted = speed * cross(about, n) + stir - dot(stir, n) * n;
            float3 along = mix(v - out * n, wanted, 1.0 - exp(-50.0 * dt));
            // The fall that bends its way round, and more the further out from it it is.
            out -= dt * (dot(along, along) / max(far, 0.05 * radius)
                         + 5.0 * turns * turns * (far - home));
            out += (1.0 - exp(-4.0 * dt)) * (dot(stir, n) - out);
            return along + out * n
                - (1.0 - exp(-3.0 * (1.0 - 0.8 * wild) * turns * dt)) * dot(d, about) * turns
                    * about;
        }

        // How much of the light of a particle at `place` the ball at `middle` stands before, as
        // the eye sees it: whole behind it, with an edge that frays as its surface does, each
        // particle by its own share.
        static float ballCovers(float3 place, float3 middle, float radius, float soft, float own,
                                float clock, float seed, float3 eye) {
            float3 to = middle - eye;
            float3 ray = place - eye;
            float far = length(ray);
            float along = dot(to, ray) / max(far, 1e-4);
            // What is inside shows.
            float within = smoothstep(0.86, 0.95, length(place - middle) / radius);
            if (far <= along || within <= 0.0) return 0.0;
            float3 aside = (along / max(far, 1e-4)) * ray - to;
            float past = length(aside);
            if (past > (1.0 + 2.0 * \(lumps) * soft) * radius) return 0.0;
            float edge = radius, fades = 0.0;
            if (past > 0.4 * radius) {
                float3 surface = ballSurface(aside / past, radius, soft, own, clock, seed);
                edge = surface.x - 1.4 * surface.y;
                fades = surface.z;
            }
            return within - within * smoothstep(edge - (0.02 + 0.05 * soft + 0.5 * fades) * radius, edge, past);
        }

        // How far the side `n` of the sphere of `seed` takes hold of what lands, over 0 where it
        // does, at the spheres' clock.
        static float sphereLobe(float3 n, float clock, float seed) {
            // As much under 0 on one side as over it on the other, so none takes hold all round.
            float2 far = seed + 0.05 * clock * float2(1.0, 0.7);
            float broad = 0.5 * (organicWave(1.7 * n, 0.09 * clock, seed)
                                 - organicWave(-1.7 * n, 0.09 * clock, seed));
            return broad + 0.5 * dot(n, float3(sin(far.x), cos(far.x) * sin(far.y),
                                               cos(far.x) * cos(far.y)))
                + 0.4 * organicWave(4.9 * n, 0.06 * clock, seed + 3.0);
        }

        // A step of every sphere's forces on particle `identity` at the place the steer moved it
        // to, and the light they leave it.
        static void sphered(thread float3 &place, thread float3 &v, thread half4 &light,
                            uint identity, constant FlockUniforms &u, constant float4 *spheres) {
            float dt = u.motion.x;
            float moved = dt - u.dense.z;
            float clock = spheres[0].y;
            uint count = uint(spheres[0].x);
            float3 was = v;
            float own = random01(identity * 31u + 5407u);
            float slip = random01(identity * 37u + 5409u);
            float when = random01(identity * 41u + 5413u);
            float lively = random01(identity * 43u + 5417u);
            // Whether it may be inside a sphere: for a time of its own, and until a hit.
            bool stays = light.a <= 0.45h && fract(clock / (9.0 + 16.0 * slip) + when) < 0.8;
            // Its share of a surface's reach: few at either end, so the skin has no edge.
            float shy = 0.5 * (slip + when);
            if (dt > 0.0) {
                float falling = 0.0;
                bool close = false;
                for (uint index = 0u; index < count; index++) {
                    constant float4 *lane = spheres + 2u + \(lanes)u * index;
                    float radius = lane[0].w;
                    float3 d = place - lane[0].xyz;
                    float far = length(d);
                    if (far > \(pulls.upperBound) * radius) continue;
                    bool near = far < 1.5 * radius + length(v) * dt;
                    close = close || near;
                    // Only its own share of the flock falls to a sphere, others for each, so it
                    // never gathers them all.
                    float mine = fract(own + 0.618034 * lane[3].w);
                    float feels = 1.7 * (1.0 - smoothstep(0.4, 1.0, mine / lane[4].y));
                    if (feels <= 0.0 && far > \(near) * radius) continue;
                    float3 n = d / max(far, 1e-4);
                    float seed = lane[3].w * 1.37;
                    // One of the few it may take in.
                    bool guest = stays && mine < lane[4].z;
                    float3 spin = lane[2].xyz / max(length(lane[2].xyz), 1e-3);
                    if (guest && far < 1.1 * radius) {
                        float3 surface = ballSurface(n, radius, lane[4].x, shy, clock, seed);
                        if (far < surface.x) {
                            float3 rel = ballWithin(d, v - lane[1].xyz, radius, spin, lane[4].w,
                                                    lane[5].x, lane[5].y, fract(mine * 977.0),
                                                    lively, clock, seed, dt);
                            // The same push, from within.
                            float deep = far - surface.x + surface.y;
                            if (deep > 0.0) {
                                float in = lane[1].w - dot(rel, n);
                                rel += (in - ballPush(in, deep, surface.y, 0.4 + lane[4].w, dt))
                                    * n;
                            }
                            v = rel + lane[1].xyz;
                            continue;
                        }
                    }
                    // Its time on the surface, let go and falling again, a turn of its own.
                    float turn = fract(clock / max(lane[3].z * (0.4 + 1.2 * slip), 0.2)
                                       + when + 0.17 * lane[3].w);
                    bool holds = lane[3].z > 0.0;
                    float held = holds ? smoothstep(0.0, 0.06, turn)
                        * (1.0 - smoothstep(0.8, 0.83, turn)) : 0.0;
                    // Which sides take hold, in broad lobes that wander: the others stay bare,
                    // or the skin closes into a ring.
                    float lobe = sphereLobe(n, clock, seed);
                    float takes = smoothstep(-0.25, 0.45, lobe + 0.5 * (own - 0.5));
                    // The pull, by its own strength, uneven round the sphere, and gone while it
                    // is let go; it is turned aside about the axis, so what falls circles in.
                    float room = 1.0 - smoothstep(1.1, 1.7, far / radius);
                    float pulled = feels * mix(0.3 + 0.7 * smoothstep(-0.6, 0.7, lobe),
                                               smoothstep(-0.3, 0.3, lobe), room);
                    pulled *= turn > 0.8 && holds ? 0.15 : 1.0;
                    float3 pull = pulled * massPull(d, radius, lane[2].w);
                    pull += (0.55 * (1.0 - room)) * length(pull) * cross(spin, n);
                    v += dt * pull;
                    falling = max(falling, saturate(length(pull) * 0.4) * (1.0 - room));
                    if (far > \(near) * radius) continue;
                    float3 surface = ballSurface(n, radius, lane[4].x, shy, clock, seed);
                    float3 rel = v - lane[1].xyz;
                    float into = dot(rel, n);
                    // Fast enough, it goes through.
                    if (guest && into < -\(enters) * lane[2].w) continue;
                    float gap = far - surface.x - surface.y;
                    float skin = 1.0 - smoothstep(0.35 * \(skin), \(skin), gap / radius);
                    if (skin > 0.0) {
                        float sticks = held * takes * skin * min(0.25 + feels, 1.0);
                        float aim = -min(6.0 * max(gap, 0.0), 0.9);
                        v += sticks * (1.0 - exp(-\(grip) * dt)) * min(aim - into, 0.0) * n;
                        // Round the axis with the sphere, each at a pace of its own and turned
                        // aside by a slow noise, so the skin runs in streams.
                        float3 aside = organicWave3(3.1 * n + seed, 0.2 * clock);
                        float3 round = cross(lane[2].xyz, n) * radius * (0.3 + 1.2 * slip)
                            + 0.12 * radius * (0.3 + length(lane[2].xyz))
                                * (aside - dot(aside, n) * n);
                        float3 along = rel - into * n;
                        v += (skin * max(held * takes, 0.3 * (1.0 - takes)))
                            * (1.0 - exp(-\(turnGrip) * dt)) * (round - along);
                        // Let go, it leaves at a speed of its own, most of them slowly.
                        float leaves = holds && turn > 0.8 && turn < 0.88 ? 1.0
                            : 1.0 - takes;
                        float pace = lane[2].w * (0.12 + 0.75 * lively * lively * lively);
                        v += leaves * skin * (1.0 - exp(-18.0 * dt)) * max(pace - into, 0.0) * n;
                    }
                    // The push, short and steep. One that bounces goes on to the contact, which
                    // also moves out what is already inside.
                    if (gap < 0.0 && far > surface.x && lane[3].y * lively * lively * lively <= 0.12) {
                        float out = dot(v - lane[1].xyz, n) - lane[1].w;
                        float turned = ballPush(out, -gap, surface.y, 0.4 + 0.5 * lane[2].w, dt);
                        v += (turned - out) * n;
                    }
                }
                // The contact, after every pull; twice, for one between two spheres.
                // By halves it holds a step longer than the coast: the sort may hand a particle to
                // the other half, which coasts it twice.
                float landed = 0.0;
                float span = dt + u.dense.z;
                for (uint again = 0u; close && again < 2u; again++) {
                    uint met = 0u;
                    for (uint index = 0u; index < count; index++) {
                        constant float4 *lane = spheres + 2u + \(lanes)u * index;
                        float grows = lane[1].w;
                        float3 from = place - was * moved - (lane[0].xyz - lane[1].xyz * moved);
                        float3 rel = v - lane[1].xyz;
                        float far = length(from);
                        if (far > \(near) * lane[0].w + length(rel) * span) continue;
                        float rest = ballSurface(from / max(far, 1e-4), lane[0].w, lane[4].x, shy,
                                                 clock, lane[3].w * 1.37).x;
                        float mine = fract(own + 0.618034 * lane[3].w);
                        if (stays && mine < lane[4].z) {
                            if (far < rest) {
                                // Kept in, wherever its step would take it.
                                float3 to = from + span * rel;
                                float over = length(to) - (rest + grows * (span - moved));
                                if (over > 0.0) v -= (over / (span * length(to))) * to;
                                continue;
                            }
                            if (dot(rel, from) < -\(enters) * lane[2].w * far) continue;
                        }
                        float touch = 0.0;
                        float bounce = lane[3].y * lively * lively * lively;
                        float3 turned = ballContact(from, rel, span, rest + grows * (span - moved),
                                                    bounce, \(out) + max(grows, 0.0), touch);
                        if (any(turned != rel)) {
                            v = lane[1].xyz + turned * exp(-\(drag) * dt);
                            landed = max(landed, touch);
                            met++;
                        }
                    }
                    if (met < 2u) break;
                }
                place += (v - was) * moved;
                // What falls may pass the top speed as what a hit throws does, and a hard
                // landing lights it.
                float lit = max(\(falls) * falling, 0.5 * saturate(0.6 * landed - 0.25));
                light.a = max(light.a, half(lit));
            }
            float covered = 0.0;
            for (uint index = 0u; index < count; index++) {
                constant float4 *lane = spheres + 2u + \(lanes)u * index;
                if (lane[3].x <= 0.0) continue;
                covered = max(covered, lane[3].x * ballCovers(place, lane[0].xyz, lane[0].w,
                                                              lane[4].x, shy, clock,
                                                              lane[3].w * 1.37, spheres[1].xyz));
            }
            light.rgb *= half(1.0 - covered);
        }

        """
}

/// The spheres in the world, with what the pass needs of the step before: how fast each moves and
/// grows there, whatever moves it.
struct UnseenSphereView {
    /// How long the spheres take to follow the flock's reach, which the music moves, in seconds.
    static let reachSeconds: Float = 1.5
    /// A sphere that would move faster than this, in world units a second, was moved, not moving:
    /// it carries nothing along.
    static let fastest: Float = 4

    /// Each sphere's middle and radius in the last step, by its number.
    private(set) var last: [Float: SIMD4<Float>] = [:]
    private var reach: Float?

    /// The pass's lanes for `frame` in the step of `u`: how many, the clock; the eye; then each
    /// sphere's middle and radius, its velocity and how fast it grows, its spin and pull, its
    /// hiding, bounce, hold and own number, and how soft it is, the shares of the flock it
    /// draws and may keep inside, the pace in there, how wild it is and its eye.
    mutating func lanes(
        _ frame: UnseenSpheres.Frame, _ u: FlockUniforms, eye: SIMD3<Float>?
    ) -> [SIMD4<Float>] {
        let moved = u.motion.x - u.dense.z
        let wanted = max(u.reach.x, 1e-3)
        let reach =
            wanted + ((self.reach ?? wanted) - wanted) * exp(-max(moved, 0) / Self.reachSeconds)
        self.reach = frame.spheres.isEmpty ? nil : reach
        let axis = SIMD3(u.wide.0.x, u.wide.0.y, u.wide.0.z)
        var lanes = [
            SIMD4(Float(frame.spheres.count), frame.clock, 0, 0), SIMD4(eye ?? .zero, 0),
        ]
        var now: [Float: SIMD4<Float>] = [:]
        for sphere in frame.spheres.prefix(UnseenSpheres.most) {
            let place = reach * sphere.place
            let middle = place + u.wide.1.x * simd_dot(place, axis) * axis
            let ball = SIMD4(middle, reach * sphere.radius)
            now[sphere.id] = ball
            var velocity = SIMD4<Float>.zero
            if moved > 0, let before = last[sphere.id] {
                velocity = (ball - before) / moved
                if simd_length(SIMD3(velocity.x, velocity.y, velocity.z)) > Self.fastest {
                    velocity = .zero
                }
            }
            // From inside or against it, all the frame is behind it.
            let away =
                eye.map { simd_distance($0, middle) / max(ball.w, 1e-3) } ?? 0
            let hiding = sphere.hiding * min(max((away - 1.3) / 0.9, 0), 1)
            lanes += [
                ball, velocity, SIMD4(sphere.spin, reach * sphere.pull),
                SIMD4(hiding, sphere.bounce, sphere.hold, sphere.id),
                SIMD4(sphere.soft, max(sphere.draws, 1e-3), sphere.keeps, reach * sphere.pace),
                SIMD4(sphere.wild, sphere.eye, 0, 0),
            ]
        }
        last = now
        return lanes
    }
}

extension FlockRenderer {
    /// The unseen spheres now: the director's, or by hand with it off.
    var unseenSpheres: UnseenSpheres.Frame {
        direction?.unseenSpheres ?? director.unseenSpheres.frame
    }
}
