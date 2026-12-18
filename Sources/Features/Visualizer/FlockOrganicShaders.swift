import Choreography

/// The shapes' organic treatment in Metal (ADR 0276), which `FlockFormationShaders` puts beside
/// the shape library's pull. For the curves `shapeHold` hands the whole hold to
/// `organicField`, a force field the flock moves through; the other shapes and the older
/// formations keep their places untreated. The steer kernel lights a particle through
/// `organicLight`. With `organicA.x`, the prominence, at 0 each returns at once and the shapes
/// are as they were.
enum FlockOrganicShaders {
    /// The macro at 1 in the library the rebuilt forms' kernel comes from, the mirror's planes',
    /// the tunnel's walls', the columns' pillars' and the rings' hoops' (ADR 0351 to 0354), 0 in
    /// the rest.
    static let rebuiltMacro = "STEER_REBUILT"

    /// Whether each kind is drawn as a field, from `ShapeKind.organicField`.
    static let fieldTable: String = ShapeKind.allCases.map {
        String(describing: $0.organicField)
    }.joined(separator: ", ")

    /// The waves the treatment bends and varies its forms by, which the form-and-field code
    /// (ADR 0282) and the audio-reactive shapes also read, so they come before both.
    static let waves = """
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

        """

    static let source = """
        #ifndef \(rebuiltMacro)
        #define \(rebuiltMacro) 0
        #endif
        constant bool organicFields[\(ShapeKind.allCases.count)] = { \(fieldTable) };
        // How far the knot's tube and the strip's edge reach from the axis, in shape radii
        // (`ShapeProportions.reach`, ADR 0302).
        constant float organicWholeReach = \(ShapeProportions.reach);
        // How far cymatics' standing wave bends each axis, in shape radii, and how fast its
        // bend turns along the other two, in radians a radius (ADR 0390).
        constant float organicBend = 0.25;
        constant float organicBendRate = 2.5;
        // What the free flock's light is multiplied by with a shape fully present, so the form
        // has black around it instead of grain; and with the camera inside the form or close,
        // where the flock round the camera is the frame's depth and the form isn't an object
        // on black.
        constant float organicFreeLight = 0.08;
        constant float organicFreeLightInside = 0.2;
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
        constant float organicAmongLight = 8.0;
        // A coiled helix's beads along its length (ADR 0335).
        constant float organicBeads = 12.0;
        // The nova's core and its lobes' reach in shape radii and its lobing at rest
        // (`NovaForm.Draw.rest`, ADR 0350), and its shell at rest (`ShapeMusic.novaRest`).
        constant float3 organicNovaRest = float3(\(NovaForm.Draw.rest.core), \(NovaForm.Draw.rest.reach),
                                                 \(NovaForm.Draw.rest.lobing));
        constant float organicNovaShell = \(ShapeMusic.novaRest);
        // What a whole throw of the nova's burst accelerates the flock out by, in shape radii
        // a second squared over the field's strength, and the speed it lets the flock reach
        // past the top, in shape radii a second.
        constant float organicNovaThrow = 1.0;
        constant float organicNovaTop = 1.5;
        // The nova's light away from its body: whole within the first distance from its guide,
        // in shape radii, falling to `organicNovaFar` of it at the second.
        constant float2 organicNovaLit = float2(0.15, 0.6);
        constant float organicNovaFar = 0.2;
        // The mirror's planes (ADR 0351): each one's lean from the axis in radians, its bow in
        // shape radii and the bow's wavenumber per radius, all at rest, and its disc's radius.
        constant float organicMirrorLean = 0.7;
        constant float organicMirrorBend = 0.12;
        constant float organicMirrorWave = 2.2;
        constant float organicMirrorExtent = 1.1;
        // The tunnel's walls (ADR 0352): its radius at rest in shape radii, as the old rings',
        // its axis's bend at rest in shape radii, the bend's two waves per radius along the
        // axis, and how far along it the walls reach each way.
        constant float organicTunnelRadius = 0.45;
        constant float organicTunnelBend = 0.3;
        constant float2 organicTunnelWaves = float2(1.3, 0.9);
        constant float organicTunnelLength = 1.3;
        // The columns' pillars (ADR 0353): how many stand, how far out the farthest stands in
        // shape radii, how far along the axis the longest reaches each way, their bend across
        // in shape radii and its wavenumber along them, and the thick ones' girth and the thin
        // ones'.
        constant int organicPillarCount = 3;
        constant float organicPillarSpread = 1.2;
        constant float organicPillarLength = 1.4;
        constant float organicPillarBend = 0.1;
        constant float organicPillarWave = 1.6;
        constant float2 organicPillarGirths = float2(2.4, 1.5);
        // The rings' hoops (ADR 0354): the large hoops' radius and the small ones', in shape
        // radii, how far off the center the large and the small stand, and how much each
        // hoop's radius wobbles round it.
        constant float2 organicHoopRadii = float2(0.8, 0.4);
        constant float2 organicHoopStands = float2(0.2, 0.6);
        constant float organicHoopWobble = 0.1;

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

        // Whether shape `kind` is drawn as a field the flock moves through (`organicField`):
        // the kinds whose nearest guide point has a closed form.
        static bool organicHasField(uint kind) {
            return kind < \(ShapeKind.allCases.count)u && organicFields[kind];
        }

        // The torus knot's point at `t` and its derivative, the (p, q) knot wound on a core of
        // `core` and a tube of `tube`, turned by `spin` about the axis.
        static float3 organicKnotAt(float2 knot, float core, float tube, float spin, float t,
                                    thread float3 &slope) {
            float s = knot.y * t;
            float rho = core + tube * cos(s);
            float turn = knot.x * t + spin;
            float drho = -tube * knot.y * sin(s);
            slope = float3(tube * knot.y * cos(s), drho * cos(turn) - rho * knot.x * sin(turn),
                           drho * sin(turn) + rho * knot.x * cos(turn));
            return float3(tube * sin(s), rho * cos(turn), rho * sin(turn));
        }

        // The torus knot's point nearest `q` (ADR 0302): a candidate for each of its p winds
        // round the axis at `q`'s angle about it, each moved by two Gauss-Newton steps along
        // the curve, the nearest kept. Its core and tube are the old ones times the showing's
        // proportions, `u.shapeForm`; the tube stays inside the core, so the knot never
        // crosses its axis, and within `organicWholeReach` of the axis, so the framing holds it.
        static float3 organicKnot(float variant, float3 q, float R, constant FlockUniforms &u,
                                  thread float3 &tangent) {
            float2 knot = shapeKnots[clamp(int(variant + 0.5), 0, 4)];
            float core = 0.5 * R * (1.0 + u.shapeForm.x);
            float tube = min(0.22 * R * (1.0 + u.shapeForm.y),
                             min(0.85 * core, organicWholeReach * R - core));
            float spin = u.shapeParams.w;
            float angle = atan2(q.z, q.y) - spin;
            float best = 1e9;
            float3 guide = float3(0.0);
            tangent = float3(0.0, 1.0, 0.0);
            int winds = int(knot.x);
            for (int k = 0; k < winds; k++) {
                float t = (angle + shapeTau * float(k)) / knot.x;
                float3 slope;
                float3 at = organicKnotAt(knot, core, tube, spin, t, slope);
                for (int step = 0; step < 2; step++) {
                    t -= dot(at - q, slope) / max(dot(slope, slope), 1e-6);
                    at = organicKnotAt(knot, core, tube, spin, t, slope);
                }
                float d = distance(q, at);
                if (d < best) {
                    best = d;
                    guide = at;
                    tangent = slope / max(length(slope), 1e-6);
                }
            }
            return guide;
        }

        // The Möbius strip's point nearest `q` (ADR 0304): on the center circle at `q`'s angle
        // about the axis, then across the strip, which turns half a turn about the circle in
        // one turn about the axis, clamped to its half width; the strip's places turn so with
        // the spin. Its ring and width are the old ones times the showing's proportions,
        // `u.shapeForm`, its edge within `organicWholeReach`. The guide's direction is round
        // the axis.
        static float3 organicMobius(float3 q, float R, constant FlockUniforms &u,
                                    thread float3 &tangent) {
            float angle = atan2(q.z, q.y);
            float2 round = float2(cos(angle), sin(angle));
            float ring = 0.55 * R * (1.0 + u.shapeForm.x);
            float edge = min(0.2 * R * (1.0 + u.shapeForm.y),
                             min(0.9 * ring, organicWholeReach * R - ring));
            float twist = 0.5 * angle;
            float3 across = float3(sin(twist), cos(twist) * round.x, cos(twist) * round.y);
            float3 center = float3(0.0, ring * round.x, ring * round.y);
            tangent = float3(0.0, -round.y, round.x);
            return center + clamp(dot(q - center, across), -edge, edge) * across;
        }

        // Cymatics' standing wave at `s`, in shape radii (ADR 0332): three modes of a box, the
        // wavenumbers `k` along the axes turned a third each time, weighted by `w`, the last
        // subtracted, so their nodal surfaces curve through each other in depth as a Chladni
        // figure does on a plate. Past `organicWholeReach` the wave is held off zero, so no
        // node lies outside the figure. `gradient` takes its slope.
        // Each axis is bent by a wave along the other two (ADR 0390): unbent, every mode was
        // even about the center's three planes, so the nearest node jumped across each plane
        // and the flock split and its tone flipped on it, a straight cross through the form.
        static float organicStanding(float3 s, float3 k, float3 w, thread float3 &gradient) {
            float3 ks[3] = {k, k.yzx, k.zxy};
            float3 across = organicBendRate * (s.yzx + s.zxy) + float3(0.7, 2.9, 4.6);
            float3 bent = s + organicBend * sin(across);
            float3 slope = organicBend * organicBendRate * cos(across);
            float f = 0.0;
            float3 g = float3(0.0);
            for (int i = 0; i < 3; i++) {
                float3 phase = M_PI_F * ks[i] * bent;
                float3 c = cos(phase);
                float3 sn = sin(phase);
                float weight = i == 2 ? -w[i] : w[i];
                f += weight * c.x * c.y * c.z;
                g -= weight * M_PI_F * ks[i]
                    * float3(sn.x * c.y * c.z, c.x * sn.y * c.z, c.x * c.y * sn.z);
            }
            // The slope through the bend: each axis's bend moves with the other two.
            gradient = g + dot(g, slope) - g * slope;
            float past = dot(s, s) - organicWholeReach * organicWholeReach;
            if (past > 0.0) {
                float hold = 3.0 * (w.x + w.y + w.z);
                f += (f < 0.0 ? -hold : hold) * past;
                gradient += (f < 0.0 ? -hold : hold) * 2.0 * s;
            }
            return f;
        }

        // Cymatics' point nearest `q` (ADR 0332): on a nodal surface of its standing wave,
        // found by three Newton steps along the wave's slope, each at most a fifth of a radius.
        // The note's mode (`shapeModes`, `variant`) sets the wavenumbers, scaled by the
        // showing's draw and the third by its breath with the bass (`u.shapeForm`); the bands
        // weight the three modes, low, middle and high, by the Cymatics Bands value
        // (`u.dense.y`), all alike at 0. The guide's direction runs along the surface round
        // the axis.
        static float3 organicCymatics(float variant, float3 q, float R, constant FlockUniforms &u,
                                      thread float3 &tangent) {
            float2 mode = shapeModes[clamp(int(variant + 0.5), 0, 11)];
            float3 k = (0.6 + 0.4 * float3(mode, 0.5 * (mode.x + mode.y))) * (1.0 + u.shapeForm.x);
            k.z *= 1.0 + 0.5 * u.shapeForm.y;
            float3 level = float3(0.0);
            for (uint band = 0u; band < 16u; band++) {
                float into = band < 4u ? 0.0 : (band < 10u ? 1.0 : 2.0);
                level[int(into)] += shapeBand(band, u);
            }
            level /= float3(4.0, 6.0, 6.0);
            float3 w = mix(float3(1.0), 0.4 + 1.2 * saturate(level), u.dense.y);
            float3 s = q / R;
            float3 gradient;
            for (int step = 0; step < 3; step++) {
                float f = organicStanding(s, k, w, gradient);
                float3 move = f * gradient / max(dot(gradient, gradient), 1e-3);
                s -= move * min(1.0, 0.2 / max(length(move), 1e-6));
            }
            organicStanding(s, k, w, gradient);
            float3 normal = gradient / max(length(gradient), 1e-6);
            float3 round = cross(float3(1.0, 0.0, 0.0), normal);
            if (dot(round, round) < 1e-4) round = cross(float3(0.0, 1.0, 0.0), normal);
            tangent = normalize(round);
            return s * R;
        }

        // The sub-flocks' point nearest `q` (ADR 0333): on the surface of the nearest of the
        // six balls chasing round their loop (`u.shapeCenters`), its wells twice a curve's
        // width, so each ball is a body. Left to flock inside a ball, where separation gives
        // way to the field, the flock would collapse. The loop and the
        // balls are the old ones times the showing's ring and girth with its breath
        // (`u.shapeForm`), each ball moved in to stay within `organicWholeReach`. The guide's
        // direction is round the axis.
        static float3 organicSubFlocks(float3 q, float R, constant FlockUniforms &u,
                                       thread float3 &tangent, thread float &girth) {
            girth = 2.0;
            float best = 1e9;
            float3 guide = q;
            float3 center = float3(0.0);
            for (int slot = 0; slot < 6; slot++) {
                float4 ball = u.shapeCenters[slot];
                float radius = min(R * ball.w * (1.0 + u.shapeForm.y), organicWholeReach * R);
                float3 at = R * ball.xyz * (1.0 + u.shapeForm.x);
                float far = length(at);
                float most = organicWholeReach * R - radius;
                if (far > most) at *= most / max(far, 1e-6);
                float3 off = q - at;
                float d = length(off);
                float gap = d - radius;
                if (gap < best) {
                    best = gap;
                    center = at;
                    guide = at + off * (radius / max(d, 1e-6));
                }
            }
            float3 round = cross(float3(1.0, 0.0, 0.0), center);
            tangent = length(round) > 1e-3 * R ? normalize(round) : float3(0.0, 1.0, 0.0);
            return guide;
        }

        // How far the nova's burst throws its lobes toward `out`, a way from its center, 0 to 1
        // (ADR 0350): a slow wave over the ways, turned with the spin about the axis, so each
        // burst throws other lobes; the lobing sets how many and how sharp.
        static float organicNovaLobe(float3 out, constant FlockUniforms &u) {
            float spin = u.shapeParams.w;
            float3 turned = float3(out.x, cos(spin) * out.y + sin(spin) * out.z,
                                   cos(spin) * out.z - sin(spin) * out.y);
            float lobing = saturate(organicNovaRest.z + u.nova.z);
            float lobe = saturate(0.5 + 0.5 * organicWave(turned * mix(1.0, 2.4, lobing), 0.0, 4.7));
            return pow(lobe, mix(0.7, 2.5, lobing));
        }

        // The nova's point nearest `q` (ADR 0350): on its core's surface, the core's radius the
        // showing's with the bass's breath (`u.nova`), thrown out in lobes toward their reach as
        // its shell's timer bursts (`u.shapeExtra.x`) and falling back with it. Its wells are
        // twice a curve's width, so the core is a body round a hollow, as a sub-flock's ball
        // is. The guide's direction is round the axis.
        static float3 organicNova(float3 q, float R, constant FlockUniforms &u,
                                  thread float3 &tangent, thread float &girth) {
            girth = 2.0;
            float core = organicNovaRest.x * R * (1.0 + u.nova.x);
            float reach = max(organicNovaRest.y * R * (1.0 + u.nova.y), core);
            float d = length(q);
            float3 out = d > 1e-4 * R ? q / d : float3(0.0, 1.0, 0.0);
            float burst = saturate((u.shapeExtra.x - organicNovaShell) / (1.0 - organicNovaShell));
            float3 round = cross(float3(1.0, 0.0, 0.0), out);
            tangent = length(round) > 1e-3 ? normalize(round) : float3(0.0, 1.0, 0.0);
            return out * (core + (reach - core) * burst * organicNovaLobe(out, u));
        }

        // The mirror's point nearest `q` (ADR 0351): on the nearer of its two planes, which
        // cross at its center, each leaning `organicMirrorLean` from the axis, times the
        // showing's draw (`u.shapeForm.x`), so the planes face a camera off the axis and
        // never stand edge-on to one looking down it. They lie half a turn apart about the
        // axis, turned by the spin, and each bows along its way across by the bend, the
        // showing's with the bass's breath (`u.shapeForm.y`), rolling with the cover's
        // travel. Each is a disc of `organicMirrorExtent` radii. The guide's direction runs
        // across the plane, square to the line the two cross on, so the flock streams over
        // the crossing from one plane's half to its other.
        static float3 organicMirror(float3 q, float R, constant FlockUniforms &u,
                                    thread float3 &tangent) {
            float lean = organicMirrorLean * (1.0 + u.shapeForm.x);
            float2 tilt = float2(cos(lean), sin(lean));
            float2 turn = float2(cos(u.shapeParams.w), sin(u.shapeParams.w));
            float3 side = float3(0.0, turn.x, turn.y);
            // The line the two cross on, square to the axis and to the way they turn from it.
            float3 line = float3(0.0, -turn.y, turn.x);
            float lengthwise = tilt.x * q.x;
            float sideways = tilt.y * dot(q, side);
            // The nearer plane: +1 the one leaning toward `side`, -1 the other.
            float k = abs(lengthwise + sideways) <= abs(lengthwise - sideways) ? 1.0 : -1.0;
            float3 n = float3(tilt.x, 0.0, 0.0) + k * tilt.y * side;
            // Across the plane, square to the crossing line.
            float3 across = float3(tilt.y, 0.0, 0.0) - k * tilt.x * side;
            float2 at = float2(dot(q, across), dot(q, line));
            float extent = organicMirrorExtent * R;
            at *= min(1.0, extent / max(length(at), 1e-4 * R));
            float bow = organicMirrorBend * R * (1.0 + u.shapeForm.y)
                * sin(organicMirrorWave * at.x / R + u.organicD.y + 1.05 * (1.0 - k));
            tangent = across;
            return at.x * across + at.y * line + bow * n;
        }

        // Where the tunnel's axis runs at `x` along it, across it in shape radii, and its slope
        // there (ADR 0352): two slow waves of the showing's bend, so the tube curves in both
        // ways across and never runs straight for long.
        static float2 organicTunnelAxis(float x, float R, float bend, thread float2 &slope) {
            float s = x / R;
            float2 phase = organicTunnelWaves * s + float2(0.0, 1.9);
            slope = bend * organicTunnelWaves * float2(cos(phase.x), cos(phase.y) * 0.7);
            return R * bend * float2(sin(phase.x), 0.7 * sin(phase.y));
        }

        // The tunnel's point nearest `q` (ADR 0352): on the wall of a tube round its curving
        // axis, at `q`'s angle about it, the tube's radius the old 0.45 of the shape's times
        // the showing's girth with the bass's breath (`u.shapeForm.y`), its axis bent by the
        // showing's bend (`u.shapeForm.x`), within `organicTunnelLength` along it. Its wells are
        // a body's, twice a curve's width, so the wall is thick. The guide's direction runs
        // along the axis, so the flock streams down the walls.
        static float3 organicTunnel(float3 q, float R, constant FlockUniforms &u,
                                    thread float3 &tangent, thread float &girth) {
            girth = 2.0;
            float bend = organicTunnelBend * (1.0 + u.shapeForm.x);
            float radius = organicTunnelRadius * R * (1.0 + u.shapeForm.y);
            float x = clamp(q.x, -organicTunnelLength * R, organicTunnelLength * R);
            float2 slope;
            float2 center = organicTunnelAxis(x, R, bend, slope);
            float2 across = q.yz - center;
            float far = length(across);
            float2 out = far > 1e-4 * R ? across / far : float2(1.0, 0.0);
            tangent = normalize(float3(1.0, slope));
            return float3(x, center + radius * out);
        }

        // The columns' point nearest `q` (ADR 0353): on the nearest of `organicPillarCount`
        // pillars along the axis, stood off any grid on a golden-angle spiral out to
        // `organicPillarSpread` shape radii, each nudged out or in a way of its own, turned by
        // the spin. Every third is thick and the rest thin, two scales, their girth the
        // showing's with the bass's breath (`u.shapeForm.y`). Each reaches a length of its own
        // along the axis and bends across as it goes by the showing's scatter
        // (`u.shapeForm.x`), rolling with the cover's travel. The guide's direction runs along
        // the pillar, so the flock streams up it.
        static float3 organicPillars(float3 q, float R, constant FlockUniforms &u,
                                     thread float3 &tangent, thread float &girth) {
            float scatter = 1.0 + u.shapeForm.x;
            float best = INFINITY;
            float3 nearest = float3(0.0);
            tangent = float3(1.0, 0.0, 0.0);
            for (int i = 0; i < organicPillarCount; i++) {
                float k = float(i);
                float angle = 2.39996 * k + u.shapeParams.w;
                float out = organicPillarSpread * R * sqrt((k + 0.5) / float(organicPillarCount))
                    * (1.0 + 0.25 * scatter * (fract(0.618034 * k + 0.3) - 0.5));
                float reach = organicPillarLength * R * (0.8 + 0.2 * fract(0.754878 * k + 0.2));
                float x = clamp(q.x, -reach, reach);
                float phase = organicPillarWave * x / R + 1.7 * k + u.organicD.y;
                float bend = organicPillarBend * R * scatter;
                float2 center = out * float2(cos(angle), sin(angle))
                    + bend * float2(sin(phase), cos(1.3 * phase));
                float2 across = q.yz - center;
                float far = dot(across, across) + (q.x - x) * (q.x - x);
                if (far < best) {
                    best = far;
                    nearest = float3(x, center);
                    float2 slope = bend / R * organicPillarWave
                        * float2(cos(phase), -1.3 * sin(1.3 * phase));
                    tangent = normalize(float3(1.0, slope));
                    girth = (i % 3 == 0 ? organicPillarGirths.x : organicPillarGirths.y)
                        * (1.0 + u.shapeForm.y);
                }
            }
            return nearest;
        }

        // The rings' point nearest `q` (ADR 0354): on the nearest of four hoops, two large and
        // two small, two scales, each standing off the center its own way in depth, the small
        // further out, and each tilted from the axis its own way, the tilts the showing's draw
        // (`u.shapeForm.x`) turned by the spin, so no two lie in one plane and none stacks on
        // another. Each hoop's radius wobbles round it, rolling with the cover's travel, and
        // breathes with the bass (`u.shapeForm.y`). The guide's direction runs round the hoop,
        // so the flock circles it.
        static float3 organicHoops(float3 q, float R, constant FlockUniforms &u,
                                   thread float3 &tangent, thread float &girth) {
            girth = 1.6;
            float best = INFINITY;
            float3 nearest = float3(0.0);
            tangent = float3(0.0, 1.0, 0.0);
            for (int i = 0; i < 4; i++) {
                float k = float(i);
                bool large = i < 2;
                float around = 2.39996 * k + u.shapeParams.w;
                float tilt = (0.45 + 0.3 * k) * (1.0 + u.shapeForm.x);
                float3 n = float3(cos(tilt), sin(tilt) * cos(around), sin(tilt) * sin(around));
                float3 away = normalize(float3(sin(1.9 * k + 0.5), cos(around + 2.0),
                                               sin(around + 2.0)));
                float3 c = R * (large ? organicHoopStands.x : organicHoopStands.y) * away;
                float3 ref = abs(n.x) < 0.9 ? float3(1.0, 0.0, 0.0) : float3(0.0, 1.0, 0.0);
                float3 e1 = normalize(cross(n, ref));
                float3 e2 = cross(n, e1);
                float3 v = q - c;
                float3 flat = v - dot(v, n) * n;
                float len = length(flat);
                float3 out = len > 1e-4 * R ? flat / len : e1;
                float theta = atan2(dot(out, e2), dot(out, e1));
                float r = R * (large ? organicHoopRadii.x : organicHoopRadii.y)
                    * (1.0 + u.shapeForm.y)
                    * (1.0 + organicHoopWobble * sin(3.0 * theta + u.organicD.y + 2.1 * k));
                float3 p = c + r * out;
                float3 gap = q - p;
                float far = dot(gap, gap);
                if (far < best) {
                    best = far;
                    nearest = p;
                    tangent = cross(n, out);
                }
            }
            return nearest;
        }

        // A coiled helix strand's point at `t` along the axis and its slope (ADR 0335): the
        // strand at `start` plus the twist round an axis wound `G.y` turns along the length on
        // a coil of `G.x` shape radii, at `r` from it, looped `G.w` times round itself at
        // `G.z` shape radii, each strand's loops at a phase of its own (`k`, 0 the first's).
        static float3 organicCoilAt(float t, float start, float r, float k, float twist,
                                    float R, float4 G, thread float3 &slope) {
            float angle = start + twist * t;
            float3 radial = float3(0.0, cos(angle), sin(angle));
            float3 round = float3(0.0, -sin(angle), cos(angle));
            float coilWave = G.y * shapeTau / (2.2 * R);
            float phi = coilWave * t;
            float3 axis = G.x * R * float3(0.0, cos(phi), sin(phi));
            float loopWave = G.w * shapeTau / (2.2 * R);
            float psi = loopWave * t + 2.1 * k;
            float3 loop = G.z * R * (cos(psi) * radial + sin(psi) * round);
            slope = float3(1.0, 0.0, 0.0) + G.x * R * coilWave * float3(0.0, -sin(phi), cos(phi))
                + r * twist * round
                + G.z * R * (loopWave + twist) * (cos(psi) * round - sin(psi) * radial);
            return float3(t, 0.0, 0.0) + axis + r * radial + loop;
        }

        // The point of shape `kind`'s guide nearest `q`, in the shape's frame, and the guide's
        // direction there: a helix's strands, a galaxy's arms, a sphere's surface (its
        // direction round the axis), a torus's core ring.
        static float3 organicGuide(uint kind, float variant, float3 q, float R,
                                   constant FlockUniforms &u, thread float3 &tangent,
                                   thread float &girth) {
            float4 P = u.shapeParams;
            girth = 1.0;
            if (steerOneField) kind = steerFieldKind;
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
                // The coil family (ADR 0335): the strands wound round a coil and looped round
                // themselves, from the showing's draw; with neither, the old helix.
                float4 G = u.organicG;
                bool coiled = G.x > 0.0 || G.z > 0.0;
                for (int k = 0; k < count; k++) {
                    float angle = shapeTau * float(k) / S + base;
                    float r = 0.32 * R * (1.0 + 0.2 * sin(2.3 * float(k) + 0.7));
                    float thick = 0.5 + fract(0.618 * float(k) + 0.3);
                    // A coiled strand's loops at a phase of its own; a new one starts with the
                    // first's.
                    float looped = float(k);
                    if (k == count - 1) {
                        r = mix(first, r, saturate(fraction));
                        thick = mix(firstGirth, thick, saturate(fraction));
                        looped *= saturate(fraction);
                    }
                    float3 at = float3(x, r * cos(angle), r * sin(angle));
                    float3 slope = float3(1.0, -r * sin(angle) * twist, r * cos(angle) * twist);
                    if (coiled) {
                        float start = shapeTau * float(k) / S + P.x;
                        at = organicCoilAt(x, start, r, looped, twist, R, G, slope);
                        // One Gauss-Newton step along the strand, at most 0.3 of a radius.
                        float t = x - clamp(dot(at - q, slope) / max(dot(slope, slope), 1e-6),
                                            -0.3 * R, 0.3 * R);
                        t = clamp(t, -1.1 * R, 1.1 * R);
                        at = organicCoilAt(t, start, r, looped, twist, R, G, slope);
                    }
                    float d = distance(q, at);
                    if (d < best) {
                        best = d;
                        guide = at;
                        tangent = normalize(slope);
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
            if (kind == 2u) return organicKnot(variant, q, R, u, tangent);
            if (kind == 6u) return organicMobius(q, R, u, tangent);
            if (kind == 8u) return organicCymatics(variant, q, R, u, tangent);
            if (kind == 14u) return organicSubFlocks(q, R, u, tangent, girth);
            if (kind == 12u) return organicNova(q, R, u, tangent, girth);
            // Only in the rebuilt forms' kernel, from a library of its own (`rebuiltMacro`): in
            // the others their guides moved the compiler's rounding of the guides beside them.
            #if \(rebuiltMacro)
            if (kind == 15u) return organicMirror(q, R, u, tangent);
            if (kind == 16u) return organicTunnel(q, R, u, tangent, girth);
            if (kind == 17u) return organicPillars(q, R, u, tangent, girth);
            if (kind == 18u) return organicHoops(q, R, u, tangent, girth);
            #endif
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
        static ShapeHold organicField(float3 p, float3 vWorld, uint id, uint kind, float variant,
                                      float total, float3 a, float3 b, float3 c,
                                      constant FlockUniforms &u) {
            // The field's forces are worked out in the shape's frame. Without the form and its
            // field as one body (ADR 0282) the velocity stays in the world's and the force is
            // added as it is, so the flesh's spring pushes aside and never gathers the flock:
            // the old picture, which the lever at 0 keeps exactly.
            bool oneBody = u.oneBody.x > 0.0;
            float3 v = oneBody ? float3(dot(vWorld, a), dot(vWorld, b), dot(vWorld, c)) : vWorld;
            ShapeHold hold = {float3(0.0), 0.0, 1.0, float3(0.0), 0.0, 0.0, 1.0};
            float R = u.shapeWeights.z;
            float4 A = u.organicA;
            float4 B = u.organicB;
            float4 C = u.organicC;
            float4 D = u.organicD;
            // The form goes where a kick throws the bound (ADR 0334), so it and its flock move
            // as one body.
            float3 from = p - u.thrown.xyz;
            float3 local = float3(dot(from, a), dot(from, b), dot(from, c)) - R * u.organicF.xyz;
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
            // With the form and its field as one body (ADR 0282), the stroke is uneven.
            float2 stroke = float2(1.0, 0.0);
            if (oneBody) {
                stroke = oneBodyStroke(x, D.y, u);
                thick *= stroke.x;
            }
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
                if (oneBody) aim *= 1.0 - oneBodyFray * stroke.y;
                float across = dot(v, n);
                force = n * (aim - across) * (1.0 - exp(-organicSettle * dt)) / dt
                    * max(inWide, inFlesh);
            } else {
                float k = strength * (inFlesh + 0.15 * inWide);
                force = -k * off - n * dot(v, n) * 2.0 * sqrt(k);
            }
            // Carried along the guide, each way on its own stretches, and swirled round it.
            uint form = steerOneField ? steerFieldKind : kind;
            float way = organicWave(x * 0.7, D.y, 13.0) > 0.0 ? 1.0 : -1.0;
            float carry = R * organicCarry * u.organicD.x * way;
            float along = dot(v, tangent);
            force += tangent * (carry - along) * strength * 0.1 * inFlesh;
            force += cross(tangent, n) * strength * organicSwirl * d * inFlesh;
            // A coiled helix's beads (ADR 0335): a wave along its length that gathers the flock
            // at its nodes, which travel with the cover, by the showing's clumping.
            if (u.organicF.w > 0.0 && form == 1u) {
                float wave = organicBeads * shapeTau / (2.2 * R);
                float phase = wave * local.x - 2.0 * D.y;
                force -= tangent * strength * inFlesh * u.organicF.w * sin(phase) / wave;
            }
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
            // The shapes' light is `shapeHold`'s; a field's own is what it multiplies it by.
            hold.light = 1.0;
            hold.organic = near * smoothstep(0.2, 0.6, cover);
            // The field's own speeds past the flock's top speed, so a slow top doesn't drag its
            // carry, swirl and fall back.
            hold.top = R * organicTop * max(inFlesh, inWide);
            #if \(rebuiltMacro)
            if (form == 16u) {
                // The tunnel's walls carry the flock one way down their length (ADR 0352), as
                // the old rings came toward the camera.
                hold.pull += tangent * R * organicCarry * u.organicD.x * (1.0 - way) * strength
                    * 0.1 * inFlesh * mix(0.5, 1.0, A.x);
            }
            #endif
            if (form == 12u) {
                // The nova's core is carried one way all round, so it spins as one body; and its
                // burst throws the body out from the core (ADR 0350), toward its lobes most and
                // each particle at its own strength, so the flock leaves as streamers and falls
                // back by the wells.
                float3 spun = tangent * R * organicCarry * u.organicD.x * (1.0 - way) * strength
                    * 0.1 * inFlesh;
                float3 centered = local - warp;
                float r = length(centered);
                float3 out = centered / max(r, 1e-4 * R);
                float reach = organicNovaRest.y * R * (1.0 + u.nova.y);
                float own = 0.4 + 1.2 * organicNumber(id, 9u);
                float thrown = u.nova.w * saturate(1.0 - r / max(reach, 1e-4));
                float3 thrust = out * total * present * organicNovaThrow * R * own * thrown
                    * (0.15 + 0.85 * organicNovaLobe(out, u));
                hold.pull += (spun + thrust) * mix(0.5, 1.0, A.x);
                hold.top += R * organicNovaTop * thrown;
                // Its light falls away from the body, so the stragglers a burst leaves and the
                // flock round it are a dark depth, not a haze over the frame.
                hold.light = mix(1.0, organicNovaFar, smoothstep(organicNovaLit.x * R,
                                                                 organicNovaLit.y * R, d));
            }
            if (oneBody) {
                // The whole flock feels the form, by its nearness: it streams along and round
                // it and gathers toward it, and a frayed stretch's tight share dims.
                hold.pull += mix(0.5, 1.0, A.x)
                    * oneBodyStreamForce(v, n, tangent, d, way, R, total * present, u);
                hold.pull = float3x3(a, b, c) * hold.pull;
                float reach = u.oneBody.x * present * oneBodyNear(d, R);
                hold.top = max(hold.top, R * organicTop * reach);
                // Lit and kept out of the calm haze's drift by nearness, not by class: the
                // treatment's cover, which `organicLight` lights a particle by and the haze
                // leaves alone, reaches the flock round the form as near it as it is, so the
                // field brightens toward the form; past `oneBodyLitOut` it stays the dark free
                // flock.
                float lit = 1.0 - smoothstep(0.0, oneBodyLitOut * R, d);
                hold.organic = max(hold.organic, oneBodyCover * u.oneBody.x * present * lit);
            }
            return hold;
        }

        // A particle's light under the treatment: dimmed away from a focus plane near the
        // shape's center, for depth of field; a free particle dimmed as the shape comes
        // forward; a held one lit warm from the light's side and cool from the other, and
        // brighter or dimmer by its own number, so it reads as one bead among others.
        static float3 organicLight(float3 light, ShapeHold hold, uint id, float depth,
                                   float crowd, constant FlockUniforms &u) {
            if (u.organicA.x == 0.0) return light;
            // Particles fade out nearer the lens than `organicNear`, so a camera among a form's
            // strands sees black between them and not a wall of grain; by the shapes' weight,
            // so a form coming in doesn't darken the near flock in its first frame (ADR 0439).
            float R = u.shapeWeights.z;
            float2 near = mix(organicNear, organicNearAmong * R, u.organicE.z);
            light *= mix(1.0, smoothstep(near.x, near.y, depth), saturate(u.shapeLook.w));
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
            free = mix(free, max(free, organicFreeLightInside), u.organicE.z);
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
