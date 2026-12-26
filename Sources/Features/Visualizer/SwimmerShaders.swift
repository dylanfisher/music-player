import Choreography

/// The swimmers in the steer pass (ADR 0433): the share of the flock the director releases,
/// picked by each particle's own number as `Swimmers.pick` picks it, steps under the balance
/// the flock has when the song is paused, and nothing else: the density's separation at a
/// whole spread's strength against its settling density, with no cohesion or alignment, a slow
/// flow, and a top speed `topShare` of the panel's, under the soft limits. Measured on the
/// owner's paused snapshot, that balance alone gathers the flock into small head-and-tail cells
/// that swim; the formation, the shapes, the orbs and every answer to the music are left out.
/// A kick or a snare may shoot some cells off (`SwimShoot`): a push along each one's own
/// velocity, picked by its place, so a cell goes as one.
enum SwimmerShaders {
    /// The swimmers' top speed, as a share of the panel's: the paused flock's 0.1 u/s at the
    /// panel's 0.45. Cells still formed at a third, and fell away past it.
    static let topShare: Float = 0.25
    /// The side of the places a shoot-off picks by, in the flock's radii: about a cell and its
    /// tail, so the particles of one cell mostly share it.
    static let shootPlace: Float = 0.12
    /// The share under which the swimmers' light is raised no more: a share `s` of the flock is
    /// lit by 1/√s, at most twice, so a few cells show beside the body without the frame's
    /// light passing the body's own.
    static let lightShare: Float = 0.25

