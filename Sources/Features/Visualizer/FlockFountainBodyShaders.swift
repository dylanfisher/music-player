import Choreography

/// The fountain jet's body in Metal (ADR 0290), after `FlockFountainShaders` in the steer
/// kernel's source: the jets entrain the whole flock in a recirculating cell the size of the
/// form, their columns swell and churn, their axis bends and corkscrews, and their lobes
/// billow. `fountainHold` runs it while the body's uniforms aren't 0, and ADR 0283's flow
/// untouched while they are, so the jet there is ADR 0287's to the bit: the body's lines
/// written into that flow, even skipped, changed how the compiler rounded it. So this flow is
/// that one's lines again with the body's among them.
enum FlockFountainBodyShaders {
    static let source = """
        // At whole entrainment: how much farther the structure's nearness reaches, in shape
        // radii, and how much faster the free flock eases to the flow, a second; the cell's
        // speed at no power and its growth with the jets' speed; how much of its speed it
        // gathers toward its core with; and the column's swelling along its length at whole
        // churn, as a power of e.
        constant float fountainEntrainReach = 0.9;
        constant float fountainEntrainRate = 1.8;
        constant float fountainCellSpeed = 0.25;
        constant float fountainCellPerSpeed = 0.35;
        constant float fountainCellGather = 0.35;
        constant float fountainSwell = 0.5;

        // ADR 0283's flow with the body, and what the body adds: how far the particle is
        // covered by the structure, for its light and its separation, which `near` no longer
        // says once the entrainment widens it; the cover under the organic treatment, the
        // light's nearness widened as `near` is, or the cell's lit ring; and the rate a free
        // particle eases to the flow at, by `near`.
        struct FountainBodyFlow {
            FountainFlow flow;
            float cover;
            float litCover;
            float rate;
        };

        // The entrainment on a flow `fountainBodyFlow` has worked out: the structure's
        // nearness reaches farther and the free flock eases to the flow faster, and round each
        // jet a cell the size of the form turns, in toward the axis near the disc, up along
        // the column, out at the head and back down outside it, gathering toward its core, a
        // ring round the axis that wobbles. The ring's core is lit, each particle there toned
        // by its side of the ring. `d` is the distance to the structure over `fountainReach`,
        // `e` the entrainment, and `inJet`, `core` and `sum` the flow's weights.
        static void fountainEntrain(thread FountainBodyFlow &bodied, float3 q, float R,
                                    float reach, float speed, float side, float2 out, float d,
                                    float e, float t, float inJet, float core, float sum) {
            float ax = abs(q.x);
            float r = length(q.yz);
            float size = 0.45 * reach + 0.1;
            float2 middle = float2(0.5 * reach, size)
                + 0.12 * size * float2(organicWave(float3(side, 1.3 * out), 0.5 * t, 11.0),
                                       organicWave(float3(1.3 * out, side), 0.5 * t, 13.0));
            float2 from = float2(ax, r) - middle;
            float far = length(from);
            float2 toward = from / max(far, 1e-3);
            float s = far / size;
            // Round the core fastest a cell's size from it, and in toward it.
            float2 turning = float2(-toward.y, toward.x) * 2.0 * s / (1.0 + s * s)
                - fountainCellGather * smoothstep(0.1, 1.0, s) * toward;
            float pace = fountainCellSpeed + fountainCellPerSpeed * speed;
            float2 round = float2(-out.y, out.x);
            float3 cellWay = pace * (float3(side * turning.x, turning.y * out)
                                     + float3(0.0, 0.25 * round));
            float s2 = far / (1.6 * size);
            float envelope = 1.0 / (1.0 + s2 * s2 * s2 * s2);
            float cell = e * envelope * (1.0 - inJet) * (1.0 - core);
            bodied.flow.velocity = (bodied.flow.velocity * sum + R * cell * cellWay) / (sum + cell);
            float wide = d * fountainReach / (fountainReach + fountainEntrainReach * e);
            bodied.flow.near = max(1.0 / (1.0 + wide * wide), e * envelope);
            float ring = saturate(e) * exp(-2.0 * s * s) * envelope;
            bodied.cover = max(bodied.cover, ring);
            float wideLit = wide * fountainReach / fountainLitReach;
            bodied.litCover = max(1.0 / (1.0 + wideLit * wideLit), ring);
            bodied.rate = fountainFreeRate + fountainEntrainRate * e;
            bodied.flow.out = normalize(mix(bodied.flow.out,
                                            float3(side * toward.x, toward.y * out), ring)
                                        + 1e-4);
        }

        // `fountainFlow` with the body: the drawn values under the panel's levers in
        // `u.fountainBody` and `u.fountainBend`, moved by the drive and a kick.
        static FountainBodyFlow fountainBodyFlow(float3 local, float R,
                                                 constant FlockUniforms &u) {
            float4 drawn = u.fountainShape;
            float4 body = u.fountainBody;
            float4 bent = u.fountainBend;
            float collimation = drawn.y;
            float drive = saturate((u.shapeExtra.y - \(ShapeMusic.rainSpeed))
                                   / \(ShapeMusic.rainPerDrive));
            float power = clamp(drawn.x * (0.55 + 0.6 * drive + 0.15 * u.oneBody.y), 0.0, 1.6);
            float grown = smoothstep(0.1, 0.9, u.fountain.x);
            float t = u.shapeParams.x;
            float3 q = (local - R * u.organicF.xyz) / R - fountainCore;
            float x = q.x;
            float ax = abs(x);
            float side = x >= 0.0 ? 1.0 : -1.0;
            float balance = u.fountain.z;
            float weaker = balance < 0.0 ? -1.0 : 1.0;
            float sidePower = power * (side == weaker && balance != 0.0 ? abs(balance) : 1.0);
            float reach = (0.5 + 1.1 * sidePower) * mix(0.15, 1.0, grown);
            float speed = (0.4 + 1.6 * sidePower) * mix(0.3, 1.0, grown);
            float along = ax / reach;
            // A kick, as strong as the drive, surges the column's girth and the entrainment.
            float since = u.fountain.y;
            float hit = drive * exp(-since / 1.5);
            float e = clamp(body.x * (0.75 + 0.5 * hit), 0.0, 1.25);

            // The axis bends, the two jets an S, and corkscrews from a fifth of the way out,
            // the corkscrew travelling out with the jet and its way turning. The flow is worked
            // out across the bent axis, and its part along the axis carried with the axis's
            // slope, so it follows the bend.
            float2 way = float2(cos(bent.z), sin(bent.z));
            float turn = bent.w * ax - (1.2 + speed) * t;
            float2 coil = float2(cos(turn), sin(turn));
            float kinked = 0.3 * bent.x * smoothstep(0.2, 1.0, along);
            q.yz -= side * bent.y * along * along * way + kinked * coil;
            float2 slope = 2.0 * bent.y * along / reach * way
                + side * kinked * bent.w * float2(-coil.y, coil.x);
            float r = length(q.yz);
            float2 out = q.yz / max(r, 1e-4);
            float2 round = float2(-out.y, out.x);

            // The column: wider by the girth, swelling and thinning along its length by the
            // churn.
            float flare = smoothstep(0.75, 1.2, along);
            float girth = (1.0 + body.y) * (1.0 + 0.35 * hit);
            float width = (mix(0.12, 0.025, collimation)
                           + mix(0.3, 0.03, collimation) * along * along
                           + mix(0.4, 0.2, collimation) * flare)
                * girth * exp(fountainSwell * body.z
                              * organicWave(float3(2.0 * ax, side * 1.3, 0.7), 0.8 * t, 7.0));
            float tip = 1.0 - smoothstep(1.0, 1.35, along);
            float capture = max(2.0 * width, fountainCapture * girth
                                * mix(0.4, 1.0, smoothstep(0.2, 0.8, along)));
            float inJet = exp(-r * r / (capture * capture)) * tip;
            float inChannel = exp(-r * r / (width * width)) * tip;
            float pace = speed * (1.0 - 0.85 * smoothstep(0.55, 1.15, along));
            float zeta = (ax - 0.8 * speed * since) / 0.15;
            float bump = exp(-zeta * zeta);
            pace *= 1.0 - 0.9 * hit * zeta * bump;
            float burst = 1.0 + 3.0 * drive * exp(-since / 0.15) * exp(-ax / 0.15);
            pace *= burst;
            float opening = pace * (0.15 + 2.0 * flare) / reach;
            float spread = r > width ? -mix(3.0, 10.0, collimation) * (r - width) : opening * r;
            // The churn: turbulence through the column, strongest at its edge, where the
            // shear rolls it into billows.
            float edge = (r - width) / max(width, 0.05);
            float3 jetWay = float3(side * pace, spread * out)
                + body.z * pace * (0.35 + 0.65 * exp(-edge * edge))
                    * organicWave3(q * 2.2 + side * 1.7, 1.3 * t);

            float core = exp(-(r * r + x * x) / (fountainCoreRadius * fountainCoreRadius));
            float3 coreWay = float3(side * 0.7 * speed * burst, -1.5 * r * out);

            float disc = mix(0.45, 1.0, drawn.w);
            float thick = 0.035 + 0.08 * r;
            float inDisc = exp(-x * x / (thick * thick))
                * (1.0 - smoothstep(disc, 1.5 * disc, r)) * (1.0 - core);
            float spin = (0.6 + 0.8 * power) * fountainSpin * pow(1.0 + r / 0.2, -1.5);
            float arm = sin(2.0 * atan2(out.y, out.x) - 5.0 * log(r + 0.05) + t);
            float inflow = fountainInflow * mix(0.5, 1.5, drawn.w) * (0.5 + 0.5 * power)
                * (1.0 - 0.3 * (1.0 + arm))
                * (1.0 + 0.1 / (r + 0.05));
            float3 discWay = float3(-3.0 * x, spin * r * round - inflow * out);

            // Billows: the lobes grow by the billow, churn harder and spread out from their
            // middles into the field, where the cell brings them back.
            float2 fromLobe = float2(ax - reach, r);
            float lobe = (0.12 + 0.35 * drawn.z + 0.1 * sidePower) * (1.0 + body.w);
            float inLobe = exp(-dot(fromLobe, fromLobe) / (lobe * lobe));
            float2 spreading = fromLobe / max(length(fromLobe), 0.05);
            float3 lobeWay = (0.06 + 0.4 * drawn.z) * (0.5 + 0.5 * sidePower) * (1.0 + 1.5 * body.w)
                    * organicWave3(q * 3.0 + side * 1.7, t)
                + float3(-side * 0.1, 0.1 * out)
                + body.w * 0.35 * (0.5 + 0.5 * sidePower)
                    * float3(side * spreading.x, spreading.y * out);

            float3 home = float3(0.0, min(r, 0.9 * disc) * out);
            float3 toward = home - q;
            float3 backWay = fountainBackSpeed * toward / max(length(toward), 0.3)
                + float3(0.0, 0.06 * round);
            float back = fountainBack * (1.0 - inJet) * (1.0 - core);

            float sum = inJet + core + inDisc + inLobe + back + 1e-4;
            FountainBodyFlow bodied;
            bodied.flow.velocity = R * (inJet * jetWay + core * coreWay + inDisc * discWay
                                        + inLobe * lobeWay + back * backWay) / sum;
            float toDisc = length(float2(x, max(r - disc, 0.0)));
            float toJet = along < 1.0 ? max(r - width, 0.0)
                                      : max(length(fromLobe) - lobe, 0.0);
            float d = min(toDisc, toJet) / fountainReach;
            bodied.flow.near = 1.0 / (1.0 + d * d);
            float dl = d * fountainReach / fountainLitReach;
            bodied.flow.lit = 1.0 / (1.0 + dl * dl);
            bodied.flow.out = float3(0.0, out);
            bodied.flow.jet = inChannel;
            bodied.flow.held = saturate(max(max(inJet, inLobe), core));
            bodied.flow.knot = hit * bump * inChannel;
            bodied.flow.top = R * 1.3 * max(speed * burst, 0.6);
            bodied.cover = bodied.flow.near;
            bodied.litCover = bodied.flow.lit;
            bodied.rate = fountainFreeRate;
            fountainEntrain(bodied, q, R, reach, speed, side, out, d, e, t, inJet, core, sum);
            bodied.flow.velocity.yz += slope * bodied.flow.velocity.x;
            return bodied;
        }

        // `fountainAround` with the body: the free flock eases to the flow at the body's rate,
        // and its light's cover and separation go by the body's cover.
        static ShapeHold fountainBodyAround(float3 p, float3 v, uint id, ShapeHold hold,
                                            constant FlockUniforms &u) {
            float share = fountainShare(u);
            if (share <= 0.0) return hold;
            float R = u.shapeWeights.z;
            float3 a = u.axis.xyz;
            float3 b = sideOf(a);
            float3 c = cross(a, b);
            float3x3 frame = float3x3(a, b, c);
            FountainBodyFlow bodied = fountainBodyFlow(transpose(frame) * p, R, u);
            FountainFlow flow = bodied.flow;
            bool held = organicHeld(id, u);
            float rate = held ? fountainRate : bodied.rate * flow.near;
            hold.pull += share * rate * (frame * flow.velocity - v);
            float r = length(p);
            float wall = u.reach.x * (1.0 - boundSoftStart * u.body.x);
            if (u.parts[0].w <= 0.0 && r > wall) {
                hold.pull += share * flow.held * u.bounds.y * (1.0 - boundSoftPull * u.body.x)
                    * (r - wall) * p / r;
            }
            hold.top = max(hold.top, share * flow.top * (held ? 1.0 : flow.near));
            float dark = mix(0.04, 1.0, saturate(5.0 * u.organicA.x));
            float lit = dark + flow.lit + 0.8 * flow.jet + 3.0 * flow.knot;
            hold.light *= mix(1.0, lit, share);
            // Under the treatment the cover eases to the light's nearness, as
            // `fountainAround`'s does, or the flock the cell gathers round the jet is lit as a
            // haze (ADR 0287).
            float cover = mix(bodied.cover, bodied.litCover, saturate(5.0 * u.organicA.x));
            hold.organic = max(hold.organic, share * cover);
            hold.bound = max(hold.bound, share * (held ? 1.0 : bodied.cover));
            hold.normal = normalize(mix(hold.normal, frame * flow.out, share) + 1e-4);
            return hold;
        }

        // The jets' part of a particle's hold: with a body, `fountainBodyAround`'s, else
        // ADR 0283's, whose lines stay apart so the compiler rounds them as before.
        static ShapeHold fountainHold(float3 p, float3 v, uint id, ShapeHold hold,
                                      constant FlockUniforms &u) {
            bool bodied = any(u.fountainBody != 0.0) || any(u.fountainBend.xy != 0.0);
            return bodied ? fountainBodyAround(p, v, id, hold, u)
                          : fountainAround(p, v, id, hold, u);
        }

        """
}
