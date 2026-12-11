import Choreography

/// The shapes' organic treatment in Metal (ADR 0276), which `FlockFormationShaders` puts beside
/// the shape library's pull. For the curves `shapeHold` hands the whole hold to
/// `organicField`, a force field the flock moves through; the other shapes keep their places
/// untreated. `organicFormation` passes the older formations' pull to `organicHold`, which
/// bends the form, varies the pull over it and uncovers part of it. The steer kernel lights a
/// particle through `organicLight`. With `organicA.x`, the prominence, at 0 each
/// returns at once and the shapes are as they were.
enum FlockOrganicShaders {
    /// Whether each kind is drawn as a field, from `ShapeKind.organicField`.
    static let fieldTable: String = ShapeKind.allCases.map {
        String(describing: $0.organicField)
    }.joined(separator: ", ")

    static let source = """
        constant bool organicFields[\(ShapeKind.allCases.count)] = { \(fieldTable) };
        // What the free flock's light is multiplied by with a shape fully present or the
        // camera among its strands, so the form has black around it instead of grain.
        constant float organicFreeLight = 0.08;
        constant float organicFreeLightAmong = 0.06;
        // The depths, in world units, from which a particle starts to show and at which it
        // shows whole, and among the strands in shape radii, where the lens sits in the flock.
        constant float2 organicNear = float2(0.08, 0.35);
        constant float2 organicNearAmong = float2(0.1, 0.45);
        // What a tight particle's and the loosest particle's light are multiplied by.
        constant float organicSkeletonLight = 3.0;
        constant float organicFleshLight = 0.25;
        // The crowding, over the flock's settling density, past which the flesh's light is
        // capped.
        constant float organicFleshCrowd = 1.5;
        // How many buckets the skeleton's particles fall into: two keep to the backbone, the
        // rest each follow a line of their own.
        constant float organicLines = 7.0;
        // How many strands a formation's loose particles hang on, and how far, in shape radii,
        // each particle sits from its strand's line.
        constant float organicStrands = 9.0;
        constant float organicBead = 0.02;
        // The field's skeleton well's width in shape radii, the funnel's width, and the swirl
        // round the guide.
        constant float organicSkeleton = 0.012;
        constant float organicFunnel = 0.8;
        constant float organicSwirl = 1.5;
        // The skeleton's fall: at most this speed toward its line, in shape radii a second,
        // and nearer, a speed that closes `organicCoreRate` of the distance a second. The
        // speed across the line eases to that aim at `organicSettle` a second, as an
        // exponential, so no step overshoots at any frame rate.
        constant float organicFallSpeed = 1.2;
        constant float organicCoreRate = 6.0;
        constant float organicSettle = 30.0;
        // What the flow's drawn speed, `organicD.x`, is multiplied by for the carry along the
        // guide.
        constant float organicCarry = 4.0;
        // How fast, per second, the field slows what it holds across its guide.
        constant float organicDrag = 3.0;
        // The top speed the field lets what it holds reach, in shape radii a second.
        constant float organicTop = 1.2;
        // What a held particle's light gains, less 1, with the camera among the strands.
        constant float organicAmongLight = 5.0;

        // About -1 to 1: three waves along fixed ways, each turned by a whole multiple of the
        // phase `t`, so a phase wrapped at 2π is seamless.
        static float organicWave(float3 x, float t, float seed) {
            return 0.6 * (sin(dot(x, float3(1.31, 0.67, -0.92)) + t + seed)
                          + sin(dot(x, float3(-0.58, 1.19, 0.83)) - 2.0 * t + 1.7 * seed)
                          + sin(dot(x, float3(0.79, -1.07, 1.23)) + 3.0 * t + 2.9 * seed));
        }

        static float3 organicWave3(float3 x, float t) {
            return float3(organicWave(x, t, 0.0), organicWave(x.yzx, t, 2.1),
                          organicWave(x.zxy, t, 4.3));
        }

        // A particle's own numbers for the treatment, by its identity.
        static float organicNumber(uint id, uint which) {
            return random01(id * 11u + 700u + which);
        }

        // Whether particle `id` is one of the Shape Share's.
        static bool organicHeld(uint id, constant FlockUniforms &u) {
            return float(id) < u.shapeWeights.w * u.grid.w;
        }

        // Whether particle `id` is held whole: one of the Shape Share's within the prominence's
        // share of them.
        static bool organicWhole(uint id, constant FlockUniforms &u) {
            return organicHeld(id, u) && organicNumber(id, 0u) < u.organicA.x;
        }

        // Whether particle `id` sits tight on the form's filaments; only a whole-held one.
        static bool organicTight(uint id, constant FlockUniforms &u) {
            return organicWhole(id, u) && organicNumber(id, 1u) < u.organicA.y;
        }

        // Whether particle `id`, of any share, falls onto a field's skeleton: the tight share
        // of the prominence's.
        static bool organicSkeletal(uint id, constant FlockUniforms &u) {
            return organicNumber(id, 1u) < u.organicA.y * u.organicA.x;
        }

        // How loosely particle `id` follows the form, 0 for a tight one to 1; a leaning one
        // follows from halfway out.
        static float organicLoose(uint id, constant FlockUniforms &u) {
            if (organicTight(id, u)) return 0.0;
            // Most near the form and a few far out, so it frays raggedly.
            float loose = pow(organicNumber(id, 2u), 2.0);
            return organicWhole(id, u) ? loose : 0.5 + 0.5 * loose;
        }

        // The treatment on a formation's pull `hold.pull`, `total` times the way to the
        // particle's place: the place moved by slow noise, which bends the form; a loose
        // particle's place spread from it on its strand, by the thickness there and the kick's
        // shedding; the pull varied over the form and by the bass on its low half; and the
        // particle let go where the cover has left that part of the form. On a curve the same
        // spread drew fog, so a curve is a field instead (`organicField`).
        static void organicHold(thread ShapeHold &hold, float3 p, float3 v, float total, uint id,
                                float3 a, float3 b, float3 c, constant FlockUniforms &u) {
            if (u.organicA.x == 0.0 || total == 0.0) return;
            float R = u.shapeWeights.z;
            float4 A = u.organicA;
            float4 B = u.organicB;
            float4 C = u.organicC;
            float4 D = u.organicD;
            float3 place = p + hold.pull / total + R * u.organicF.xyz;
            float3 x = float3(dot(place, a), dot(place, b), dot(place, c)) / R;
            bool tight = organicTight(id, u);
            float loose = organicLoose(id, u);
            float3 moved = B.z * organicWave3(x * B.w, D.z);
            if (!tight) {
                // A loose particle hangs on one of a few strands, each a copy of the form
                // offset by its own slow field, which peels it off the form and back. All a
                // strand's particles share the field, so it draws a line with black between it
                // and the next, where each particle's own offset would draw fog. The strands
                // also keep a gathered formation from packing into clumps.
                float strand = floor(organicNumber(id, 3u) * organicStrands);
                float reach = 0.3 + 0.7 * fract(strand * 0.618);
                float3 peel = organicWave3(x * 0.9 + strand * float3(1.7, 2.3, 0.9), D.z + strand);
                // Each strand hangs free of the form only along part of it.
                float hangs = smoothstep(-0.2, 0.8, organicWave(x * 0.8, D.z, 1.3 * strand));
                float thick = max(1.0 + C.z * organicWave(x * 1.7, D.y, 5.0), 0.1);
                // Between the form and its strand by the particle's own looseness: a web.
                moved += (A.z + A.w * hangs) * reach * (0.3 + 0.7 * loose) * thick
                    * (1.0 + 1.5 * C.w) * peel;
                float3 own = float3(organicNumber(id, 4u), organicNumber(id, 5u),
                                    organicNumber(id, 9u)) - 0.5;
                moved += organicBead * own;
            }
            // How much of the identities' spread of pull the looseness lets in: none at 0, so
            // a field at the crisp end of its ranges holds as it did before the treatment.
            float spread = saturate(A.z / 0.05);
            float pull = 1.0 - B.x * (0.5 + 0.5 * clamp(organicWave(x * 1.3, -D.y, 3.0), -1.0, 1.0));
            pull *= 1.0 + B.y * saturate(-x.x);
            float lean = dot(x, float3(0.86, 0.45, 0.24));
            // Large patches the cover travels over, and small gaps inside the form.
            // The patches fade as the cover nears whole, so a field can be crisp.
            float cover = C.x + 0.1 + saturate((1.05 - C.x) * 5.0)
                * (0.45 * organicWave(x * 1.1, D.y, 7.0) + 0.2 * organicWave(x * 2.6, D.y, 11.0)
                   + 0.35 * C.y * clamp(lean, -1.0, 1.0));
            float threshold = organicNumber(id, 6u) * (tight ? 0.7 : 1.0);
            float member = smoothstep(threshold - 0.1, threshold + 0.1, cover);
            float strength = member * pull * mix(1.0, tight ? 1.5 : mix(1.0, 0.3, loose), spread)
                * mix(0.35, 1.0, A.x);
            // Across the form only, the way the formation pulls: along it the offset only
            // slid the particle over the form, a standing drift, not a bend.
            float3 offset = R * (moved.x * a + moved.y * b + moved.z * c);
            float inward = length(hold.pull);
            offset = inward > 1e-6 ? dot(offset, hold.pull / inward) * hold.pull / inward
                                   : float3(0.0);
            float3 target = place + offset;
            // Damped at half the critical rate, so a loose particle trails its place instead of
            // ringing round it, which the streaks would draw as hair.
            // Only along the way to its place: the flock's own motion along the form stays.
            float spring = total * strength;
            float3 way = target - p;
            float3 toward = way * (dot(v, way) / max(dot(way, way), 1e-8));
            hold.pull = spring * way - spring / sqrt(max(spring, 1e-4)) * toward;
            hold.organic = member;
        }

        // Whether shape `kind` is drawn as a field the flock moves through (`organicField`):
        // the kinds whose nearest guide point has a closed form.
        static bool organicHasField(uint kind) {
            return kind < \(ShapeKind.allCases.count)u && organicFields[kind];
        }

        // The point of shape `kind`'s guide nearest `q`, in the shape's frame, and the guide's
        // direction there: a helix's strands, a galaxy's arms, a sphere's surface (its
        // direction round the axis), a torus's core ring.
        static float3 organicGuide(uint kind, float variant, float3 q, float R,
                                   constant FlockUniforms &u, thread float3 &tangent,
                                   thread float &girth) {
            float4 P = u.shapeParams;
            girth = 1.0;
            if (kind == 1u) {
                // `organicE.w` strands, continuous: strand k at a turn of k over the count, so
                // a new one is born on the first and drifts off as the count grows. Each its
                // own radius and girth; a new one starts with the first's and takes its own
                // with the count's fraction. It has the first's whole pull from birth: the
                // first's particles that find it nearer stay held.
                float S = u.organicE.w > 0.0 ? u.organicE.w : max(round(variant), 1.0);
                int count = min(int(ceil(S - 1e-3)), 6);
                float fraction = S - float(count - 1);
                float x = clamp(q.x, -1.1 * R, 1.1 * R);
                float twist = P.y * shapeTau / (2.2 * R);
                float base = twist * x + P.x;
                float best = 1e9;
                float3 guide = float3(x, 0.0, 0.0);
                tangent = float3(1.0, 0.0, 0.0);
                float first = 0.32 * R * (1.0 + 0.2 * sin(0.7));
                float firstGirth = 0.5 + fract(0.3);
                for (int k = 0; k < count; k++) {
                    float angle = shapeTau * float(k) / S + base;
                    float r = 0.32 * R * (1.0 + 0.2 * sin(2.3 * float(k) + 0.7));
                    float thick = 0.5 + fract(0.618 * float(k) + 0.3);
                    if (k == count - 1) {
                        r = mix(first, r, saturate(fraction));
                        thick = mix(firstGirth, thick, saturate(fraction));
                    }
                    float3 at = float3(x, r * cos(angle), r * sin(angle));
                    float d = distance(q, at);
                    if (d < best) {
                        best = d;
                        guide = at;
                        tangent = normalize(float3(1.0, -r * sin(angle) * twist,
                                                   r * cos(angle) * twist));
                        girth = thick;
                    }
                }
                return guide;
            }
            if (kind == 3u) {
                float arms = max(round(variant), 1.0);
                float s = clamp(length(q.yz) / R, 0.02, 1.0);
                float base = P.y * shapeTau * s + P.w;
                float k = round((atan2(q.z, q.y) - base) * arms / shapeTau);
                float angle = shapeTau * k / arms + base;
                float turn = P.y * shapeTau * s;
                tangent = normalize(float3(0.0, cos(angle) - turn * sin(angle),
                                           sin(angle) + turn * cos(angle)));
                return float3(0.0, s * R * cos(angle), s * R * sin(angle));
            }
            if (kind == 4u) {
                float radius = R * (0.55 + 0.3 * P.z);
                float3 out = q / max(length(q), 1e-4);
                float3 round = cross(float3(1.0, 0.0, 0.0), out);
                tangent = length(round) > 1e-3 ? normalize(round) : float3(0.0, 1.0, 0.0);
                return out * radius;
            }
            float angle = atan2(q.z, q.y);
            tangent = float3(0.0, -sin(angle), cos(angle));
            return float3(0.0, 0.55 * R * cos(angle), 0.55 * R * sin(angle));
        }

        // Shape `kind` as a field the flock moves through (ADR 0276): no particle has a place.
        // Near the guide a particle is drawn in, its motion across the guide damped, carried
        // along it and swirled round it; a kick throws it out. The tight share by identity
        // also feels a narrow strong well, the skeleton: thin bright lines. Everyone else feels
        // only the wide wells and keeps its own flocking, so the flesh streams and curls
        // through, entering and leaving. The warp bends the guide; the cover and the pull vary
        // the wells along it and over time.
        static ShapeHold organicField(float3 p, float3 v, uint id, uint kind, float variant,
                                      float total, float3 a, float3 b, float3 c,
                                      constant FlockUniforms &u) {
            ShapeHold hold = {float3(0.0), 0.0, 1.0, float3(0.0), 0.0, 0.0, 1.0};
            float R = u.shapeWeights.z;
            float4 A = u.organicA;
            float4 B = u.organicB;
            float4 C = u.organicC;
            float4 D = u.organicD;
            float3 local = float3(dot(p, a), dot(p, b), dot(p, c)) - R * u.organicF.xyz;
            float3 x = local / R;
            float3 warp = R * B.z * organicWave3(x * B.w, D.z);
            float3 tangent;
            float girth;
            float3 guide = organicGuide(kind, variant, local - warp, R, u, tangent, girth) + warp;
            bool tight = organicSkeletal(id, u);
            if (tight) {
                // Most of the skeleton's particles keep to the backbone; the rest each fall
                // onto one of a few lines that peel off it and wander back, the same line for
                // every particle of a bucket, so each draws as one thread.
                float line = floor(organicNumber(id, 3u) * organicLines);
                if (line >= 2.0) {
                    float3 at = guide / R;
                    float peel = smoothstep(-0.3, 0.7, organicWave(at * 0.8, D.z, 1.3 * line));
                    guide += R * (0.08 + A.w) * peel
                        * organicWave3(at * 0.9 + line * float3(1.7, 2.3, 0.9), D.z + line);
                }
            }
            float3 off = local - guide;
            float d = length(off);
            float3 n = off / max(d, 1e-5);
            float pull = 1.0 - B.x * (0.5 + 0.5 * clamp(organicWave(x * 1.3, -D.y, 3.0), -1.0, 1.0));
            pull *= 1.0 + B.y * saturate(-x.x);
            float lean = dot(x, float3(0.86, 0.45, 0.24));
            float cover = saturate(C.x + 0.1 + saturate((1.05 - C.x) * 5.0)
                * (0.45 * organicWave(x * 1.1, D.y, 7.0) + 0.2 * organicWave(x * 2.6, D.y, 11.0)
                   + 0.35 * C.y * clamp(lean, -1.0, 1.0)));
            // Out with the prominence, whole from a tenth of it, so the field leaves as its
            // treatment does and nothing is left of it at 0.
            float present = saturate(A.x / 0.1) * mix(0.3, 1.0, A.x);
            float strength = total * pull * smoothstep(0.2, 0.6, cover) * present;
            // From a filament a few particles wide to a billow several times the mean.
            float thick = girth * exp(1.8 * C.z * organicWave(x * 1.3, D.y, 5.0));
            // The skeleton's narrow well, the flesh's, and a wide weak one that funnels the
            // flock in from around the form.
            float narrow = organicSkeleton * R * thick;
            float flesh = R * (0.03 + 0.5 * A.z + 0.25 * A.w) * thick;
            float wide = R * organicFunnel;
            float inFlesh = exp(-d * d / (flesh * flesh));
            float inWide = exp(-d * d / (wide * wide));
            float3 force;
            float inNarrow = 0.0;
            if (tight) {
                // The skeleton's particles fall toward the line from anywhere in the funnel,
                // their speed across it eased to an aim, which settles them on it.
                inNarrow = exp(-d * d / (4.0 * narrow * narrow));
                float dt = max(u.motion.x, 1e-4);
                float aim = -min(d * organicCoreRate, organicFallSpeed * R)
                    * saturate(strength / max(total, 1e-4));
                float across = dot(v, n);
                force = n * (aim - across) * (1.0 - exp(-organicSettle * dt)) / dt
                    * max(inWide, inFlesh);
            } else {
                float k = strength * (inFlesh + 0.15 * inWide);
                force = -k * off - n * dot(v, n) * 2.0 * sqrt(k);
            }
            // Carried along the guide, each way on its own stretches, and swirled round it.
            float way = organicWave(x * 0.7, D.y, 13.0) > 0.0 ? 1.0 : -1.0;
            float carry = R * organicCarry * u.organicD.x * way;
            float along = dot(v, tangent);
            force += tangent * (carry - along) * strength * 0.1 * inFlesh;
            force += cross(tangent, n) * strength * organicSwirl * d * inFlesh;
            // Held, a particle is slowed toward the field's own motion, so it streams with the
            // form rather than streaking across it.
            force -= (v - tangent * along) * organicDrag * max(inFlesh, 0.5 * inWide);
            // A kick throws the flesh out.
            force += n * strength * C.w * R * 0.6 * inFlesh * (tight ? 0.2 : 1.0);
            hold.pull = force * mix(0.5, 1.0, A.x);
            float near = tight ? max(inNarrow, inFlesh) : inFlesh;
            // Separation gives way wherever the field holds a particle: kept, it would pack the
            // gathered flock into the grid's cells, a lattice of knots.
            hold.bound = max(max(inNarrow, inFlesh), inWide);
            // The field keeps the flock's own steering, its alignment and its cells' escape, by
            // as much as the form is faint: at full prominence it gives as a shape's places do.
            hold.give = u.organicA.x;
            hold.normal = (n.x * a + n.y * b + n.z * c);
            hold.light = mix(1.0, u.shapeLook.y, u.shapeLook.w);
            hold.organic = near * smoothstep(0.2, 0.6, cover);
            // The field's own speeds past the flock's top speed, so a slow top doesn't drag its
            // carry, swirl and fall back.
            hold.top = R * organicTop * max(inFlesh, inWide);
            return hold;
        }

        // The organic treatment on the older formations' springs, `pull` from
        // `formationPull` (ADR 0276): every particle, with the sheets', lattice's, rings' and
        // columns' summed weight as the spring.
        static float3 organicFormation(float3 pull, float3 p, float3 v, uint id,
                                       constant FlockUniforms &u) {
            float total = u.form.x + u.form.y + u.form.z + u.form.w;
            if (u.organicA.x == 0.0 || total == 0.0) return pull;
            ShapeHold hold = {pull, 1.0, 1.0, float3(0.0), 0.0, 0.0, 1.0};
            float3 a = u.axis.xyz;
            float3 b = sideOf(a);
            organicHold(hold, p, v, total, id, a, b, cross(a, b), u);
            return hold.pull;
        }

        // A particle's light under the treatment: dimmed away from a focus plane near the
        // shape's center, for depth of field; a free particle dimmed as the shape comes
        // forward; a held one lit warm from the light's side and cool from the other, and
        // brighter or dimmer by its own number, so it reads as one bead among others.
        static float3 organicLight(float3 light, ShapeHold hold, uint id, float depth,
                                   float crowd, constant FlockUniforms &u) {
            if (u.organicA.x == 0.0) return light;
            // Particles fade out nearer the lens than `organicNear`, so a camera among a form's
            // strands sees black between them and not a wall of grain.
            float R = u.shapeWeights.z;
            float2 near = mix(organicNear, organicNearAmong * R, u.organicE.z);
            light *= smoothstep(near.x, near.y, depth);
            if (u.shapeLook.w == 0.0) return light;
            float weight = u.shapeLook.w;
            float focus = u.viewProjection[3].w - u.organicE.x * R;
            float off = (depth - focus) / (0.6 * R);
            // Among the strands most of the form lies far off any one plane, where the depth
            // dimming would take it out; there the near fade alone gives depth.
            float dimming = u.organicE.y * weight * (1.0 - u.organicE.z);
            float soft = mix(1.0, 1.0 / (1.0 + off * off), dimming);
            // Dark from a fifth of the prominence up, so the flock outside the field doesn't
            // fill the frame as fog round a middling showing.
            float free = mix(1.0, organicFreeLight, saturate(5.0 * u.organicA.x));
            free = min(free, mix(1.0, organicFreeLightAmong, u.organicE.z));
            float3 dark = light * soft * mix(1.0, free, weight);
            if (hold.organic <= 0.0) return dark;
            float3 view = u.noteShape.xyz;
            float3 aside = u.shapeLight.xyz - dot(u.shapeLight.xyz, view) * view;
            float side = dot(hold.normal, aside / max(length(aside), 1e-4));
            float3 tone = mix(float3(0.25, 0.5, 1.0), float3(1.0, 0.52, 0.2),
                              smoothstep(-0.7, 0.7, side));
            float3 luma = float3(0.2126, 0.7152, 0.0722);
            float3 toned = tone * (dot(light, luma) / dot(tone, luma));
            // The filaments brighter than the flesh around them.
            float bead = organicNumber(id, 8u);
            bead = (0.45 + 2.75 * bead * bead * bead * bead)
                * mix(organicSkeletonLight, organicFleshLight,
                      organicSkeletal(id, u) ? 0.0 : organicLoose(id, u));
            // The flesh's light capped where it crowds past its settling density, so a dense
            // stretch tops out instead of adding up to a bright soft plateau, a ball; the
            // skeleton's stays, so its lines show through.
            if (!organicSkeletal(id, u)) bead *= min(1.0, organicFleshCrowd / max(crowd, 1e-3));
            // Among the strands the lens sees few of them whole, so each is lit brighter.
            bead *= 1.0 + organicAmongLight * u.organicE.z;
            float3 lit = mix(light, toned, 0.65 * weight) * soft * mix(1.0, bead, weight);
            return mix(dark, lit, hold.organic);
        }

        """
}