    static let source = """
        constant float swimTopShare = \(topShare);
        constant float swimShootPlace = \(shootPlace);
        constant float swimLightShare = \(lightShare);

        // Whether the particle `identity` swims: its place in the release's order, the hash
        // `Swimmers.pick` states, under the share released.
        static bool swims(uint identity, constant FlockUniforms &u) {
            return random01((identity * 0x9E3779B9u) ^ \(Swimmers.salt)u) < u.swim.x;
        }

        // Whether a running shoot-off pushes the particle at `p`: picked by its place, a share
        // of places by the shoot-off's number.
        static bool swimShot(float3 p, constant FlockUniforms &u) {
            if (u.swim.y == 0.0 && u.swim.w == 0.0) return false;
            int3 place = int3(floor(p / swimShootPlace));
            uint seed = hash(uint(place.x) * 73856093u ^ uint(place.y) * 19349663u
                             ^ uint(place.z) * 83492791u) + uint(u.swim.z) * 7919u;
            return random01(seed) < fract(u.swim.z);
        }

        // What the swimmers' kernel reads: the density grid and its slope, the steer's cells
        // (`CellForces`) and their shapes' lattice.
        struct SwimFields {
            texture3d<float, access::sample> atlas [[texture(0)]];
            texture3d<float, access::sample> slope [[texture(1)]];
            texture3d<float, access::sample> flow [[texture(\(CellForces.index))]];
            texture3d<float, access::sample> pull [[texture(\(CellForces.index + 1))]];
            texture3d<float, access::sample> hue [[texture(\(CellForces.index + 2))]];
            texture3d<float, access::sample> hit [[texture(\(CellForces.index + 3))]];
            texture3d<float, access::sample> kinds [[texture(\(SwimmerShape.textureIndex))]];
            texture3d<float, access::sample> axes [[texture(\(SwimmerShape.textureIndex + 1))]];
        };

        // One swimmer's step, in place of the flock's: `stored` and `v` as the steer pass read
        // them.
        static void swimStep(uint id, uint identity, float4 stored, float3 v,
                             constant FlockUniforms &u, constant Shock *shocks,
                             device float4 *positions, device float4 *velocities,
                             device half4 *lights, SwimFields fields) {
            float3 p = stored.xyz;
            float dt = u.motion.x;
            float4 here = densityAt(p, fields.atlas, u);
            float density = here.a;
            float3 gradient = densityAt(p, fields.slope, u).rgb;
            // The whole spread's settling density, by the share released: the paused flock
            // settles at it whole, and a share of it at as much of it; at the whole, the body's
            // particles crowd the cells apart.
            float settle = u.swimFlock.y * u.swim.x;
            float crowding = (settle - density) / max(settle, density);
            // Separation where denser than the whole spread settles at; no cohesion where
            // sparser, as at a whole spread, and no alignment.
            float3 apart = (crowding < 0.0 ? u.swimFlock.x * crowding : 0.0) * gradient
                / (density + 1.0);
            float3 steered = apart;
            SwimAround around = swimAroundOf(
                p, identity, u, shocks, fields.atlas, fields.flow, fields.pull, fields.hue,
                fields.hit);
            // The body's forces, a share of each, and the snare's throw of the swimmers
            // (ADR 0440); none at a coupling of 0, so the step is ADR 0433's to the bit.
            float lifted = 0.0;
            float felt = 0.0;
            float glow = 0.0;
            if (u.swimFeel.x > 0.0) {
                SwimFelt body = swimFelt(p, identity, around, u);
                float4 thrown = swimThrown(p, v, identity, u);
                steered += body.a + thrown.xyz;
                lifted = body.top + thrown.w;
                felt = body.hit;
                glow = body.glow;
            }
            // Drawn onto the body's dense parts and carried by them (ADR 0464), each in a shape
            // of its own (ADR 0478); none at 0.
            if (u.swimJoin.x > 0.0) {
                SwimJoined joined = swimJoined(p, v, around, u);
                steered += joined.a - joined.give * apart + swimShaped(
                    v, gradient, identity, swimShapeAt(p, fields.kinds, fields.axes), u);
                lifted += joined.top;
            }
            // The body's flow and spin and the drums' pushes (ADR 0497); none at 0.
            if (u.swimMusic.x > 0.0 || u.swimMusic.y > 0.0) {
                SwimMusic music = swimMusicOf(p, v, identity, swimTopShare * u.softSpeed.z,
                                              around, u);
                steered += music.a;
                lifted += music.lift;
                felt = max(felt, music.hit);
            }
            steered += u.steer.w * (flowAt(p, u.motion.w, u.swimFlock.z) * u.swimFlock.w - v);
            float top = swimTopShare * u.softSpeed.z + lifted;
            if (swimShot(p, u)) {
                float speed = length(v);
                steered += u.swim.y * (speed > 1e-6 ? v / speed : float3(0.0));
                top += u.swim.w;
            }
            float3 from = canvasIn(p, u);
            float r = length(from);
            float wall = u.reach.x * (1.0 - boundSoftStart * u.body.x);
            float3 held = -boundSpring(from, r, wall, u.body.x, u) - gridEdgeBrake(p, v, dt, u);
            // A swimmer on a way the escape field stands over swims out along it (ADR 0497), at
            // the body's pace; one the field has left is held as before.
            float over = u.swimMusic.y > 0.0 ? strandAt(from, r, stored.w, u).x : 0.0;
            bool loose = over > 0.0;
            if (loose) {
                held += u.swimMusic.y * strandPull(p, v, from, r, wall, dt, over, u);
                top = max(top, u.motion.y);
            }
            float struck = float(lights[id].a) * u.hits.x;
            if (felt > 0.0) struck = max(struck, saturate(felt));
            if (u.limits.y > 0.5) {
                v = softSpeed(v, steered, held, top, 0.0, softCeiling(stored.w, 1.0, u), struck,
                              dt, u);
            } else {
                v += (steered + held) * dt;
                float speed = length(v);
                if (speed > top) v *= top / speed;
            }
            p += v * (dt - u.dense.z);
            if (!loose && !puffHolds(identity, u)) stopAtTheGuard(p, v, u);
            positions[id] = float4(p, stored.w);
            velocities[id] = float4(v, density);
            // Lit as the paused flock is, its speed against its own top.
            float depth = (u.viewProjection * float4(p, 1.0)).w;
            float4 paced = float4(v * (u.motion.y / max(top, 1e-4)), density);
            float3 light = particleLight(positions[id], paced, depth, u, around.hue)
                * rsqrt(max(u.swim.x, swimLightShare));
            float brightest = max(light.r, max(light.g, light.b));
            // A piano glint lights a swimmer as the steer pass lights the body.
            light = washed(light, saturate(u.flock.w * struck + 0.25 * glow), u.tint.x,
                           float3(brightest), false)
                * (1.0 + u.hits.z * struck + glow);
            lights[id] = half4(half3(light), half(struck));
        }

        // The swimmers' step, a kernel of its own after the steer, which leaves them alone:
        // inside the steer kernel its code moved the other kernels' rounding apart.
        kernel void swimParticles(device float4 *positions [[buffer(0)]],
                                  device float4 *velocities [[buffer(1)]],
                                  constant FlockUniforms &u [[buffer(2)]],
                                  device float4 *previous [[buffer(4)]],
                                  device half4 *lights [[buffer(5)]],
                                  constant Shock *shocks [[buffer(6)]],
                                  SwimFields fields,
                                  const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                                  const device uint *packed [[buffer(\(PackedFlock.index))]],
                                  uint at [[thread_position_in_grid]]) {
            if (at >= packed[0]) return;
            uint id = packed[\(PackedFlock.header) + at];
            uint identity = identities[id];
            // The packed steer never sees a swimmer, so its streak's start is written here.
            float3 v = velocities[id].xyz;
            float4 stored = positions[id] + float4(v * u.gridShift.w, 0.0);
            if (u.motion.x > 0.0) previous[id] = stored;
            swimStep(id, identity, stored, v, u, shocks, positions, velocities, lights, fields);
        }

        """
}

extension FreeFilaments {
    /// The filaments' source and the swimmers', which the steer pass's source takes as one:
    /// one more piece there is past what the compiler type-checks in time.
    static let withSwimmers =
        source + FiniteFlock.source + SwimmerFeel.source + SwimmerJoin.source + SwimmerShape.source
        + SwimmerMusicShaders.source
        + LargerWorldGrid.membership + VoicePuffShaders.membership + SwimmerShaders.source
        + PackedFlock.source
        + CarriedFlock.source
}
