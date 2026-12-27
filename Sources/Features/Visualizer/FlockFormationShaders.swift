import Choreography

/// The shape library's pull in Metal (ADR 0260), which `FlockShaders` puts beside the swarm's
/// functions. One function serves every 99u formation: a spring from each particle of the Shape
/// Share to its own place on up to two shapes, by its identity, at the weights in
/// `u.shapeWeights`. At weight 0 it returns at once, so no shape costs anything while none is
/// up. The geometric formations' pull (ADR 0248) and a mingle's change to the forces (ADR 0281)
/// sit here beside it.
enum FlockFormationShaders {
    static let source = """
        constant float shapeTau = 6.2831853;
        // The torus knots a variant indexes, as (p, q).
        constant float2 shapeKnots[5] = {
            float2(2.0, 3.0), float2(3.0, 2.0), float2(2.0, 5.0), float2(3.0, 4.0),
            float2(3.0, 5.0)
        };

        // A particle's four numbers for its place on a shape, from its index: x and y the R2
        // low-discrepancy pair, so the places cover a shape evenly where independent hashes
        // would clump, worked in 32-bit fixed point so they keep every bit at any count; z and
        // w independent hashes for the jitter.
        static float4 shapeNumbers(uint id) {
            uint2 r2 = uint2(2147483648u + id * 3242174889u, 2147483648u + id * 2447445414u);
            return float4(float2(r2 >> 8u) * (1.0 / 16777216.0), random01(id * 7u + 201u),
                          random01(id * 7u + 202u));
        }

        // The t in 0 to 2π where t + k sin(m t) / m reaches 2π u: an even spread, by length or
        // by area, along a curve or around a tube whose density goes as 1 + k cos(m t).
        static float shapeEven(float u, float k, float m) {
            float target = shapeTau * u;
            float t = target;
            for (int step = 0; step < 4; step++) {
                t -= (t + k * sin(m * t) / m - target) / (1.0 + k * cos(m * t));
            }
            return t;
        }

        // Which steer kernel this is (`FlockPipelines.steer(for:)`): with the shape library's
        // code at all, with the audio-reactive kinds' too, with the field forms' (ADR 0276),
        // and with the shapes of places'. A frame with no shape up runs the kernel without it,
        // one with no field form up the kernel without theirs, and one with only field forms
        // up the kernel without the places': their registers would cost every particle.
        constant bool steerShapes [[function_constant(0)]];
        constant bool steerMusic [[function_constant(1)]];
        constant bool steerField [[function_constant(2)]];
        constant bool steerPlaces [[function_constant(3)]];
        // With a single field form up, its kind: its guide's code alone, where the compiler
        // otherwise works out the other kinds' guides beside it for every particle. In the
        // audio-reactive kernel, the landscape alone: its code alone, the same way.
        constant uint steerFieldKind [[function_constant(4)]];
        constant bool steerOneField = is_function_constant_defined(steerFieldKind);
        // The kinds the two slots hold, in either order (`ShapePair`), the lower first, 0 for an
        // empty slot: their code alone.
        constant uint steerPairLow [[function_constant(\(FlockPipelines.steerPairIndex))]];
        constant uint steerPairHigh [[function_constant(\(FlockPipelines.steerPairIndex + 1))]];
        constant bool steerPair = is_function_constant_defined(steerPairLow);
        // Whether `kind`'s code is in the kernel at all.
        constant bool steerFountain = steerOneField ? steerFieldKind == 13u
            : !steerPair || steerPairLow == 13u || steerPairHigh == 13u;
        constant bool steerTerrain = steerOneField ? steerFieldKind == 9u || steerFieldKind == 10u
            : !steerPair || steerPairLow == 9u || steerPairHigh == 9u || steerPairLow == 10u
                || steerPairHigh == 10u;
        // With a mingle's code (ADR 0281), picked only while a mingle runs: without it none of
        // the mingle's branches is compiled, and each kernel is as it was before the mingle,
        // where a branch that never ran still moved a compiler's rounding of the rest.
        constant bool steerMingle [[function_constant(5)]];
        // With the code of the features `SteerIdle` groups (ADR 0505), each compiled out of the
        // kernels picked while its uniforms are 0: the melody's, the drums', the rarer looks',
        // the older formations', the stereo sides' and the filaments', and `SteerIdle.shared`'s.
        constant bool steerNotes [[function_constant(6)]];
        constant bool steerDrums [[function_constant(7)]];
        constant bool steerForms [[function_constant(9)]];
        constant bool steerSides [[function_constant(10)]];
        constant bool steerFilaments [[function_constant(13)]];
        constant bool steerColumns [[function_constant(17)]];
        // Runs over the body's particles alone, by `PackedFlock`'s list.
        constant bool steerPacked [[function_constant(\(FlockPipelines.steerPackedIndex))]];

        // The kind a slot holds, `held` in the uniforms, as one the compiler knows.
        static uint steerSlot(float held) {
            uint kind = uint(held + 0.5);
            if (!steerPair) return kind;
            return kind == steerPairLow ? steerPairLow : steerPairHigh;
        }

        // The kind of a shape that is up, which no empty slot's is.
        static uint steerKind(uint kind) {
            if (steerOneField) return steerFieldKind;
            if (!steerPair) return kind;
            return steerPairLow != 0u && kind == steerPairLow ? steerPairLow : steerPairHigh;
        }

        // How much of the fade a particle's own switch from one shape to the other takes.
        constant float shapeWipeEdge = 0.15;

        // Which look particle `id` steers by in a mingle (ADR 0281), 0 the old to 1 the new,
        // at the blend's share `share`. Its own phase on the clock `u.mingle.z` runs a triangle
        // wave, even over 0 to 1 across the particles, and it is on the new side while the wave
        // is under the share: that share of the flock is, and each particle crosses twice a
        // turn, both ways, over a short ease. At share 0 none is and at 1 all are.
        static float mingleSideAt(uint id, float share, constant FlockUniforms &u) {
            float phase = fract(random01(id * 7u + 205u) + u.mingle.z);
            float wave = 1.0 - abs(2.0 * phase - 1.0);
            // How long the change of side takes, `u.mingleShapes.w` of the wave (ADR 0281).
            float edge = u.mingleShapes.w;
            float over = (share * (1.0 + 2.0 * edge) - wave) / (2.0 * edge);
            return smoothstep(0.0, 1.0, over);
        }

        // The side at the blend's share `u.mingle.x`, the same over the body.
        static float mingleSide(uint id, constant FlockUniforms &u) {
            return mingleSideAt(id, u.mingle.x, u);
        }

        \(MinglePatchShaders.source)// The side of particle `id` at `p` in the steer kernel: with patches (ADR 0495), at the
        // share where it is. Their code is compiled in the mingle's twins alone, so the other
        // kernels are as they were.
        static float mingleSide(uint id, float3 p, float crowd,
                                constant FlockUniforms &u) {
            if (steerMingle && u.minglePatch[0].x > 0.0) {
                return mingleSideAt(id, mingleShareAt(p, crowd, u), u);
            }
            return mingleSide(id, u);
        }

        \(FormSpreadShaders.share)\(FlockOrganicShaders.waves)\(FlockOneBodyShaders.source)\(FlockTerrainShaders.source)\(FlockOneBodyShaders.formations)
        // The pull of the geometric formations (ADR 0248), each a spring toward its own shape
        // at its weight in `u.form`, all in the frame of the axis `a`, `b`, `c`: sheets, planes
        // square to the axis; a lattice of lines along all three, each particle drawn to one;
        // rings about the axis, stacked along it a spacing apart, that the flock runs around;
        // columns along it.
        // `form` is `u.form`, or in a mingle (ADR 0281) a particle's scaling of it, which is 0
        // wherever `u.form` is: the branches go by `u.form` alone. With the Form and Field
        // lever over 0 they are one body with the flock (`oneBodyFormation`, ADR 0282), and
        // `body` takes what the particle's light is multiplied by and how far it is kept out
        // of the calm haze's drift; otherwise it is left as it is.
        static float3 formationPull(float3 p, float3 v, float pick, float crowd,
                                    constant FlockUniforms &u, float4 form,
                                    thread float2 &body) {
            // Most looks have no formation: nothing to work out. The axis is unit length.
            if (all(u.form == 0.0)) return float3(0.0);
            if (u.oneBody.x > 0.0) {
                FormationBody one = oneBodyFormation(p, v, pick, crowd, u, form);
                body = float2(one.light, one.cover);
                return one.pull;
            }
            float3 a = u.axis.xyz;
            float3 b = sideOf(a);
            float3 c = cross(a, b);
            float3 local = float3(dot(p, a), dot(p, b), dot(p, c));
            float spacing = u.fold.w;
            float3 off = offGrid(local, spacing);
            float3 pull = float3(0.0);
            pull.x -= form.x * off.x;
            if (u.form.y > 0.0) {
                // Drawn to the line along one axis: off the grid in the other two.
                float3 keep = pick < 0.333 ? float3(0, 1, 1)
                    : (pick < 0.667 ? float3(1, 0, 1) : float3(1, 1, 0));
                pull -= form.y * off * keep;
            }
            if (u.form.z > 0.0) {
                float2 across = local.yz;
                float r = length(across);
                float ring = max(spacing * rint(r / spacing), spacing);
                float2 out = across / max(r, 1e-4);
                pull.x -= form.z * off.x;
                pull.yz -= form.z * (r - ring) * out;
                // Around the ring, slower than the pull.
                pull.yz += 0.15 * form.z * spacing * float2(-out.y, out.x);
            }
            pull.yz -= form.w * off.yz;
            return pull.x * a + pull.y * b + pull.z * c;
        }

        // Whether a mingle runs, in the kernel with its code.
        static bool mingling(constant FlockUniforms &u) { return steerMingle && u.mingle.y > 0.0; }

        // What a mingle (ADR 0281) scales particle `id`'s forces by, by its side's look.
        struct MingleOwn {
            // x pace, y spin, z flow, w attraction.
            float4 forces;
            // The formations' pulls, and the shape's.
            float4 form;
            float shape;
        };

        // 1 everywhere but in a mingle, by the particle's `side`; its pulls give a little at the
        // blend's middle.
        static MingleOwn mingleOwn(float side, constant FlockUniforms &u) {
            MingleOwn own = {float4(1.0), float4(1.0), 1.0};
            if (!mingling(u)) return own;
            float loose = 1.0 - u.mingleShapes.z;
            own.forces = mix(u.mingleFrom, u.mingleTo, side);
            own.form = mix(u.formFrom, u.formTo, side) * loose;
            own.shape = mix(u.mingleShapes.x, u.mingleShapes.y, side) * loose;
            return own;
        }

        // How far the particle of numbers `h` has switched from the first slot's shape to the
        // second's, 0 to 1. The wipe runs toward the shape of the larger code, whichever slot
        // holds it: the stronger shape is always first, so the slots swap halfway through a
        // fade.
        static float shapeSecond(float4 h, float side, constant FlockUniforms &u) {
            float2 weights = u.shapeWeights.xy;
            bool secondLater = u.shapeKinds.z * 16.0 + u.shapeKinds.w
                > u.shapeKinds.x * 16.0 + u.shapeKinds.y;
            // A mingle (ADR 0281) gives each particle the new look's shape by its `side`.
            if (mingling(u) && u.mingle.w >= 0.0) {
                if (abs(u.shapeKinds.z * 16.0 + u.shapeKinds.w - u.mingle.w) < 0.5) return side;
                if (abs(u.shapeKinds.x * 16.0 + u.shapeKinds.y - u.mingle.w) < 0.5)
                    return 1.0 - side;
            }
            float later = (secondLater ? weights.y : weights.x) / (weights.x + weights.y);
            float moment = 0.85 * h.x + 0.15 * h.w;
            float onLater = smoothstep(0.0, 1.0,
                                       (later * (1.0 + shapeWipeEdge) - moment) / shapeWipeEdge);
            return secondLater ? onLater : 1.0 - onLater;
        }

        \(FlockMusicShaders.source)// How far `p` is from its place on shape `kind` in variant `variant`, in the frame of
        // the axis `a`, `b`, `c`: `h` is the particle's numbers, `u.shapeWeights.z` the shape's
        // radius, `u.shapeParams` the phase, twist, pump and spin the music moves. `normal`
        // takes the shape's unit normal at the place, outward where the shape has an outside.
        // The audio-reactive kinds, 8 and up, go to `shapeMusicDelta` with the velocity `v`,
        // and `top` takes the speed they need.
        static float3 shapeDelta(uint kind, float variant, float3 p, float3 v, float4 h,
                                 float3 a, float3 b, float3 c, constant FlockUniforms &u,
                                 thread float3 &normal, thread float &top) {
            if (!steerPlaces) return float3(0.0);
            // Constant, so the shapes of places' code below is compiled out too.
            kind = steerKind(kind);
            if (kind >= 8u) {
                if (!steerMusic) return float3(0.0);
                return shapeMusicDelta(kind, variant, p, v, h, a, b, c, u, normal, top);
            }
            float R = u.shapeWeights.z;
            float4 P = u.shapeParams;
            float3 local = float3(dot(p, a), dot(p, b), dot(p, c));
            float3 target = local;
            float3 n = float3(1.0, 0.0, 0.0);
            if (kind == 1u) {
                // Helix: strands wound about the axis, the twist's turns along its length.
                float strands = max(round(variant), 1.0);
                float strand = floor(h.x * strands);
                float x = (2.0 * h.y - 1.0) * 1.1 * R;
                float angle = shapeTau * strand / strands + P.y * shapeTau * (x / (2.2 * R)) + P.x;
                float r = 0.32 * R + 0.04 * R * (h.z - 0.5);
                target = float3(x, r * cos(angle), r * sin(angle));
                n = float3(0.0, cos(angle), sin(angle));
            } else if (kind == 2u) {
                // Torus knot: the (p, q) the variant indexes, on a tube about the torus's core,
                // even along its length, whose speed goes nearly as s0 + s1 cos(q t).
                float2 knot = shapeKnots[clamp(int(variant + 0.5), 0, 4)];
                float fast = length(float2(0.22 * knot.y, 0.72 * knot.x));
                float slow = length(float2(0.22 * knot.y, 0.28 * knot.x));
                float along = shapeEven(h.x, (fast - slow) / (fast + slow), knot.y);
                float rho = 0.5 * R + 0.22 * R * cos(knot.y * along);
                float turn = knot.x * along + P.w;
                target = float3(0.22 * R * sin(knot.y * along), rho * cos(turn), rho * sin(turn))
                    + 0.04 * R * float3(h.y - 0.5, h.z - 0.5, h.w - 0.5);
                // Out from the tube's core, the torus the knot winds on.
                float tube = cos(knot.y * along);
                n = float3(sin(knot.y * along), tube * cos(turn), tube * sin(turn));
            } else if (kind == 3u) {
                // Galaxy: arms winding out from the center, the twist's turns by the radius,
                // even by area.
                float arms = max(round(variant), 1.0);
                float s = sqrt(h.y);
                float angle = shapeTau * floor(h.x * arms) / arms + P.y * shapeTau * s + P.w
                    + 0.35 * (h.w - 0.5) * (1.0 - 0.5 * s);
                float r = R * s;
                target = float3(0.08 * R * (1.0 - s) * (h.z - 0.5), r * cos(angle), r * sin(angle));
            } else if (kind == 4u) {
                // Sphere: its lobes' swell, the kick's pump on its radius.
                float z = 2.0 * h.x - 1.0;
                float phi = shapeTau * h.y;
                float s = sqrt(max(1.0 - z * z, 0.0));
                float lobes = variant > 0.5 ? 1.0 + 0.15 * cos(variant * phi) * s : 1.0;
                float radius = R * (\(ShapeKind.sphereRadii.rest)
                                    + \(ShapeKind.sphereRadii.pump) * P.z) * lobes;
                target = radius * float3(z, s * cos(phi), s * sin(phi));
                n = float3(z, s * cos(phi), s * sin(phi));
            } else if (kind == 5u) {
                // Torus, turning by the spin, even by area: the outer side is longer.
                float angle = shapeTau * h.x + P.w;
                float phi = shapeEven(h.y, 0.2 / 0.55, 1.0);
                float ring = 0.55 * R + 0.2 * R * cos(phi);
                target = float3(0.2 * R * sin(phi), ring * cos(angle), ring * sin(angle));
                n = float3(sin(phi), cos(phi) * cos(angle), cos(phi) * sin(angle));
            } else if (kind == 6u) {
                // Möbius strip, turning by the spin, even by area: across its width the
                // density goes as 1 + k w, the edge farther out longer.
                float angle = shapeTau * h.x + P.w;
                float edge = 0.2 * R;
                float k = cos(0.5 * angle) / (0.55 * R);
                float rest = edge - 0.5 * k * edge * edge - 2.0 * edge * h.y;
                float width = -2.0 * rest / (1.0 + sqrt(max(1.0 - 2.0 * k * rest, 0.0)));
                float ring = 0.55 * R + width * cos(0.5 * angle);
                target = float3(width * sin(0.5 * angle), ring * cos(angle), ring * sin(angle));
                // Square to the way across the strip and the way along it.
                n = float3(cos(0.5 * angle), -sin(0.5 * angle) * cos(angle),
                           -sin(0.5 * angle) * sin(angle));
            } else if (kind == 7u) {
                // Tunnel: held to a radius about the axis, at the angle the particle is at, and
                // to the nearest of rings a spacing apart that the phase scrolls along the
                // axis; one turn of the phase moves them a spacing, so the wrap is seamless.
                float2 across = local.yz;
                float2 out = across / max(length(across), 1e-4);
                float spacing = u.fold.w;
                float scroll = P.x / shapeTau * spacing;
                float x = spacing * rint((local.x - scroll) / spacing) + scroll;
                target = float3(x, 0.45 * R * out);
                // Its wall faces in, toward the camera flying through it.
                n = float3(0.0, -out);
            } else {
                return float3(0.0);
            }
            normal = n.x * a + n.y * b + n.z * c;
            // A disk has no outside, and a Möbius strip has no side it keeps: their normal turns
            // to the camera, or the strip's seam would show where its normal flips.
            if ((kind == 3u || kind == 6u) && dot(normal, u.noteShape.xyz) > 0.0) normal = -normal;
            float3 d = target - local;
            return d.x * a + d.y * b + d.z * c;
        }

        // What the shape library does to one particle: the springs' pull to its places, how
        // far it is bound to a shape (0 for a free one, whose separation stays whole), and what
        // its light is multiplied by, which comes in with the shape's weight, `u.shapeLook.w`.
        struct ShapeHold {
            float3 pull;
            float bound;
            float light;
            // The shape's normal at the particle's place, for its light.
            float3 normal;
            // The speed a flow needs past the flock's top speed, 0 for none.
            float top;
            // How far the organic treatment's cover holds it, 0 to 1 (ADR 0276).
            float organic;
            // How much of the steering a bound particle gives up the hold lets it give, 1 for
            // all of `shapeGive`.
            float give;
        };

        // How much of its other steering a particle held to a shape gives up as the shape comes
        // in, by its weight alone: the jitter, the kicks and the flow would shake it off its
        // place, at any Shape Share.
        constant float shapeGive = 0.85;

        // The steering toward the flow at the particle, `flowing`, against its velocity `w`.
        static float3 flowPull(float3 flowing, float3 w, constant FlockUniforms &u) {
            return u.steer.w * (flowing * u.bounds.w - w);
        }

        // What the steering is scaled by where `hold` binds a particle to a shape.
        static float shapeGiving(ShapeHold hold, constant FlockUniforms &u) {
            return 1.0 - shapeGive * hold.give * hold.bound * u.shapeLook.w;
        }

        \(FlockOneBodyShaders.around)\(FlockOrganicShaders.source)\(FlockFountainShaders.source)\(FlockFountainBodyShaders.source)
        // The shape library's formations (ADR 0260) on particle `id` at `p`. Only the first
        // Shape Share of the identities take a place: the R2 sequence's places of any first run
        // of indices cover a shape evenly, so a share holds the shape whole, thinner, and the
        // rest flock. With two shapes up, each particle is on one of them: it switches at its
        // own moment as the weights trade, mostly by its place along the shape's own parameter
        // and a little by its own number, so one shape wipes away while the other wipes in,
        // where two springs would hold it at their mean, a blob between the two.
        static ShapeHold shapeHold(float3 p, float3 v, uint id, float side,
                                   constant FlockUniforms &u) {
            ShapeHold hold = {float3(0.0), 0.0, 1.0, float3(0.0), 0.0, 0.0, 1.0};
            if (!steerShapes) return hold;
            float2 weights = u.shapeWeights.xy;
            if (weights.x == 0.0 && weights.y == 0.0) return hold;
            bool held = organicHeld(id, u);
            bool fields = steerField && u.organicA.x > 0.0
                && (organicHasField(steerSlot(u.shapeKinds.x))
                    || organicHasField(steerSlot(u.shapeKinds.z)));
            // A terrain's free particles feel it as one body with them (ADR 0282), and the
            // fountain's jets move every particle (ADR 0283). In the fountain's own kernel they
            // go on, holding nothing, to the one call at the end: a second copy of the jets'
            // code here cost every particle its registers (ADR 0530).
            if (!held && !fields && !(steerOneField && steerFieldKind == 13u)) {
                return steerMusic ? fountainHold(p, v, id, oneBodyAround(p, v, hold, u), u)
                                  : hold;
            }
            float3 a = u.axis.xyz;
            float3 b = sideOf(a);
            float3 c = cross(a, b);
            float4 h = shapeNumbers(id);
            float total = weights.x + weights.y;
            float second = shapeSecond(h, side, u);
            // One call site for both slots, in a loop kept rolled, so the shapes' code is
            // inlined once; the second slot's normal takes over past halfway. A field form
            // (ADR 0276) moves every particle by its slot's share and never falls back to its
            // places; a shape of places holds the Shape Share's.
            float3 normal = float3(0.0);
            bool touched = false;
            float placed = 0.0;
            // The fields' top speed; a shape of places sets `hold.top` itself.
            float flow = 0.0;
            // What the fields' own light multiplies the shapes' by, each by its share.
            float glow = 1.0;
            // In a mingle (ADR 0281) a particle on the side of a look with no shape flocks
            // freely: the new side where the new look has none, and the old side, which
            // `shapeSecond` sends to the empty slot, where the old look had none.
            #pragma clang loop unroll(disable)
            for (uint slot = 0; slot < 2; slot++) {
                float share = slot == 0 ? 1.0 - second : second;
                if (mingling(u)) {
                    float free = u.mingle.w == -1.0 ? side : 0.0;
                    share = weights[slot] > 0.0 ? share * (1.0 - free) : 0.0;
                }
                if (share <= 0.0) continue;
                float2 kind = slot == 0 ? u.shapeKinds.xy : u.shapeKinds.zw;
                uint shape = steerKind(uint(kind.x + 0.5));
                bool leads = slot == 0 || second >= 0.5;
                if (steerField && u.organicA.x > 0.0 && organicHasField(shape)) {
                    // All of it by the particle's share, so the wipe hands the particle over
                    // as it passes, not in the step its share reaches 0.
                    ShapeHold field = organicField(p, v, id, shape, kind.y, total, a, b, c, u);
                    // Summed over the slots, as the places' bound is: with a field in both, a
                    // particle mid-wipe is held whole, not half by each. Its light and its
                    // treatment come in with the shapes' weight, as its pull does, not whole
                    // at the first frame of a change (ADR 0439).
                    float present = share * saturate(u.shapeLook.w);
                    hold.pull += share * field.pull;
                    hold.bound = saturate(hold.bound + share * field.bound);
                    flow += share * field.top;
                    glow *= mix(1.0, field.light, present);
                    hold.organic = saturate(hold.organic + present * field.organic);
                    hold.give -= share * (1.0 - field.give);
                    if (leads) hold.normal = field.normal;
                    touched = true;
                    continue;
                }
                if (!held) continue;
                float top = 0.0;
                hold.pull += total * share * shapeDelta(shape, kind.y, p, v, h, a, b, c, u,
                                                        normal, top);
                hold.top = max(hold.top, share * top);
                // Under the organic treatment a terrain's places are its form, which
                // `organicLight` lights; uncovered, it would dim them as the free flock
                // (ADR 0287).
                if (steerMusic && u.organicA.x > 0.0 && (shape == 9u || shape == 10u)) {
                    hold.organic = saturate(hold.organic + share);
                }
                // The places' shares sum to whole with no field in the mix.
                placed += share;
                if (leads) hold.normal = normal;
                touched = true;
            }
            hold.bound = max(hold.bound, saturate(placed));
            // The fields' speed past the top comes and goes with the shapes' weight, as a
            // stream's does in `shapeMusicDelta`.
            hold.top = max(hold.top, flow * saturate(u.shapeLook.w));
            if (touched) {
                hold.light =
                    glow * mix(1.0, mix(u.shapeLook.y, u.shapeLook.z, second), u.shapeLook.w);
            }
            return steerMusic ? fountainHold(p, v, id, hold, u) : hold;
        }

        // How much of the rim's extra light the shading takes away: an evenly covered additive
        // surface is brightest where it turns from the eye, its light in a pixel going as 1
        // over how squarely it faces.
        constant float shapeRimFlattening = 0.75;
        // The light a face turned from the light keeps.
        constant float shapeShadow = 0.25;
        // How fast the light falls with distance past the shape's center, per radius.
        constant float shapeDimming = 0.6;
        // What the shading is multiplied by, so a shape keeps about the light it had.
        constant float shapeShadeGain = 2.0;

        // How a held particle is lit, for depth (99u's Legibility): its rim flattened; lit
        // from off the camera's axis, `u.shapeLight`, so the near and far faces of a
        // see-through shape differ; and a little dimmer with distance, which also keeps a
        // turning shape from flipping front to back. At `u.shapeLook.w` 0 it changes nothing.
        static float shapeShade(float3 normal, float depth, constant FlockUniforms &u) {
            if (u.shapeLook.w == 0.0) return 1.0;
            float toward = -dot(normal, u.noteShape.xyz);
            float rim = mix(1.0, abs(toward), shapeRimFlattening);
            float lit = mix(shapeShadow, 1.0, max(dot(normal, u.shapeLight.xyz), 0.0));
            float center = u.viewProjection[3].w;
            float dim = exp(-shapeDimming * (depth - center) / u.shapeWeights.z);
            return mix(1.0, shapeShadeGain * rim * lit * dim, u.shapeLook.w);
        }

        """
}
