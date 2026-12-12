import Choreography

/// The fountain as an astrophysical jet in Metal (ADR 0283). `FlockFormationShaders` puts
/// `source` after the organic treatment's and before `shapeHold`, which hands every particle's hold to
/// `fountainAround`. One flow, set by where a particle is, moves the whole flock: a disc across
/// the axis swirls and spirals in to a compact core, the core throws it out both ways along the
/// axis in long collimated jets, the jets open into slow churning lobes, and from there it drifts
/// back to the disc's rim. The Shape Share's particles follow the flow closely, the rest by how
/// near the disc, jets and lobes they are; light goes by that nearness and by crowding.
/// `u.fountain.x`, the Fountain Jet lever, scales all of it: at 0 nothing here runs.
enum FlockFountainShaders {
    static let source = """
        // All in shape radii and seconds. The core's place, off the flock's center across the
        // axis, so the disc and jets seldom sit in the middle of the frame.
        constant float3 fountainCore = float3(0.0, 0.3, 0.1);
        // The disc's radius, its spin's rate at the core in radians a second, falling as
        // 1 / (1 + r / 0.2)^1.5 outward so the inner disc winds ahead of the rim, and the speed
        // it spirals in at.
        constant float fountainDisc = 0.8;
        constant float fountainSpin = 3.5;
        constant float fountainInflow = 0.08;
        // The core's radius, where the inflow turns into the jets.
        constant float fountainCoreRadius = 0.12;
        // The speed of the drift back to the disc's rim, and its weight against the disc's,
        // jets' and lobes' flows where those are whole.
        constant float fountainBackSpeed = 0.25;
        constant float fountainBack = 0.3;
        // How fast a held particle's velocity eases to the flow, per second, and a free one's
        // on the structure.
        constant float fountainRate = 3.0;
        constant float fountainFreeRate = 1.2;
        // How far the structure's nearness reaches: a particle this far off it is half near.
        constant float fountainReach = 0.45;
        // The crowding, over the flock's settling density, past which light is divided down,
        // so the core and the disc's arms don't add up to white.
        constant float fountainCrowd = 1.5;

        // The flow at a place in the shape's frame.
        struct FountainFlow {
            // The velocity the flow eases a particle to, in the shape's frame, world units.
            float3 velocity;
            // The way out from the jets' axis, in the shape's frame.
            float3 out;
            // 1 on the disc, jets and lobes, with a long tail.
            float near;
            // How far inside a jet, and a kick's knot's light there.
            float jet;
            float knot;
            // The fastest the flow moves anything, in world units a second.
            float top;
        };

        // How far the jets hold the frame: the fountain's share of the shapes up, at their
        // weight, times the lever. 0 with no fountain up, or with the lever at 0.
        static float fountainShare(constant FlockUniforms &u) {
            if (!steerMusic || u.fountain.x <= 0.0) return 0.0;
            float share = 0.0;
            for (uint slot = 0; slot < 2; slot++) {
                float2 kind = slot == 0 ? u.shapeKinds.xy : u.shapeKinds.zw;
                if (uint(kind.x + 0.5) == 13u && kind.y >= 0.5) share += u.shapeWeights[slot];
            }
            float total = u.shapeWeights.x + u.shapeWeights.y;
            if (share <= 0.0 || total <= 0.0) return 0.0;
            return u.fountain.x * saturate(u.shapeLook.w) * share / total;
        }

        // The flow at `local`, in the shape's frame, for a shape of radius `R`.
        static FountainFlow fountainFlow(float3 local, float R, constant FlockUniforms &u) {
            // The jets' power: mostly the drive, as the rain's speed carries it, a little the
            // level. The jets grow out of the disc as the fountain comes in (`u.fountain.y`).
            float drive = saturate((u.shapeExtra.y - \(ShapeMusic.rainSpeed))
                                   / \(ShapeMusic.rainPerDrive));
            float power = saturate(0.8 * drive + 0.2 * u.oneBody.y);
            float grown = smoothstep(0.1, 0.9, u.fountain.y);
            float t = u.shapeParams.x;
            float3 q = local / R - fountainCore;
            float x = q.x;
            float ax = abs(x);
            float side = x >= 0.0 ? 1.0 : -1.0;
            float r = length(q.yz);
            float2 out = q.yz / max(r, 1e-4);
            float2 round = float2(-out.y, out.x);

            // The jets: long and fast with the drive, short and slow in calm music.
            float reach = (0.35 + 0.85 * power) * mix(0.15, 1.0, grown);
            float speed = (0.4 + 1.6 * power) * mix(0.3, 1.0, grown);
            float along = ax / reach;
            // Narrow near the core, widening slowly, then flaring into the lobe, where the
            // jet slows.
            float flare = smoothstep(0.75, 1.2, along);
            float width = 0.05 + 0.04 * along * along + 0.3 * flare;
            float inJet = exp(-r * r / (4.0 * width * width)) * (1.0 - smoothstep(1.0, 1.35, along));
            float pace = speed * (1.0 - 0.85 * smoothstep(0.55, 1.15, along));
            // A kick sends a knot out along each jet: the particles just behind it are sped
            // up and those just ahead slowed, so they bunch as it travels, and it is lit; it
            // fades over a second or two. At the kick the core's particles leave together.
            float since = u.fountain.z;
            float hit = u.fountain.w * exp(-since / 1.5);
            float zeta = (ax - 0.8 * speed * since) / 0.1;
            float bump = exp(-zeta * zeta);
            pace *= 1.0 - 0.9 * hit * zeta * bump;
            float burst = 1.0 + 2.0 * u.fountain.w * exp(-since / 0.15) * exp(-ax / 0.15);
            pace *= burst;
            // Inside the channel the particles keep their way out, opening with it; outside
            // it they are drawn back in.
            float opening = pace * (0.15 + 2.0 * flare) / reach;
            float spread = r > width ? -3.0 * (r - width) : opening * r;
            float3 jetWay = float3(side * pace, spread * out);

            // The core turns the disc's inflow into the jets.
            float core = exp(-(r * r + x * x) / (fountainCoreRadius * fountainCoreRadius));
            float3 coreWay = float3(side * 0.7 * speed * burst, -1.5 * r * out);

            // The disc: thin, a little thicker outward, spinning faster inward and spiralling
            // in, slower along two arms that wind with the radius and turn with the phase, so
            // it gathers in a spiral.
            float thick = 0.035 + 0.08 * r;
            float inDisc = exp(-x * x / (thick * thick))
                * (1.0 - smoothstep(fountainDisc, 1.5 * fountainDisc, r)) * (1.0 - core);
            float spin = (0.6 + 0.8 * power) * fountainSpin * pow(1.0 + r / 0.2, -1.5);
            float arm = sin(2.0 * atan2(out.y, out.x) - 5.0 * log(r + 0.05) + t);
            float inflow = fountainInflow * (0.5 + power) * (1.0 - 0.3 * (1.0 + arm))
                * (1.0 + 0.1 / (r + 0.05));
            float3 discWay = float3(-3.0 * x, spin * r * round - inflow * out);

            // The lobes: slow, churning, spreading and falling back toward the disc.
            float2 fromLobe = float2(ax - reach, r);
            float lobe = 0.2 + 0.2 * power;
            float inLobe = exp(-dot(fromLobe, fromLobe) / (lobe * lobe));
            float3 lobeWay = (0.12 + 0.3 * power) * organicWave3(q * 3.0 + side * 1.7, t)
                + float3(-side * 0.1, 0.1 * out);

            // Everywhere else, a slow drift back to the disc's rim and round the axis.
            float3 home = float3(0.0, min(r, 0.9 * fountainDisc) * out);
            float3 toward = home - q;
            float3 backWay = fountainBackSpeed * toward / max(length(toward), 0.3)
                + float3(0.0, 0.06 * round);
            float back = fountainBack * (1.0 - inJet) * (1.0 - core);

            float sum = inJet + core + inDisc + inLobe + back + 1e-4;
            FountainFlow flow;
            flow.velocity = R * (inJet * jetWay + core * coreWay + inDisc * discWay
                                 + inLobe * lobeWay + back * backWay) / sum;
            float toDisc = length(float2(x, max(r - fountainDisc, 0.0)));
            float toJet = along < 1.0 ? max(r - width, 0.0)
                                      : max(length(fromLobe) - lobe, 0.0);
            float d = min(toDisc, toJet) / fountainReach;
            flow.near = 1.0 / (1.0 + d * d);
            flow.out = float3(0.0, out);
            flow.jet = inJet;
            flow.knot = hit * bump * inJet;
            flow.top = R * 1.3 * max(speed * burst, 0.6);
            return flow;
        }

        // The jets' part of a particle's hold, added to what `shapeHold` gave: the Shape
        // Share's particles ease to the flow, the rest as near the structure as they are; each
        // is lit by that nearness, brighter in a jet and in a knot, and kept out of the calm
        // haze's drift as near as it is.
        static ShapeHold fountainAround(float3 p, float3 v, uint id, ShapeHold hold,
                                        constant FlockUniforms &u) {
            float share = fountainShare(u);
            if (share <= 0.0) return hold;
            float R = u.shapeWeights.z;
            float3 a = u.axis.xyz;
            float3 b = sideOf(a);
            float3 c = cross(a, b);
            float3x3 frame = float3x3(a, b, c);
            FountainFlow flow = fountainFlow(transpose(frame) * p, R, u);
            bool held = organicHeld(id, u);
            float rate = held ? fountainRate : fountainFreeRate * flow.near;
            hold.pull += share * rate * (frame * flow.velocity - v);
            hold.top = max(hold.top, share * flow.top * (held ? 1.0 : flow.near));
            float lit = 0.2 + 0.9 * flow.near + 0.5 * flow.jet + 1.5 * flow.knot;
            hold.light *= mix(1.0, lit, share);
            hold.organic = max(hold.organic, share * flow.near);
            if (held) hold.normal = normalize(mix(hold.normal, frame * flow.out, share) + 1e-4);
            return hold;
        }

        // What a particle's light is multiplied by where the jets crowd it past
        // `fountainCrowd` times the settling density, `crowd` its density over that.
        static float fountainCrowded(float crowd, constant FlockUniforms &u) {
            float share = fountainShare(u);
            if (share <= 0.0) return 1.0;
            return mix(1.0, min(1.0, fountainCrowd / max(crowd, 1e-3)), share);
        }

        """
}
