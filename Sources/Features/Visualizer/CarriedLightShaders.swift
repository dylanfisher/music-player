/// The light the flocks out of the body carry, in Metal (`CarriedLightField`, ADR 0647). The light of a cell
/// is 1 where it glows as the body mostly does.
enum CarriedLightShaders {
    /// The seconds the light takes to fall to 1/e, in hard and in soft music. A bright one falls faster.
    static let lasts = (hard: Float(5), soft: Float(14))
    /// How far it spreads in a second, in body radii squared.
    static let spreads = (hard: Float(0.015), soft: Float(0.035))
    /// The seconds the body's light takes to be taken up, and a flash's, in hard and in soft music.
    static let takes = (hard: Float(0.1), soft: Float(0.6))
    static let flashTakes = (hard: Float(0.04), soft: Float(0.6))
    /// How long a flash gives its light to a cell, how bright a whole one makes it and how fast it runs
    /// from cell to cell, in body radii a second, in hard and in soft music.
    static let flashGives = (hard: Float(0.12), soft: Float(1))
    static let flashLight = (hard: Float(3), soft: Float(1.6))
    static let flashRuns = (hard: Float(3), soft: Float(1))
    /// How much matter, in the body's own density, passes half of a flash on, and the most of the body's that
    /// counts for that: it has the flash's own arms.
    static let thin: Float = 0.012
    static let bridge: Float = 0.12
    /// The light a particle is left with where its cell is dark, of its own.
    static let dark: Float = 0.5
    /// How much of a cell's light a particle takes, in hard and in soft music, whose bodies are dim.
    static let gains = (hard: Float(1), soft: Float(2))
    /// The density over which a particle glows by all of its cell's light, in hard and in soft music.
    static let dust = (hard: Float(0.35), soft: Float(0.15))

    private static let first = CarriedLightField.firstLane

    /// The `color` of particle `id` by what its cell carries, and `much` of the flocks round it: read at a
    /// place moved by a smooth noise, so no cell shows its edges.
    static let lit = """
        float3 place = canvasIn(positions[id].xyz, u) / temperReach * 0.5 + 0.5;
        float much = going.sample(worldSampler, place).w;
        float3 cell = place * float(temperSide);
        place += 0.6 / float(temperSide)
            * sin(cell.yzx * 1.3 + 1.3 * sin(cell.zxy * 0.8) + float3(0.0, 1.7, 4.1));
        float light = clamp(carriedOf(\(gains.hard), \(gains.soft), lanes)
                            * carried.sample(worldSampler, place).x, 0.0, 2.5);
        float most = carriedOf(\(dust.hard), \(dust.soft), lanes);
        float glow = (0.6 * light + 0.2 * light * light) * smoothstep(0.1 * most, most, much);
        float gives = mix(1.0, \(dark) + glow, lanes[\(first)].x);
        float3 color = float3(lights[id].rgb) * gives;
        // Its hue stays its own as it brightens.
        float gray = dot(color, float3(0.2126, 0.7152, 0.0722));
        color = max(gray + (color - gray) * (1.0 + 0.25 * saturate(gives - 1.0)), 0.0);
        """

