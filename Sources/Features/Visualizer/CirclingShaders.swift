/// The turning of the quiet flocks and their streaming, by size, in Metal (`CirclingField`, ADR 0642).
enum CirclingShaders {
    /// How far what is round a cell is gathered from, in body radii, and the seconds it takes.
    static let spread: Float = 0.42
    static let gathers: Float = 1.2
    /// How much is round one that turns half as far as it could, in the body's own density.
    static let much: Float = 0.055
    /// How far its own density there counts against that.
    static let knots: Float = 0.04
    /// The seconds the turning takes to come and go, and those it tires and rests over.
    static let turnSeconds: Float = 2.5
    static let tires: Float = 20
    static let rests: Float = 15
    /// How far the axis leans to the one that wanders, against the way the flock goes round.
    static let wanders: Float = 0.35
    /// The pace round the axis and of a stream, in body radii a second, and how fast each is taken.
    static let pace: Float = 0.34
    static let streams: Float = 0.4
    static let grip: Float = 3
    static let turnGrip: Float = 5

    /// How far out those that turn settle, of the arm to the edge of a large flock.
    static let eyes: ClosedRange<Float> = 0.1...1.1
    /// How much is round one from where it opens wider.
    static let crowded: Float = 0.09

    private static let first = CirclingField.firstLane

