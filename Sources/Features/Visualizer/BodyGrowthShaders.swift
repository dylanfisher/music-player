import Choreography

/// A composition's body growing out of its own edge (`BodyGrowth`, ADR 0525), in Metal: a pass
/// after the steer, in place of the bound's outline's (`BoundOutlineShaders`), whose change it
/// takes over by the composition's share. It takes back the sphere's spring the steer gave each
/// particle and the flock's pull to the middle, and holds the particle where a field through
/// the space stands over 0: a noise of two octaves in a space bent by a slower wave, leaning one
/// way and falling with the distance from the middle. Inside, a slow push along a way out that
/// turns fills the body to its ends, each particle as far as its own number lets it, so an
/// extension thins toward its tip; the edge turns it back along the field's slope, so it
/// follows an extension's bends. Swimmers are held by the same field (ADR 0614). Forces only:
/// nothing moves where a particle is drawn. The pass runs only while a composition or a calm
/// free look shows, so with neither every other pass is as it was. A showing's
/// second mass is some of the particles grown by the same pull round a middle of its own.
enum BodyGrowthShaders {
    /// The share under which the pass doesn't run.
    static let least: Float = 1e-3

    /// Whether the pass runs for the uniforms `u`.
    static func runs(_ u: FlockUniforms) -> Bool { u.strands.3.w > 0 }

    /// The pass's lanes: the lean and the composition's share; where the noise is sampled from
    /// and its scale; the droop along the camera's `up`, and the length;
    /// the second mass's middle and its share of the flock, and how far the composition takes
    /// it and its size, then how hollow the body is and how far it runs along its lean. All 0
    /// with no composition.
    static func encode(
        _ uniforms: inout FlockUniforms, _ place: Ikebana.Placement, up: SIMD3<Float>
    ) {
        let growth = place.growth
        guard place.share > least, growth.length > 0 else { return }
        uniforms.strands.3 = SIMD4(growth.way * growth.lean, place.share * growth.share)
        uniforms.strands.4 = SIMD4(growth.place, growth.scale)
        uniforms.strands.5 = SIMD4(up * growth.droop, growth.length)
        uniforms.strands.7 = SIMD4(0, 0, growth.hollow, growth.run)
        guard growth.second.share > 0 else { return }
        uniforms.strands.6 = SIMD4(growth.second.at, growth.second.share)
        uniforms.strands.7 = SIMD4(
            place.share, growth.second.size, growth.hollow, growth.run)
    }

    /// The field: how much the noise moves the edge, where the edge stands with the noise at its
    /// middle, and how fast the field falls with the distance, in reaches.
    static let noise: Float = 2.8
    static let size: Float = 0.4
    static let fall: Float = 0.75
    /// How far the slow wave bends the space the noise is sampled in, in reaches.
    static let bend: Float = 0.22
    /// Where the field starts to fall faster, in reaches, and how much: the extensions taper
    /// off unevenly before the grid's guard, whose sphere would cut them off in one arc.
    static let far: Float = 1
    static let farFall: Float = 2.4
    /// How far a hollow body's field falls at its middle, and how far out the hollow ends, in
    /// reaches.
    static let hollowDepth: Float = 3
    static let hollowOut: Float = 0.7
    /// The edge: how deep it is in the field, how much deeper the particles turn back by their
    /// numbers, its pull in reaches a second squared, and the rate at which a particle's speed
    /// out through it is lost.
    static let soft: Float = 0.12
    static let band: Float = 0.14
    static let pull: Float = 5
    static let stop: Float = 6
    /// The speeds, in reaches a second, over which the edge lets go of a particle a hit flung:
    /// held as hard as the rest, a kick's hardest thrown twentieth went 4% less far (ADR 0614).
    /// Most of a calm flock's own speeds are under them, and a throw brings its particles back.
    static let flung: ClosedRange<Float> = 0.4...1
    /// The push out, in reaches a second squared, how far it turns aside, and how far out it
    /// takes the first and the last of the particles by their numbers, in reaches.
    static let push: Float = 0.9
    static let turn: Float = 0.7
    static let ends: ClosedRange<Float> = 0.25...1.5

    /// How much harder than the body the second mass is held: the scene's own pull, which takes
    /// every particle back to the body, left it a faint trail.
    static let secondHold: Float = 3

