/// The predator, the fright and a particle's turn in Metal (`ShoalField`, ADR 0636).
enum ShoalShaders {
    /// How fast a particle in a dart goes, in body radii a second, how fast it takes that pace, a second,
    /// and how fast it turns, in radians a second, out and then back in.
    static let pace: Float = 1.6
    static let paceBack: Float = 0.8
    static let grip: Float = 20
    static let turns: Float = 24
    static let turnsBack: Float = 9
    /// The share of the particles that take fright, and the most each waits, in seconds.
    static let share: Float = 0.88
    static let waits: Float = 0.04

    /// How shaken a full fright leaves one, in levels of three, and the mean seconds all three drain in.
    static let shakes: Float = 5
    static let shakenSeconds: Float = 12
    /// What being shaken does: how much less one lines up, a second; the pull to what is dense beside it
    /// and the push off it, past so many of the body's settling densities; the pace it slows to, in
    /// radii a second, and how fast.
    static let strays: Float = 2.5
    static let holds: Float = 5
    static let parts: Float = 4.4
    static let settles: Float = 4
    static let slow: Float = 0.2
    static let slows: Float = 16

    private static let first = ShoalField.firstLane

    static let source = """
        struct Predator {
            // xyz where it is, w how fast it goes; xyz its way.
            packed_float4 place;
            packed_float4 way;
            // The best cell to go for, by its rank and index.
            atomic_uint seen;
        };

        static device Predator &predatorIn(device uint *votes) {
            return *reinterpret_cast<device Predator *>(votes + temperTotals + \(TemperField.totals)u);
        }

        static float3 shoalCenter(uint index) {
            uint side = uint(temperSide);
            float3 cell = float3(uint3(index % side, index / side % side, index / (side * side)));
            return ((cell + 0.5) / float(side) * 2.0 - 1.0) * temperReach;
        }

        // `way` turned toward `goal`, both of unit length, by `most` radians at the most.
        static float3 turnedTo(float3 way, float3 goal, float most) {
            float along = clamp(dot(way, goal), -1.0, 1.0);
            float3 across = goal - along * way;
            if (dot(across, across) < 1e-6) {
                across = cross(way, abs(way.y) < 0.8 ? float3(0, 1, 0) : float3(1, 0, 0));
            }
            float turn = min(acos(along), most);
            return normalize(cos(turn) * way + sin(turn) * normalize(across));
        }

        // The predator's own step, one thread: toward the best cell seen in the last step, as far as it is
        // fed and the cell is dense. It strays, more the less there is to go for.
        kernel void shoalMove(device uint *votes [[buffer(\(TemperField.votesIndex))]],
                              constant FlockUniforms &u [[buffer(2)]],
                              constant float4 *lanes [[buffer(\(TemperField.lanesIndex))]],
                              uint id [[thread_position_in_grid]]) {
            if (id > 0u) return;
            constant float4 *own = lanes + \(first);
            device Predator &predator = predatorIn(votes);
            float dt = u.motion.x;
            uint seen = atomic_exchange_explicit(&predator.seen, 0u, memory_order_relaxed);
            float4 place = float4(predator.place);
            float3 way = float4(predator.way).xyz;
            if (own[1].w > 0.5) {
                place = float4(own[1].xyz, 0.0);
                way = own[2].xyz;
                seen = 0u;
            }
            float energy = own[0].x;
            float radius = own[4].y;
            float3 goal = way;
            if (seen != 0u) {
                float food = float(seen >> 17) * (1.0 / 16383.0);
                float3 to = shoalCenter(seen & 0x1FFFFu) - place.xyz;
                goal += 4.0 * smoothstep(0.01, 0.15, food) * to / max(length(to), 1e-4);
            }
            float far = length(place.xyz);
            goal -= 4.0 * smoothstep(2.0, 2.5, far / radius) * place.xyz / max(far, 1e-4);
            float t = own[4].x * 1.7 + own[3].w;
            goal += 0.5 * float3(sin(t), sin(1.3 * t + 2.0), sin(0.8 * t + 4.0));
            way = turnedTo(way, goal / max(length(goal), 1e-4), own[0].w * dt);
            float pace = own[0].z * (0.15 + 0.85 * energy);
            float speed = place.w + (pace - place.w) * (1.0 - exp(-dt / 0.08));
            predator.place = float4(place.xyz + way * speed * dt, speed);
            predator.way = float4(way, 1.0);
        }

        // One thread a cell: xyz the heading that came to it, as long as it is strong, w the seconds
        // since, times that. The waits carry the time they have over, so the fright is as far whatever
        // the steps.
        kernel void shoalCells(device uint *votes [[buffer(\(TemperField.votesIndex))]],
                               constant FlockUniforms &u [[buffer(2)]],
                               constant float4 *lanes [[buffer(\(TemperField.lanesIndex))]],
                               texture3d<float, access::sample> going
                                   [[texture(\(TemperField.goingIndex))]],
                               texture3d<float, access::read> before
                                   [[texture(\(ShoalField.beforeIndex))]],
                               texture3d<float, access::write> after
                                   [[texture(\(ShoalField.afterIndex))]],
                               uint3 at [[thread_position_in_grid]]) {
            constant float4 *own = lanes + \(first);
            float dt = u.motion.x;
            float4 here = own[1].w > 0.5 ? float4(0.0) : before.read(at);
            float strong = length(here.xyz);
            if (strong > 0.0) {
                float age = here.w / strong + dt;
                if (age < own[3].y) {
                    after.write(float4(here.xyz, strong * age), at);
                    return;
                }
            }
            after.write(float4(0.0), at);
            float crowd = max(going.sample(worldSampler, (float3(at) + 0.5) / float(temperSide)).w, 0.0);
            if (crowd < 0.04) return;
            uint index = at.x + uint(temperSide) * (at.y + uint(temperSide) * at.z);
            float3 p = shoalCenter(index);
            float radius = own[4].y;
            device Predator &predator = predatorIn(votes);
            float3 it = float4(predator.place).xyz;
            float3 way = float4(predator.way).xyz;
            // What it sees: the densest, the nearer the better, among those that haven't just fled.
            float rank = saturate(0.3 * crowd) * exp(-1.1 * length(p - it) / radius);
            uint seen = uint(rank * 16383.0);
            if (seen > 0u) {
                atomic_fetch_max_explicit(&predator.seen, seen << 17 | index, memory_order_relaxed);
            }
            uint seed = hash(uint(own[3].w) * 7919u + 77u);
            float width = 2.0 * temperReach / float(temperSide);
            float packed = saturate(crowd);
            float3 heading = 0.0;
            float most = 0.0;
            float since = 0.0;
            for (uint beside = 0u; beside < 27u; beside++) {
                int3 step = int3(int(beside % 3u), int(beside / 3u % 3u), int(beside / 9u)) - 1;
                int3 from = int3(at) + step;
                if (beside == 13u || any(from < 0) || any(from >= temperSide)) continue;
                float4 there = before.read(uint3(from));
                float fright = own[1].w > 0.5 ? 0.0 : length(there.xyz);
                if (fright < \(ShoalField.least)) continue;
                float age = there.w / fright;
                // One that has had its dart hands nothing on.
                if (age > 2.0 * own[3].x) continue;
                float apart = width * length(float3(step));
                float roll = random01((index * 32u + beside) ^ seed);
                float wait = apart / own[2].w * mix(1.3, 0.85, packed) * (0.75 + 0.5 * roll);
                float reached = age + dt - wait;
                if (reached < 0.0) continue;
                float given = fright * exp(-apart / own[3].z * mix(1.6, 0.8, packed));
                // What it passes on leans a little the way the fright goes.
                heading += given * (there.xyz / fright - 0.1 * float3(step) / length(float3(step)));
                most = max(most, given);
                since = max(since, reached);
            }
            // Near the predator's way, from where it is to a little ahead of it: off its path, and on.
            if (own[0].x > 0.0) {
                float3 off = p - it;
                float along = dot(off, way);
                float3 aside = off - along * way;
                float ahead = along - clamp(along, 0.0, 1.2 * own[0].y);
                float away = length(float2(length(aside), ahead)) / own[0].y
                    * (0.8 + 0.4 * random01(index ^ seed));
                float struck = own[0].x * (1.0 - 0.4 * away);
                if (away < 1.0 && struck > most) {
                    heading = 1.2 * aside / max(length(aside), 1e-4) + 0.5 * way;
                    most = struck;
                    since = 0.0;
                }
            }
            if (most < \(ShoalField.least)) return;
            float3 took = most * normalize(heading + 1e-5);
            after.write(float4(took, most * since), at);
        }

        // The turn of one that lives by itself, after its own step: to its place's heading while its dart
        // lasts, then back in to those like it. Only its way and its pace change. It carries the time
        // since in its mark, over its temper, since at its pace it can outrun the fright it took.
        kernel void shoalParticles(device float4 *positions [[buffer(0)]],
                                   device float4 *velocities [[buffer(1)]],
                                   constant FlockUniforms &u [[buffer(2)]],
                                   constant float4 *lanes [[buffer(\(TemperField.lanesIndex))]],
                                   device uint *tempers [[buffer(\(TemperField.heldIndex))]],
                                   texture3d<float, access::sample> like
                                       [[texture(\(TemperField.likeIndex))]],
                                   texture3d<float, access::sample> fright
                                       [[texture(\(ShoalField.beforeIndex))]],
                                   const device uint *identities
                                       [[buffer(\(ParticleSort.identitiesIndex))]],
                                   const device uint *parted
                                       [[buffer(\(TemperField.listIndex))]],
                                   uint index [[thread_position_in_grid]]) {
            if (index >= parted[0] || u.motion.x <= 0.0) return;
            uint id = parted[\(PackedFlock.header)u + index];
            constant float4 *own = lanes + \(first);
            uint mark = tempers[id];
            uint clock = mark >> 23 & 127u;
            uint key = identities[id] * 59u + 3307u;
            float4 stored = positions[id];
            float3 place = canvasIn(stored.xyz, u) / temperReach * 0.5 + 0.5;
            float dt = u.motion.x;
            float4 held = 0.0;
            float strong = 0.0;
            float since = (float(clock) - 1.0) / 60.0;
            if (clock == 0u || since < own[3].x) {
                held = fright.sample(worldSampler, place);
                strong = length(held.xyz);
            }
            if (clock == 0u) {
                // Some never take fright, and each of the rest a moment after its place does.
                if (strong < 0.4 * \(ShoalField.least) || random01(key) > \(share)) return;
                since = held.w / strong - \(waits) * random01(key + 1u) - dt;
                if (since <= -dt || since > own[3].x) return;
            }
            float next = since + dt;
            uint shown = next > own[3].y ? 0u
                : min(uint(max(next, 0.0) * 60.0 + random01(key + uint(own[4].x * 480.0))) + 1u, 127u);
            tempers[id] = (mark & ~(127u << 23)) | shown << 23;
            if (since > own[3].x + own[4].z) return;
            float4 moving = velocities[id];
            float speed = max(length(moving.xyz), 1e-3);
            float3 way = moving.xyz / speed;
            float mine = 0.75 + 0.25 * random01(key + 2u);
            if (since < own[3].x) {
                float taken = min(next, dt);
                if (strong > 0.4 * \(ShoalField.least)) {
                    float3 stray = float3(random01(key + 5u), random01(key + 6u), random01(key + 7u)) - 0.5;
                    float3 goal = normalize(canvasOut(held.xyz / strong + 0.1 * stray, u));
                    way = turnedTo(way, goal, \(turns) * mine * taken);
                }
                float pace = \(pace) * own[4].y * (0.94 + 0.12 * random01(key + 3u))
                    * mix(0.6, 1.0, saturate(1.5 * strong));
                speed += max(pace - speed, 0.0) * (1.0 - exp(-\(grip) * taken));
            } else {
                float3 temper = temperOf(mark & temperBits);
                float reach = 2.6 / float(temperSide);
                float3 toLike = float3(
                    dot(temper, like.sample(worldSampler, place + float3(reach, 0, 0)).xyz
                                - like.sample(worldSampler, place - float3(reach, 0, 0)).xyz),
                    dot(temper, like.sample(worldSampler, place + float3(0, reach, 0)).xyz
                                - like.sample(worldSampler, place - float3(0, reach, 0)).xyz),
                    dot(temper, like.sample(worldSampler, place + float3(0, 0, reach)).xyz
                                - like.sample(worldSampler, place - float3(0, 0, reach)).xyz));
                float steep = length(toLike);
                if (steep < 1e-3) return;
                float3 goal = normalize(canvasOut(toLike / steep, u));
                // Less the denser it is where they meet, or they would close to a knot.
                float met = max(dot(temper, like.sample(worldSampler, place).xyz), 0.0);
                float drawn = saturate(4.0 * steep) * (1.0 - (since - own[3].x) / own[4].z)
                    * (1.0 - smoothstep(0.5, 2.0, met));
                way = turnedTo(way, goal, \(turnsBack) * mine * drawn * dt);
                float pace = \(paceBack) * own[4].y * drawn;
                speed += max(pace - speed, 0.0) * (1.0 - exp(-\(grip) * dt));
            }
            float3 v = way * speed;
            positions[id].xyz = stored.xyz + (v - moving.xyz) * (dt - u.dense.z);
            velocities[id].xyz = v;
        }

        // What a fright leaves: how shaken one is, 0 to 3 in the last two bits of its mark, by how strong
        // its fright was, which drains a level at a time, by chance. The shaken line up less, slow, and
        // are drawn only to what is right beside them, where the flock's own pull looks two cells of its
        // grid off: so a torn stretch gathers into small bodies where it lies.
        kernel void shakenParticles(device float4 *positions [[buffer(0)]],
                                    device float4 *velocities [[buffer(1)]],
                                    constant FlockUniforms &u [[buffer(2)]],
                                    constant float4 *lanes [[buffer(\(TemperField.lanesIndex))]],
                                    device uint *tempers [[buffer(\(TemperField.heldIndex))]],
                                    texture3d<float, access::sample> atlas [[texture(0)]],
                                    texture3d<float, access::sample> slope [[texture(1)]],
                                    texture3d<float, access::sample> going
                                        [[texture(\(TemperField.goingIndex))]],
                                    texture3d<float, access::sample> fright
                                        [[texture(\(ShoalField.beforeIndex))]],
                                    const device uint *identities
                                        [[buffer(\(ParticleSort.identitiesIndex))]],
                                    const device uint *parted
                                        [[buffer(\(TemperField.listIndex))]],
                                    uint index [[thread_position_in_grid]]) {
            if (index >= parted[0] || u.motion.x <= 0.0) return;
            uint id = parted[\(PackedFlock.header)u + index];
            constant float4 *own = lanes + \(first);
            uint mark = tempers[id];
            uint clock = mark >> 23 & 127u;
            uint level = mark >> 30;
            if (clock == 0u && level == 0u) return;
            uint identity = identities[id];
            float dt = u.motion.x;
            float4 stored = positions[id];
            float3 q = canvasIn(stored.xyz, u);
            float3 place = q / temperReach * 0.5 + 0.5;
            float since = (float(clock) - 1.0) / 60.0;
            if (clock != 0u && since < own[3].x + own[4].z) {
                if (since < own[3].x) {
                    float strong = length(fright.sample(worldSampler, place).xyz) * own[4].w;
                    uint took = min(uint(\(shakes) * strong + random01(identity * 31u + 5u)), 3u);
                    if (took > level) tempers[id] = (mark & ~(3u << 30)) | took << 30;
                }
                return;
            }
            if (level == 0u) return;
            uint roll = hash(identity * 7919u ^ hash(uint(u.motion.w * 480.0)));
            if (random01(roll) < 3.0 * dt / \(shakenSeconds)) {
                tempers[id] = (mark & ~(3u << 30)) | (level - 1u) << 30;
            }
            float shaken = float(level) / 3.0;
            float4 moving = velocities[id];
            float3 v = moving.xyz;
            float4 moved = going.sample(worldSampler, place);
            float3 a = -\(strays) * shaken * (moved.xyz / max(moved.w, 0.05) - v);
            // How dense it is and which way that rises, by the body's finer grid, or past it the flocks' own.
            float inside = 1.0 - smoothstep(0.84, 0.94, length(q) / u.grid.z);
            float density = 0.0;
            float3 steep = 0.0;
            if (inside > 0.0) {
                density = inside * densityAt(stored.xyz, atlas, u).a;
                steep = inside * densityAt(stored.xyz, slope, u).rgb;
            }
            if (inside < 1.0) {
                float reach = 1.0 / float(temperSide);
                float3 dx = float3(reach, 0, 0);
                float3 rise = float3(
                    going.sample(worldSampler, place + dx.xyy).w - going.sample(worldSampler, place - dx.xyy).w,
                    going.sample(worldSampler, place + dx.yxy).w - going.sample(worldSampler, place - dx.yxy).w,
                    going.sample(worldSampler, place + dx.yyx).w - going.sample(worldSampler, place - dx.yyx).w);
                float unit = (1.0 - inside) * 1.5 * u.steer.z;
                density += unit * moved.w;
                steep += unit * canvasOut(rise / (4.0 * reach * temperReach), u);
            }
            float settle = \(settles) * u.steer.z;
            float crowding = (settle - density) / max(settle, density);
            a += (crowding > 0.0 ? \(holds) : \(parts)) * shaken * crowding * steep / (density + 1.0);
            v += a * dt;
            float speed = length(v);
            float most = \(slow) * own[4].y;
            if (speed > most) {
                v *= (most + (speed - most) * exp(-\(slows) * shaken * dt)) / speed;
            }
            positions[id].xyz = stored.xyz + (v - moving.xyz) * (dt - u.dense.z);
            velocities[id].xyz = v;
        }

        """
}