    static let source = """
        // How much of `temper` is round `place` in the grid, and its slope for a radius.
        static float4 roundOf(float3 temper, float3 place, float radius,
                              texture3d<float, access::sample> round) {
            float reach = 1.5 / float(temperSide);
            float3 dx = float3(reach, 0, 0);
            float3 slope = float3(
                dot(temper, round.sample(worldSampler, place + dx.xyy).xyz
                            - round.sample(worldSampler, place - dx.xyy).xyz),
                dot(temper, round.sample(worldSampler, place + dx.yxy).xyz
                            - round.sample(worldSampler, place - dx.yxy).xyz),
                dot(temper, round.sample(worldSampler, place + dx.yyx).xyz
                            - round.sample(worldSampler, place - dx.yyx).xyz));
            float much = max(dot(temper, round.sample(worldSampler, place).xyz), 0.0);
            return float4(slope * radius / (4.0 * reach * temperReach), much);
        }

        // The way out from the middle of the flock, about 1 long at the edge of a large one.
        static float3 armOf(float4 round) {
            return -\(spread) * round.xyz / (round.w + 0.004);
        }

        // How large the flock is there, 0 to 1, with no size at which it changes. How `dense` it is right
        // there counts against it: a small tight knot has as much round it as a wide thin flock.
        static float largeOf(float much, float dense) {
            float knot = \(knots) * max(dense, 0.0);
            return much * much / (much * much + \(much * much) + knot * knot);
        }

        // One thread a cell: what is round it, and xyz its axis, as long as it turns, w how tired it is.
        kernel void circlingCells(constant FlockUniforms &u [[buffer(2)]],
                                  constant float4 *lanes [[buffer(\(TemperField.lanesIndex))]],
                                  texture3d<float, access::sample> like
                                      [[texture(\(TemperField.likeIndex))]],
                                  texture3d<float, access::sample> going
                                      [[texture(\(TemperField.goingIndex))]],
                                  texture3d<float, access::sample> round
                                      [[texture(\(CirclingField.roundIndex))]],
                                  texture3d<float, access::sample> axes
                                      [[texture(\(CirclingField.axisIndex))]],
                                  texture3d<float, access::write> roundAfter
                                      [[texture(\(CirclingField.roundAfterIndex))]],
                                  texture3d<float, access::write> axesAfter
                                      [[texture(\(CirclingField.axisAfterIndex))]],
                                  uint3 at [[thread_position_in_grid]]) {
            constant float4 *own = lanes + \(first);
            float dt = u.motion.x;
            float radius = own[1].x;
            float3 place = (float3(at) + 0.5) / float(temperSide);
            float3 here = like.sample(worldSampler, place).xyz;
            float4 moved = going.sample(worldSampler, place);
            if (own[0].w > 0.5) {
                roundAfter.write(float4(here, 0.0), at);
                axesAfter.write(float4(0.0), at);
                return;
            }
            // It goes along with the flock.
            float3 drift = moved.xyz / max(moved.w, 0.05);
            float3 from = place - drift * dt / (2.0 * temperReach);
            float apart = 2.0 / float(temperSide);
            float width = 2.0 * temperReach * apart / radius;
            float share = 1.0 - exp(-6.0 * dt * \(spread * spread / gathers) / (width * width));
            float strong = length(here);
            float3 temper = strong > 1e-4 ? here / strong : float3(0.0);
            float3 beside = 0.0;
            float4 turning = 0.0;
            float weight = 0.0;
            for (uint side = 0u; side < 6u; side++) {
                float3 off = apart * (side % 2u == 0u ? 1.0 : -1.0)
                    * float3(side / 2u == 0u, side / 2u == 1u, side / 2u == 2u);
                beside += round.sample(worldSampler, from + off).xyz / 6.0;
                // The axis is shared with the same kind, by how much of it is there.
                float3 there = like.sample(worldSampler, from + off).xyz;
                float alike = strong < 0.004 ? length(there) : max(dot(there, temper), 0.0);
                turning += alike * axes.sample(worldSampler, from + off);
                weight += alike;
            }
            float3 near = mix(round.sample(worldSampler, from).xyz, beside, share);
            near += (here - near) * (1.0 - exp(-dt / \(gathers)));
            roundAfter.write(float4(near, 0.0), at);
            // An empty cell beside a flock takes on its axis, so the flock's edge reads it whole.
            if (strong < 0.004) {
                axesAfter.write(turning / max(weight, 1e-3), at);
                return;
            }
            float4 axis = axes.sample(worldSampler, from);
            axis = mix(axis, turning / max(weight, 1e-4), weight > 1e-3 ? 1.0 - exp(-12.0 * dt) : 0.0);
            // How far the flock goes round its middle here, 1 at the pace it would turn at.
            float4 mine = roundOf(temper, place, radius, round);
            float3 goes = 0.0;
            float step = 1.5 / float(temperSide);
            for (uint side = 0u; side < 3u; side++) {
                float3 off = float3(side == 0u, side == 1u, side == 2u);
                float4 ahead = going.sample(worldSampler, place + step * off);
                float4 behind = going.sample(worldSampler, place - step * off);
                goes += cross(off, ahead.xyz / max(ahead.w, 0.05) - behind.xyz / max(behind.w, 0.05));
            }
            goes *= \(spread) / (\(pace) * 4.0 * step * temperReach);
            // An axis that wanders, each temper's own.
            float t = own[0].z;
            float3 wander = temper.yzx + 0.9 * sin(float3(0.11, 0.083, 0.067) * t + 9.0 * temper);
            float3 way = axis.xyz + goes + \(wanders) * wander;
            float turns = length(axis.xyz);
            float fresh = 1.0 - smoothstep(0.3, 0.8, axis.w - 0.3 * turns);
            float fed = own[0].y * largeOf(mine.w, strong) * fresh;
            float3 goal = fed * way / (length(way) + 0.15);
            axis.xyz += (goal - axis.xyz) * (1.0 - exp(-dt / \(turnSeconds)));
            axis.w += dt * (turns * (1.0 - axis.w) / \(tires) - (1.0 - turns) * axis.w / \(rests));
            axesAfter.write(float4(axis.xyz, saturate(axis.w)), at);
        }

        // The turn of one that lives by itself, after its own step: round its flock's axis, by how
        // much of its own kind is round it, and else along with those beside it, drawn out behind.
        kernel void circlingParticles(device float4 *positions [[buffer(0)]],
                                      device float4 *velocities [[buffer(1)]],
                                      constant FlockUniforms &u [[buffer(2)]],
                                      constant float4 *lanes [[buffer(\(TemperField.lanesIndex))]],
                                      const device uint *tempers [[buffer(\(TemperField.heldIndex))]],
                                      texture3d<float, access::sample> like
                                          [[texture(\(TemperField.likeIndex))]],
                                      texture3d<float, access::sample> going
                                          [[texture(\(TemperField.goingIndex))]],
                                      texture3d<float, access::sample> round
                                          [[texture(\(CirclingField.roundIndex))]],
                                      texture3d<float, access::sample> axes
                                          [[texture(\(CirclingField.axisIndex))]],
                                      const device uint *identities
                                          [[buffer(\(ParticleSort.identitiesIndex))]],
                                      const device uint *parted
                                          [[buffer(\(TemperField.listIndex))]],
                                      uint index [[thread_position_in_grid]]) {
            if (index >= parted[0] || u.motion.x <= 0.0) return;
            uint id = parted[\(PackedFlock.header)u + index];
            constant float4 *own = lanes + \(first);
            float dt = u.motion.x;
            float radius = own[1].x;
            float4 stored = positions[id];
            float3 place = canvasIn(stored.xyz, u) / temperReach * 0.5 + 0.5;
            float3 temper = temperOf(tempers[id] & temperBits);
            float4 mine = roundOf(temper, place, radius, round);
            float dense = dot(temper, like.sample(worldSampler, place).xyz);
            float large = largeOf(mine.w, dense);
            float4 moving = velocities[id];
            float3 v = moving.xyz;
            float3 arm = armOf(mine);
            float each = 0.7 + 0.6 * fract(stored.w * 7411.0);

            // Round the axis: the farther in the slower, but the sooner round, so it shears.
            float3 axis = axes.sample(worldSampler, place).xyz;
            float turns = min(length(axis), 1.0) * large;
            if (turns > 1e-3) {
                float3 pole = normalize(axis);
                float along = dot(arm, pole);
                float3 flat = arm - along * pole;
                float out = length(flat);
                float3 off = flat / max(out, 1e-3);
                float pace = \(pace) * radius * each * out / (out + 0.25);
                // Each has a distance it settles at, so the flock is filled with no ring standing out; and
                // it opens where it is crowded, or it would draw in to a small tight one.
                float eye = mix(\(eyes.lowerBound), \(eyes.upperBound), fract(stored.w * 1931.0))
                    + smoothstep(\(crowded), 3.0 * \(crowded), mine.w)
                    + 1.5 * smoothstep(1.0, 3.0, dense);
                float3 goal = pace * (cross(pole, off) - 0.2 * off)
                    - radius * (0.3 * (out - eye) * off + 0.15 * along * pole);
                v += (goal - v) * (1.0 - exp(-\(turnGrip) * own[0].x * turns * dt));
            }

            // With the others, the less there is round it: those ahead go on, and those behind trail.
            float small = own[0].x * (1.0 - large) * smoothstep(0.0, 0.01, mine.w);
            float4 moved = going.sample(worldSampler, place);
            float3 with = moved.xyz / max(moved.w, 0.02);
            float speed = length(with);
            if (speed > 1e-3) {
                float3 head = with / speed;
                float ahead = dot(arm, head);
                float3 side = arm - ahead * head;
                float3 goal = \(streams) * radius * (0.6 + 0.4 * each)
                    * (1.0 + 0.3 * clamp(ahead, -1.0, 1.0)) * head
                    - 0.12 * radius * (1.0 - 0.6 * clamp(ahead, -1.0, 1.0)) * side;
                v += (goal - v) * (1.0 - exp(-\(grip) * small * dt));
            }
            positions[id].xyz = stored.xyz + (v - moving.xyz) * (dt - u.dense.z);
            velocities[id].xyz = v;
        }

        """
}