    static let source = """
        // Four corners' numbers, 0 to 1, by a hash shorter than `random01`'s: a composition's
        // field reads 16 corners a particle, too few and too large for a pattern to show.
        static float4 growthCorners(uint4 x) {
            x = (x ^ (x >> 15)) * 0x2C1B3C6Du;
            return float4(x >> 8) * (1.0 / 16777216.0);
        }

        // An octave of smooth value noise at `x`, its slope in xyz and its value in w.
        static float4 growthOctave(float3 x, uint seed) {
            float3 cell = floor(x);
            int3 i = int3(cell);
            float3 f = x - cell;
            float3 w = f * f * (3.0 - 2.0 * f);
            float3 dw = 6.0 * f * (1.0 - f);
            uint2 px = uint2(uint(i.x), uint(i.x + 1)) * 73856093u;
            uint2 py = uint2(uint(i.y), uint(i.y + 1)) * 19349663u;
            uint2 pz = uint2(uint(i.z), uint(i.z + 1)) * 83492791u;
            uint4 flat = px.xyxy ^ py.xxyy ^ (seed * 0x9E3779B9u);
            float4 low = growthCorners(flat ^ pz.x);
            float4 high = growthCorners(flat ^ pz.y);
            float a = low.x, b = low.y, c = low.z, d = low.w;
            float e = high.x, g = high.y, h = high.z, j = high.w;
            float near = mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
            float far = mix(mix(e, g, w.x), mix(h, j, w.x), w.y);
            float across = mix(mix(b - a, d - c, w.y), mix(g - e, j - h, w.y), w.z);
            float up = mix(mix(c, d, w.x) - mix(a, b, w.x), mix(h, j, w.x) - mix(e, g, w.x), w.z);
            return float4(dw * float3(across, up, far - near), mix(near, far, w.z));
        }

        // Each octave's cells turned their own way, so the body's edges don't line up with
        // the noise's cells.
        constant float3x3 growthTurnA = float3x3(float3(0.36, 0.48, -0.8), float3(-0.8, 0.6, 0.0),
                                                 float3(0.48, 0.64, 0.6));
        constant float3x3 growthTurnB = float3x3(float3(2.0, 1.0, 2.0) / 3.0,
                                                 float3(-2.0, 2.0, 1.0) / 3.0,
                                                 float3(-1.0, -2.0, 2.0) / 3.0);

        // Whether the particle numbered `number` is of the second mass.
        static bool inSecondMass(float number, constant FlockUniforms &u) {
            return steerBuilds && u.strands[6].w > 0.0 && fract(number * 2749.0) < u.strands[6].w;
        }

        // The field at `q` in reaches from the middle, over 0 inside the body, and its slope;
        // `place` is where its noise is sampled from.
        static float4 growthField(float3 q, float r, float3 place, constant FlockUniforms &u) {
            float4 at = float4(place, u.strands[4].w);
            float4 shape = u.strands[5];
            // A body that runs along its lean is long and its noise in strips, or flat and in
            // layers.
            float3 along = u.strands[3].xyz / max(length(u.strands[3].xyz), 1e-4);
            float run = u.strands[7].w;
            float3 squeezed = q - run * dot(q, along) * along;
            #if CANVAS_WIDE
            squeezed = canvasFall(squeezed, u);
            #endif
            float near = length(squeezed);
            // Bent by a slow wave, and hanging down the frame the more the farther out it is.
            float3 bent = squeezed + r * r * shape.xyz
                + \(bend) * sin(2.3 * (q * growthTurnB) + at.xyz);
            #if CANVAS_WIDE
            bent = canvasRead(bent, u);
            #endif
            float4 low = growthOctave(growthTurnA * bent * at.w + at.xyz, 5u);
            float4 high = growthOctave(2.17 * at.w * (growthTurnB * bent) + 1.7 * at.xyz, 11u);
            float3 slope = at.w * (0.65 * low.xyz * growthTurnA
                                   + 0.35 * 2.17 * high.xyz * growthTurnB);
            slope -= run * dot(slope, along) * along;
            #if CANVAS_WIDE
            slope = canvasRead(slope, u);
            #endif
            // Hollow, the middle of the body is empty.
            float core = u.strands[7].z * \(hollowDepth) * saturate(1.0 - r / \(hollowOut));
            float noise = 0.65 * low.w + 0.35 * high.w - 0.5;
            float fall = \(fall) / shape.w;
            float past = max(r - \(far), 0.0);
            float value = \(size) + \(noise) * noise + dot(q, u.strands[3].xyz) - fall * near
                - \(farFall) * past * past - core;
            float inward = 2.0 * \(farFall) * past
                - (core > 0.0 ? u.strands[7].z * \(hollowDepth / hollowOut) : 0.0);
            float3 fallen = (squeezed - run * dot(squeezed, along) * along) / max(near, 1e-3);
            float4 field = float4(\(noise) * slope + u.strands[3].xyz - fall * fallen
                                  - inward * q / max(r, 1e-3), value);
            #if CANVAS_WIDE
            field += canvasWaves(q, u);
            #endif
            return field;
        }

        // The growth's acceleration of the particle numbered `number` at `p`, moving at `v`.
        static float3 growthPull(float3 p, float3 v, float number, constant FlockUniforms &u) {
            float reach = max(u.reach.x, 1e-3);
            float3 q = (canvasIn(p, u) - u.thrown.xyz) / reach;
            float3 place = u.strands[4].xyz;
            // The second mass is a small body of another shape round a middle of its own.
            if (inSecondMass(number, u)) {
                q = (q - u.strands[6].xyz) / u.strands[7].y;
                reach *= u.strands[7].y;
                place = place.zxy + 9.0;
            }
            float r = length(q);
            float4 field = growthField(q, r, place, u);
            float3 in = field.xyz / max(length(field.xyz), 1e-3);
            // Each particle turns back at a depth of its own, so they thin out over the edge
            // and don't pile up on it as a film.
            float own = fract(number * 7411.0);
            float turned = fract(number * 4001.0);
            float deep = field.w - \(band) * turned * turned;
            float edge = saturate((\(soft) - deep) / \(soft));
            float over = min(max(\(0.5 * soft) - deep, 0.0) * 4.0, 1.0);
            float leaving = max(-dot(v, in) / reach, 0.0);
            float held = 1.0 - smoothstep(\(flung.lowerBound), \(flung.upperBound),
                                          length(v) / max(u.reach.x, 1e-3));
            float3 pulled = held * (\(pull) * over + \(stop) * edge * leaving) * in;
            // Each particle's own way out turns the same way as its neighbors', by the noise's
            // slope, and its own number says how far it goes.
            float end = mix(\(ends.lowerBound), \(ends.upperBound), own) * u.strands[5].w;
            float3 out = q / max(r, 1e-3);
            float3 aside = cross(out, in);
            float room = 1.0 - smoothstep(0.7 * end, end, r);
            pulled += \(push) * room * (1.0 - edge) * (out + \(turn) * aside);
            if (inSecondMass(number, u)) pulled *= \(secondHold) / u.strands[7].y;
            #if CANVAS_WIDE
            pulled = canvasOut(pulled + canvasPush(q, number, 1.0 - edge, u), u);
            #endif
            return reach * pulled + u.orbShape.w * canvasIn(p, u);
        }

        // A step of the growth on `v`, the velocity of the particle `stored`: the outline's
        // change by what the composition leaves of it, and the growth's by its share. The
        // velocity alone, which moves the particle from the next step.
        static void bodyGrown(float4 stored, thread float3 &v, constant FlockUniforms &u) {
            float3 from = canvasIn(stored.xyz, u) - u.thrown.xyz;
            if (strandFrees(from, stored.w, u)) return;
            float dt = u.motion.x;
            float share = inSecondMass(stored.w, u) ? u.strands[7].x : u.strands[3].w;
            float3 place = stored.xyz;
            float3 outlinedV = v;
            if (share < 1.0) outlined(place, outlinedV, stored.w, u);
            // The sphere's spring, as the steer gave it.
            float scale = 1.0;
            if (u.parts[0].w > 0.0) {
                uint part = min(uint(fract(stored.w * 3571.0) * u.parts[1].w), 2u);
                from = canvasIn(stored.xyz, u) - u.parts[part].xyz;
                scale = u.parts[2].w;
            }
            float r = length(from);
            if (u.thrown.w < 1.0) thrownBound(u.thrown, from, r);
            float wall = u.reach.x * scale * (1.0 - boundSoftStart * u.body.x);
            float3 given = boundSpring(from, r, wall, u.body.x, u);
            float3 grown = dt * (given + growthPull(stored.xyz, v, stored.w, u))
                * (1.0 - u.selfHold.x);
            v += mix(outlinedV - v, grown, share);
        }

        // The same for a swimmer, whose step holds it by the sphere's spring round the frame's
        // middle, with no parts and no outline. Not on a wide canvas, whose field spreads the
        // body along the displays.
        static void swimmerGrown(float4 stored, thread float3 &v, constant FlockUniforms &u) {
            #if !CANVAS_WIDE
            float3 p = stored.xyz;
            if (strandFrees(p - u.thrown.xyz, stored.w, u)) return;
            float share = inSecondMass(stored.w, u) ? u.strands[7].x : u.strands[3].w;
            float wall = u.reach.x * (1.0 - boundSoftStart * u.body.x);
            float3 pulled = boundSpring(p, length(p), wall, u.body.x, u)
                + growthPull(p, v, stored.w, u) - u.orbShape.w * p;
            v += share * u.motion.x * (1.0 - u.selfHold.x) * pulled;
            #endif
        }

        """
}

extension BoundOutlineShaders {
    /// The outline's source and the growth's, which the flock's source takes as one: one more
    /// piece there is past what the compiler type-checks in time.
    static let withGrowth = source + WideCanvasShaders.field + BodyGrowthShaders.source
}
