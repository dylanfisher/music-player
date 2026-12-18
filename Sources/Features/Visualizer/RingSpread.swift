/// Rings that pull apart (round 4, Alphawave 1:24: "the rings can pull apart - so that there
/// is more empty space between each ring ... rings could have varying space between them, too,
/// and do a kind of like a newton's cradle, but with more of a slinky like feel"). Under the
/// Form and Field lever the rings sit on planes a spacing apart along the formations' axis,
/// concentric in each plane a spacing apart. The lever, `u.lines.y`, widens that spacing both
/// ways, so the stack opens from its middle like a spring, the outer rings moving furthest,
/// and moves each ring off its widened place by a slow wave of its own, so the gaps differ
/// and swing back. Each particle is drawn to its ring's new place by the rings' own spring, a
/// force: nothing moves where a particle is drawn, and no two rings move by the same amount.
/// At 0 the pass doesn't run.
enum RingSpread {
    /// How many times wider the spacing is at the lever's whole, less one.
    static let widest: Float = 1.5
    /// How far a ring sways off its widened place at the lever's whole, as a share of the
    /// widened spacing over the wave's height (about 1.8): at most about a fifth of a gap.
    static let sway: Float = 0.12
    /// How fast the sway's wave moves, against the formations' own waves' clock.
    static let pace: Float = 0.3

    /// The uniform's lane, `lines.y`: the director's Ring Spread, 0 to 1.
    static func uniform(_ lever: Float) -> Float { min(max(lever, 0), 1) }

    /// Whether the ring pass runs on the steer uniforms `u`: the lever over 0, rings in the
    /// look and the formations as one body with the flock.
    static func runs(_ u: FlockUniforms) -> Bool {
        u.lines.y > 0 && u.form.z > 0 && u.oneBody.x > 0
    }

    /// The pass after the steer that adds, to each particle's velocity and place, the rings'
    /// spring toward their widened, swayed places less its pull toward the even ones. A pass of
    /// its own: any change to the steer kernel, even a branch that never ran, moved the
    /// compiler's rounding of the formations at the lever's 0.
    static let source = """
        // Ring Spread (`RingSpread`).
        constant float ringSpreadWidest = \(widest);
        constant float ringSpreadSway = \(sway);
        constant float ringSpreadPace = \(pace);

        // The particle at `x` along the axis, off the plane of its ring once the rings' spacing
        // is widened by the lever `s` and each ring is swayed off its widened place by a wave
        // of its own, at the time `t`.
        static float ringSpreadOff(float x, float spacing, float t, float phase, float s) {
            float wide = spacing * (1.0 + ringSpreadWidest * s);
            float n = rint(x / wide);
            float sway = ringSpreadSway * s * wide
                * organicWave(float3(0.9 * n, 2.1, 0.7 * n), ringSpreadPace * t, phase + 13.0);
            return x - (n * wide + sway);
        }

        // What the rings' spring in `oneBodyFormation` changes by at `p`, with the formations'
        // pulls `form`: its frame, its element and its stiffness as there, its offsets along the
        // axis and out from it the widened ones.
        static float3 ringSpreadPull(float3 p, float4 form, constant FlockUniforms &u) {
            if (form.z <= 0.0 || u.oneBody.x <= 0.0) return float3(0.0);
            float lever = u.oneBody.x;
            float4 M = u.formMeasures;
            float drawn = u.oneBody.w;
            float shown = drawn > 0.0 ? lever : 0.0;
            float t = u.motion.w;
            float spacing = u.fold.w;
            float phase = 17.0 * drawn;
            float3 a0 = u.axis.xyz;
            float3 b0 = sideOf(a0);
            float3 c0 = cross(a0, b0);
            float side = shapeTau * drawn;
            float tilt = shown * oneBodyTilt * (0.4 + 0.6 * fract(7.31 * drawn));
            float3 lean = cos(side) * b0 + sin(side) * c0;
            float3 a = cos(tilt) * a0 + sin(tilt) * lean;
            float3 leaned = cos(tilt) * lean - sin(tilt) * a0;
            float turn = u.oneBody.z - side;
            float3 b = cos(turn) * leaned + sin(turn) * cross(a, leaned);
            float3 c = cross(a, b);
            float3 shift = shown * spacing
                * float3(fract(13.7 * drawn), fract(29.3 * drawn), fract(41.9 * drawn));
            float3 local = float3(dot(p, a), dot(p, b), dot(p, c)) + shift;
            float cellX = rint(local.x / spacing);
            float r = length(local.yz);
            float index = max(rint(r / spacing), 1.0);
            float3 element = oneBodyElement(float3(0.9 * index + 0.37 * cellX, 4.0 * local.yz), t,
                                            lever * M.y, phase);
            float even = local.x - spacing * cellX;
            float wide = ringSpreadOff(local.x, spacing, t, phase, u.lines.y);
            // And out from the axis: the rings in each plane a wider spacing apart, from the
            // first widened place out, each swayed its own way.
            float ring = spacing * (index + element.z);
            float wider = spacing * (1.0 + ringSpreadWidest * u.lines.y);
            float outer = max(rint(r / wider), 1.0);
            float moved = wider * outer + ringSpreadSway * u.lines.y * wider
                * organicWave(float3(0.7 * outer, 0.9 * cellX, 3.3), ringSpreadPace * t,
                              phase + 17.0);
            float2 out = local.yz / max(r, 1e-4);
            float3 change = float3(wide - even, (ring - moved) * out);
            change *= -form.z * M.z * element.x;
            return change.x * a + change.y * b + change.z * c;
        }

        // The pass: a step of the change in the rings' spring, after the steer kernel's own
        // step, on every particle but a swimmer, by its side's formations in a mingle.
        kernel void ringSpreadParticles(
            device float4 *positions [[buffer(0)]], device float4 *velocities [[buffer(1)]],
            constant FlockUniforms &u [[buffer(2)]],
            const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
            uint id [[thread_position_in_grid]]) {
            if (id >= uint(u.grid.w)) return;
            uint identity = identities[id];
            if (u.swim.x > 0.0 && swims(identity, u)) return;
            float4 form = u.form;
            if (u.mingle.y > 0.0) {
                form *= mix(u.formFrom, u.formTo, mingleSide(identity, u))
                    * (1.0 - u.mingleShapes.z);
            }
            float4 stored = positions[id];
            float dt = u.motion.x;
            float3 change = ringSpreadPull(stored.xyz, form, u) * dt;
            velocities[id].xyz += change;
            positions[id] = float4(stored.xyz + change * dt, stored.w);
        }

        """
}
