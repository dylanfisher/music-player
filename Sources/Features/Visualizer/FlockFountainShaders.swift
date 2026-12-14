import Choreography

/// The fountain as an astrophysical jet in Metal (ADR 0283). `FlockFormationShaders` puts
/// `source` after the organic treatment's and before `shapeHold`, which hands every particle's hold to
/// `fountainAround`. One flow, set by where a particle is, moves the whole flock: a disc across
/// the axis swirls and spirals in to a compact core, the core throws it out both ways along the
/// axis in long collimated jets, the jets open into slow churning lobes, and from there it drifts
/// back to the disc's rim. The Shape Share's particles follow the flow closely, the rest by how
/// near the disc, jets and lobes they are; light goes by that nearness and by crowding.
enum FlockFountainShaders {
    static let source = """
        // All in shape radii and seconds. The core's place, off the flock's center across the
        // axis, so the disc and jets seldom sit in the middle of the frame.
        constant float3 fountainCore = float3(0.0, 0.3, 0.1);
        // The disc's spin's rate at the core in radians a second, falling as
        // 1 / (1 + r / 0.2)^1.5 outward so the inner disc winds ahead of the rim, and the speed
        // it spirals in at, at the middle of its drawn range.
        constant float fountainSpin = 3.5;
        constant float fountainInflow = 0.2;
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
        // How far the structure's nearness reaches: a particle this far off it is half near;
        // and its light's, nearer, so the field away from it stays dark.
        constant float fountainReach = 0.45;
        constant float fountainLitReach = 0.12;
        // How far round a jet's channel the jet draws the flock into it, at the least.
        constant float fountainCapture = 0.3;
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
            // How far inside a jet's channel, how far inside the disc, jets, lobes or core, and
            // a kick's knot's light.
            float jet;
            float held;
            float knot;
            // How near for the light, falling faster than `near`.
            float lit;
            // The fastest the flow moves anything, in world units a second.
            float top;
        };

        // How far the jets hold the frame: the fountain's share of the shapes up, at their
        // weight. 0 with no fountain up.
        static float fountainShare(constant FlockUniforms &u) {
            if (!steerMusic || (steerOneField && steerFieldKind != 13u)) return 0.0;
            float share = 0.0;
            for (uint slot = 0; slot < 2; slot++) {
                float2 kind = slot == 0 ? u.shapeKinds.xy : u.shapeKinds.zw;
                if (uint(kind.x + 0.5) == 13u && kind.y >= 0.5) share += u.shapeWeights[slot];
            }
            float total = u.shapeWeights.x + u.shapeWeights.y;
            if (share <= 0.0 || total <= 0.0) return 0.0;
            return saturate(u.shapeLook.w) * share / total;
        }

        // The flow at `local`, in the shape's frame, for a shape of radius `R`. The showing's
        // drawn forces (`FountainJets.Draw`) are in `u.fountainShape` and `u.fountain.z`.
        static FountainFlow fountainFlow(float3 local, float R, constant FlockUniforms &u) {
            float4 drawn = u.fountainShape;
            float collimation = drawn.y;
            // The jets' power: the showing's, raised by the drive, as the rain's speed carries
            // it, and a little by the level. They grow out of the disc as the fountain comes in
            // (`u.fountain.x`).
            float drive = saturate((u.shapeExtra.y - \(ShapeMusic.rainSpeed))
                                   / \(ShapeMusic.rainPerDrive));
            float power = clamp(drawn.x * (0.55 + 0.6 * drive + 0.15 * u.oneBody.y), 0.0, 1.6);
            float grown = smoothstep(0.1, 0.9, u.fountain.x);
            float t = u.shapeParams.x;
            // The core stands off the form's place, which the organic treatment moves
            // (ADR 0287).
            float3 q = (local - R * u.organicF.xyz) / R - fountainCore;
            float x = q.x;
            float ax = abs(x);
            float side = x >= 0.0 ? 1.0 : -1.0;
            float r = length(q.yz);
            float2 out = q.yz / max(r, 1e-4);
            float2 round = float2(-out.y, out.x);
            // The weaker side's share of the power: down the axis where the balance is negative.
            float balance = u.fountain.z;
            float weaker = balance < 0.0 ? -1.0 : 1.0;
            float sidePower = power * (side == weaker && balance != 0.0 ? abs(balance) : 1.0);

            // The jets: long and fast with the power.
            float reach = (0.5 + 1.1 * sidePower) * mix(0.15, 1.0, grown);
            float speed = (0.4 + 1.6 * sidePower) * mix(0.3, 1.0, grown);
            float along = ax / reach;
            // Narrow near the core and widening slowly, the more so the more collimated, then
            // flaring into the lobe, where the jet slows.
            float flare = smoothstep(0.75, 1.2, along);
            float width = mix(0.12, 0.025, collimation) + mix(0.3, 0.03, collimation) * along * along
                + mix(0.4, 0.2, collimation) * flare;
            // A jet draws in what is near its channel, so it is fed along its length as well
            // as from the core; narrower near the core, so its first half is fed from the core
            // and stays narrow.
            float tip = 1.0 - smoothstep(1.0, 1.35, along);
            float capture = max(2.0 * width,
                                fountainCapture * mix(0.4, 1.0, smoothstep(0.2, 0.8, along)));
            float inJet = exp(-r * r / (capture * capture)) * tip;
            float inChannel = exp(-r * r / (width * width)) * tip;
            float pace = speed * (1.0 - 0.85 * smoothstep(0.55, 1.15, along));
            // A kick sends a knot out along each jet, as strong as the drive: the particles
            // just behind it are sped up and those just ahead slowed, so they bunch as it
            // travels, and it is lit; it fades over a second or two. At the kick the core's
            // particles leave together.
            float since = u.fountain.y;
            float hit = drive * exp(-since / 1.5);
            float zeta = (ax - 0.8 * speed * since) / 0.15;
            float bump = exp(-zeta * zeta);
            pace *= 1.0 - 0.9 * hit * zeta * bump;
            float burst = 1.0 + 3.0 * drive * exp(-since / 0.15) * exp(-ax / 0.15);
            pace *= burst;
            // Inside the channel the particles keep their way out, opening with it; outside
            // it they are drawn back in, faster the more collimated.
            float opening = pace * (0.15 + 2.0 * flare) / reach;
            float spread = r > width ? -mix(3.0, 10.0, collimation) * (r - width) : opening * r;
            float3 jetWay = float3(side * pace, spread * out);

            // The core turns the disc's inflow into the jets.
            float core = exp(-(r * r + x * x) / (fountainCoreRadius * fountainCoreRadius));
            float3 coreWay = float3(side * 0.7 * speed * burst, -1.5 * r * out);

            // The disc: thin, a little thicker outward, spinning faster inward and spiralling
            // in, slower along two arms that wind with the radius and turn with the phase, so
            // it gathers in a spiral.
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

            // The lobes: slow, churning, spreading and falling back toward the disc.
            float2 fromLobe = float2(ax - reach, r);
            float lobe = 0.12 + 0.35 * drawn.z + 0.1 * sidePower;
            float inLobe = exp(-dot(fromLobe, fromLobe) / (lobe * lobe));
            float3 lobeWay = (0.06 + 0.4 * drawn.z) * (0.5 + 0.5 * sidePower)
                    * organicWave3(q * 3.0 + side * 1.7, t)
                + float3(-side * 0.1, 0.1 * out);

            // Everywhere else, a slow drift back to the disc's rim and round the axis.
            float3 home = float3(0.0, min(r, 0.9 * disc) * out);
            float3 toward = home - q;
            float3 backWay = fountainBackSpeed * toward / max(length(toward), 0.3)
                + float3(0.0, 0.06 * round);
            float back = fountainBack * (1.0 - inJet) * (1.0 - core);

            float sum = inJet + core + inDisc + inLobe + back + 1e-4;
            FountainFlow flow;
            flow.velocity = R * (inJet * jetWay + core * coreWay + inDisc * discWay
                                 + inLobe * lobeWay + back * backWay) / sum;
            float toDisc = length(float2(x, max(r - disc, 0.0)));
            float toJet = along < 1.0 ? max(r - width, 0.0)
                                      : max(length(fromLobe) - lobe, 0.0);
            float d = min(toDisc, toJet) / fountainReach;
            flow.near = 1.0 / (1.0 + d * d);
            float dl = d * fountainReach / fountainLitReach;
            flow.lit = 1.0 / (1.0 + dl * dl);
            flow.out = float3(0.0, out);
            flow.jet = inChannel;
            flow.held = saturate(max(max(inJet, inLobe), core));
            flow.knot = hit * bump * inChannel;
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
            // The jets and lobes reach past the flock's bound, whose spring the kernel adds
            // later: it is taken back where they hold a particle. A flock split into parts
            // keeps its bounds.
            float r = length(p);
            float wall = u.reach.x * (1.0 - boundSoftStart * u.body.x);
            if (u.parts[0].w <= 0.0 && r > wall) {
                hold.pull += share * flow.held * u.bounds.y * (1.0 - boundSoftPull * u.body.x)
                    * (r - wall) * p / r;
            }
            hold.top = max(hold.top, share * flow.top * (held ? 1.0 : flow.near));
            // Light on dark: the field away from the structure goes nearly black. Under the
            // organic treatment, which dims the free flock itself, the dark rises to whole
            // (ADR 0287), as `organicLight` raises its own dimming, or the two would multiply.
            float dark = mix(0.04, 1.0, saturate(5.0 * u.organicA.x));
            float lit = dark + flow.lit + 0.8 * flow.jet + 3.0 * flow.knot;
            hold.light *= mix(1.0, lit, share);
            // The cover, which keeps a particle out of the calm haze's drift, is the long
            // nearness; under the treatment, which lights a particle by its cover, it eases to
            // the light's nearer one, or the flock filling the ball round the jet is lit as a
            // haze (ADR 0287).
            float cover = mix(flow.near, flow.lit, saturate(5.0 * u.organicA.x));
            hold.organic = max(hold.organic, share * cover);
            // Separation gives way as near the structure as a particle is: kept, it pushes the
            // gathered flock out along the density grid's axes, a cross through the core.
            hold.bound = max(hold.bound, share * (held ? 1.0 : flow.near));
            hold.normal = normalize(mix(hold.normal, frame * flow.out, share) + 1e-4);
            return hold;
        }

        // What a particle's light is multiplied by where the jets crowd it past
        // `fountainCrowd` times the settling density, `crowd` its density over that.
        static float fountainCrowded(float crowd, constant FlockUniforms &u) {
            float share = fountainShare(u);
            if (share <= 0.0) return 1.0;
            // Eased, as a power under 1, so a dense disc stays brighter than the field round it.
            return mix(1.0, pow(min(1.0, fountainCrowd / max(crowd, 1e-3)), 0.6), share);
        }

        """
}