    static let source = """
        constant uint carriedAll = 2u * \(TemperField.cells * TemperField.cells * TemperField.cells)u;

        static float carriedOf(float hard, float soft, constant float4 *lanes) {
            return mix(hard, soft, lanes[3].w);
        }

        // A sixteenth of the flock, or less of a big one: the light of the body's particles, in all and in each cell.
        kernel void carriedVote(const device float4 *positions [[buffer(0)]],
                                constant FlockUniforms &u [[buffer(2)]],
                                const device half4 *lights [[buffer(5)]],
                                device atomic_uint *votes [[buffer(\(TemperField.votesIndex))]],
                                const device uint *tempers [[buffer(\(TemperField.heldIndex))]],
                                constant float4 *lanes [[buffer(\(TemperField.lanesIndex))]],
                                const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                                uint index [[thread_position_in_grid]]) {
            uint id = index;
            uint2 all = 0u;
            if (voteTurns(id, identities, u, lanes) && !formLetsGo(tempers[id])) {
                float3 light = float3(lights[id].rgb);
                float bright = clamp(max(light.r, max(light.g, light.b)), 0.0, 8.0);
                all = uint2(1u, uint(bright * 16.0 + 0.5));
                int place = temperAt(temperCellOf(canvasIn(positions[id].xyz, u)));
                if (place >= 0) {
                    atomic_fetch_add_explicit(&votes[2 * place], 1u, memory_order_relaxed);
                    atomic_fetch_add_explicit(&votes[2 * place + 1], uint(bright * 64.0 + 0.5),
                                              memory_order_relaxed);
                }
            }
            #ifdef \(FlockShaders.simdMacro)
            all = simd_sum(all);
            if (!simd_is_first()) return;
            #endif
            if (all.x == 0u) return;
            atomic_fetch_add_explicit(&votes[carriedAll], all.x, memory_order_relaxed);
            atomic_fetch_add_explicit(&votes[carriedAll + 1u], all.y, memory_order_relaxed);
        }

        // One thread a cell, of the body and of the flocks: x its light, and the last flash that ran through it, y how strong, z the
        // seconds since and w its number, 0 for none.
        kernel void carriedCells(device uint *votes [[buffer(\(TemperField.votesIndex))]],
                                 constant FlockUniforms &u [[buffer(2)]],
                                 constant float4 *lanes [[buffer(\(TemperField.lanesIndex))]],
                                 texture3d<float, access::sample> like
                                     [[texture(\(TemperField.likeIndex))]],
                                 texture3d<float, access::sample> going
                                     [[texture(\(TemperField.goingIndex))]],
                                 texture3d<float, access::sample> lit
                                     [[texture(\(FlashField.stateIndices.grid))]],
                                 texture3d<float, access::sample> before
                                     [[texture(\(CarriedLightField.beforeIndex))]],
                                 texture3d<float, access::write> after
                                     [[texture(\(CarriedLightField.afterIndex))]],
                                 uint3 at [[thread_position_in_grid]]) {
            constant float4 *own = lanes + \(first);
            float dt = own[0].x;
            uint latest = uint(own[0].y);
            uint index = at.x + uint(temperSide) * (at.y + uint(temperSide) * at.z);
            bool clear = own[0].z > 0.5;
            uint count = votes[2u * index];
            uint sum = votes[2u * index + 1u];
            if (count > 0u || clear) votes[2u * index] = votes[2u * index + 1u] = 0u;
            // How bright the body mostly is, over some seconds: read as the last step left it, while one
            // thread writes the next.
            device float *usual = reinterpret_cast<device float *>(votes) + carriedAll + 2u;
            float mean = clear ? 0.0 : usual[latest];
            if (all(at == 0u)) {
                float now = clear ? 0.0
                    : float(votes[carriedAll + 1u]) / (16.0 * float(max(votes[carriedAll], 1u)));
                usual[1u - latest] = mean > 0.0 ? mix(mean, now, 1.0 - exp(-dt / 8.0)) : now;
                votes[carriedAll] = votes[carriedAll + 1u] = 0u;
            }
            if (clear) {
                after.write(float4(0.0), at);
                return;
            }
            float cell = 1.0 / float(temperSide);
            float3 place = (float3(at) + 0.5) * cell;
            float4 moved = going.sample(worldSampler, place);
            float body = max(like.sample(worldSampler, place).w, 0.0);
            float matter = max(moved.w, 0.0) + body;
            // It goes along with the flocks, out of the body too, and to what lies beside it, by how much
            // that is.
            float3 from = place - moved.xyz / max(moved.w, 0.05) * dt / (2.0 * temperReach);
            float light = before.sample(worldSampler, from).x;
            float flow = 0.0;
            float beside = 0.0;
            float weight = 0.0;
            for (uint side = 0u; side < 6u; side++) {
                float3 off = cell * (side % 2u == 0u ? 1.0 : -1.0)
                    * float3(side / 2u == 0u, side / 2u == 1u, side / 2u == 2u);
                float there = before.sample(worldSampler, from + off).x;
                float much = max(going.sample(worldSampler, place + off).w, 0.0)
                    + max(like.sample(worldSampler, place + off).w, 0.0);
                flow += (there - light) * much / (much + matter + 0.1);
                beside += there * much;
                weight += much;
            }
            // A cell with nothing in it takes on what is beside it, so a flock's edge reads it whole.
            if (matter < 0.01) {
                after.write(float4(beside / max(weight, 0.01), 0.0, 0.0, 0.0), at);
                return;
            }
            float width = 2.0 * temperReach * cell / own[0].w;
            light += flow / 6.0 * (1.0 - exp(-6.0 * dt * carriedOf(\(spreads.hard), \(spreads.soft), lanes) / (width * width)));
            light *= exp(-dt * (1.0 + 0.4 * light * light)
                         / carriedOf(\(lasts.hard), \(lasts.soft), lanes));
            if (count > 0u && mean > 1e-4) {
                // The body's cells have the light it has there now.
                float its = min(float(sum) / (64.0 * float(count) * mean), 3.0);
                light += (its - light) * body / (matter + 0.02)
                    * (1.0 - exp(-dt / carriedOf(\(takes.hard), \(takes.soft), lanes)));
            }

            // The flash: from the light that travels in the body where it comes to the flock, and then from
            // cell to cell, each after a wait of its own and once a flash.
            float3 flash = before.read(at).yzw;
            flash.y += dt;
            if (flash.y > 2.5) flash = 0.0;
            float number = own[1].x;
            float3 took = 0.0;
            float passed = max(moved.w, 0.0) + min(body, \(bridge));
            if (passed > 0.008) {
                float speed = carriedOf(\(flashRuns.hard), \(flashRuns.soft), lanes);
                float passes = 0.98 * passed / (passed + \(thin));
                for (uint way = 0u; way < 27u; way++) {
                    int3 step = int3(int(way % 3u), int(way / 3u % 3u), int(way / 9u)) - 1;
                    int3 cellThere = int3(at) + step;
                    if (way == 13u || any(cellThere < 0) || any(cellThere >= temperSide)) continue;
                    float3 there = before.read(uint3(cellThere)).yzw;
                    if (there.x < 0.05) continue;
                    // Newer than the last one here, as the numbers come round.
                    float newer = there.z - flash.z;
                    newer += newer < 0.0 ? \(CarriedLightField.flashes).0 : 0.0;
                    if (flash.z > 0.0 && (newer < 0.5 || newer > 1000.0)) continue;
                    uint roll = hash((index * 32u + way) ^ hash(uint(there.z)));
                    float wait = width * length(float3(step)) / speed
                        * (0.7 + 0.6 * float(roll & 1023u) * (1.0 / 1023.0));
                    float reached = there.y + dt - wait;
                    float given = there.x * passes * (0.88 + 0.12 * float(roll >> 10u & 1023u) * (1.0 / 1023.0));
                    if (reached >= 0.0 && given > took.x) took = float3(given, min(reached, dt), there.z);
                }
                float3 inside = (place * 2.0 - 1.0) * temperReach / u.grid.z;
                if (own[1].y > 0.5 && flash.z != number && all(abs(inside) < 0.98)) {
                    float reached = 0.0;
                    for (uint corner = 0u; corner < 4u; corner++) {
                        float3 off = float3(corner == 1u || corner == 2u, corner == 2u || corner == 3u,
                                            corner == 1u || corner == 3u) - 0.5;
                        float4 there = lit.sample(gridSampler, (inside + off * 0.5 * cell * 2.0 * temperReach
                                                                / u.grid.z) * 0.5 + 0.5);
                        reached = max(reached, there.x + there.z);
                    }
                    if (reached > max(took.x, 0.1)) took = float3(min(reached, 1.0), 0.0, number);
                }
                if (took.x > 0.05) flash = took;
            }
            if (flash.y < carriedOf(\(flashGives.hard), \(flashGives.soft), lanes)) {
                float goal = flash.x / (flash.x + 0.25)
                    * carriedOf(\(flashLight.hard), \(flashLight.soft), lanes);
                light += max(goal - light, 0.0)
                    * (1.0 - exp(-dt / carriedOf(\(flashTakes.hard), \(flashTakes.soft), lanes)));
            }
            after.write(float4(light, flash), at);
        }

        // The light of one that lives by itself, as its step left it, by what its cell carries.
        kernel void carriedParticles(const device float4 *positions [[buffer(0)]],
                                     constant FlockUniforms &u [[buffer(2)]],
                                     device half4 *lights [[buffer(5)]],
                                     constant float4 *lanes [[buffer(\(TemperField.lanesIndex))]],
                                     texture3d<float, access::sample> going
                                         [[texture(\(TemperField.goingIndex))]],
                                     texture3d<float, access::sample> carried
                                         [[texture(\(CarriedLightField.beforeIndex))]],
                                     const device uint *parted [[buffer(\(TemperField.listIndex))]],
                                     uint index [[thread_position_in_grid]]) {
            if (index >= parted[0]) return;
            uint id = parted[\(PackedFlock.header)u + index];
            \(lit)
            lights[id].rgb = half3(color);
        }

        """
}
