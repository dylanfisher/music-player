import Choreography
import simd

/// A form and the field around it as one body in Metal (ADR 0282). `FlockFormationShaders` puts
/// `source` before the audio-reactive shapes and the organic treatment, which call it, and
/// `around` before `shapeHold`, which calls it. A form's pull reaches the whole flock with a
/// long tail, so the field thickens toward the form and streams along and round it; the form's
/// stroke swells, frays and regathers along its length; and light goes by how near the form a
/// particle is, not by whether the form holds it. `u.oneBody.x`, the Form and Field lever,
/// scales all of it: at 0 no caller runs it, and the forces are the old ones.
enum FlockOneBodyShaders {
    /// The spring that carries a gliding strand's particles with it, a second squared, on top of the
    /// formation's own, which alone leaves them behind (ADR 0575).
    static let walkPull: Float = 45

    /// The seconds of a particle's motion against a strand's that count as distance from it: one
    /// that goes with a gliding strand stays its own past those that stand, which keep theirs.
    /// By distance alone the edge between two columns swept over both, and what it cut off crossed
    /// between them in short rungs.
    static let walkKeeps: Float = 0.15

    /// The strands' walk as the shaders take it, all 0 with none.
    static func walk(_ frame: LineStrands.Frame) -> FlockUniforms.StrandWalk {
        guard frame.steps != .zero else { return (.zero, .zero, .zero, .zero, .zero) }
        return (
            frame.steps.lowHalf, frame.steps.highHalf, SIMD4(walkPull, frame.reach, frame.hold, 0),
            frame.paces.lowHalf, frame.paces.highHalf
        )
    }

    /// Where strand `key` stands off its even place, in spacings, how fast it goes, a second, and
    /// how far it is gliding now, 0 to 1. Each step takes it to another place, about four fifths of a
    /// spacing from the last, by numbers of its own, and it starts by its own share of the group's
    /// lateness. Before its first step it is on its even place.
    static let walked = """
        struct StrandWalk {
            float3 at;
            float3 rate;
            float glides;
        };

        static float3 strandPlace(uint key, uint count) {
            if (count == 0u) return float3(0.0);
            uint own = key + 7919u * count;
            float turn = 6.2831853 * random01(key) + 1.5 * float(count)
                + 1.4 * (random01(own) - 0.5);
            float out = 0.4 + 0.35 * random01(own + 1u);
            return float3(out * cos(turn), out * sin(turn), 1.4 * random01(own + 2u) - 0.7);
        }

        static StrandWalk strandWalked(uint key, constant FlockUniforms &u) {
            uint group = hash(key + 3u) & 7u;
            float steps = ((constant float *)u.strandWalk)[group];
            float pace = ((constant float *)u.strandWalk)[12u + group];
            float reach = u.strandWalk[2].y;
            float count = floor(steps);
            constexpr float rest = 1.0 - \(LineStrands.late);
            float x = saturate((steps - count - \(LineStrands.late) * random01(key + 5u)) / rest);
            StrandWalk walk;
            walk.at = reach * strandPlace(key, uint(count));
            walk.rate = float3(0.0);
            walk.glides = 0.0;
            if (x > 0.0) {
                float3 way = reach * strandPlace(key, uint(count) + 1u) - walk.at;
                walk.at += x * x * (3.0 - 2.0 * x) * way;
                walk.rate = 6.0 * x * (1.0 - x) * pace / rest * way;
                walk.glides = 4.0 * x * (1.0 - x);
            }
            return walk;
        }

        // What carries a particle `off` its gliding strand and going `past` faster than it: a
        // spring damped short of swinging, which takes one far off to it at `top` at most.
        static float3 strandCarried(float3 off, float3 past, float top, constant FlockUniforms &u) {
            float spring = u.strandWalk[2].x;
            float drag = 2.0 * sqrt(spring);
            return -spring * off / (1.0 + spring * length(off) / (drag * max(top, 1e-3)))
                - drag * past;
        }

        // Which of a grid's walking strands a particle at `at` going at `v`, in spacings, is
        // with, by the keys `salt`, each walking `share` of its way: `cell` its whole number,
        // `off` how far `at` is from it, `rate` how fast it goes. Returns how far it is gliding.
        static float strandNearest(float2 at, float2 v, float share, uint salt,
                                   constant FlockUniforms &u, thread float2 &cell,
                                   thread float2 &off, thread float2 &rate) {
            float2 middle = rint(at);
            float nearest = 1e6;
            float glides = 0.0;
            for (int i = 0; i < 9; i++) {
                // The middle one first. One whose home is too far for its furthest place, 0.75 out,
                // to be nearer than the nearest so far isn't worked out.
                int n = (i + 4) % 9;
                float2 c = middle + float2(n % 3 - 1, n / 3 - 1);
                float least = max(length(at - c) - 0.75 * share, 0.0);
                if (least * least >= nearest) continue;
                uint key = uint(int(c.x) * 19349663 ^ int(c.y) * 83492791) ^ salt;
                StrandWalk walk = strandWalked(key, u);
                float2 goes = share * walk.rate.xy;
                float2 d = at - c - share * walk.at.xy;
                float2 w = \(walkKeeps) * (v - goes);
                float far = dot(d, d) + dot(w, w);
                if (far < nearest) {
                    nearest = far;
                    cell = c;
                    off = d;
                    rate = goes;
                    glides = walk.glides;
                }
            }
            return glides;
        }

        """

    static let source = """
        \(walked)
        // How far a form's reach goes, in shape radii: a particle that far from its guide
        // feels half of it, and one three times as far a tenth.
        constant float oneBodyReach = 1.2;
        // The gather toward the form, against the shapes' pull, and how far out it stops
        // growing, in shape radii.
        constant float oneBodyGather = 0.04;
        constant float oneBodyGatherOut = 1.0;
        // The speeds the field around a form eases to, along it and round it, in shape radii
        // a second at the music's level 0, and how fast, per second.
        constant float oneBodyStream = 0.5;
        constant float oneBodySwirl = 0.35;
        constant float oneBodyRate = 1.5;
        // The share of a form's tight particles let go where its stroke frays.
        constant float oneBodyFray = 0.8;
        // Under the organic treatment, the cover a particle on the form takes from its
        // nearness alone: most of the way to the flesh's light.
        constant float oneBodyCover = 0.8;
        // How far from the form's guide that cover reaches, in shape radii.
        constant float oneBodyLitOut = 0.8;

        // How near a particle `d` from a form's guide is, 1 on it, with a long tail, so the
        // field's density and light rise toward the form from anywhere on screen.
        static float oneBodyNear(float d, float R) {
            float s = d / (oneBodyReach * R);
            return 1.0 / (1.0 + s * s);
        }

        // The force on a particle `d` from a form's guide, `n` the way out from it, `tangent`
        // the way along it: the particle's motion along the form and round it eased toward a
        // stream whose way along is `way` and whose speed grows with the music's level, and
        // a gather toward the form at `pull`, all by its nearness and the lever.
        static float3 oneBodyStreamForce(float3 v, float3 n, float3 tangent, float d, float way,
                                         float R, float pull, constant FlockUniforms &u) {
            float3 round = cross(tangent, n);
            float pace = R * (1.0 + u.oneBody.y);
            float3 force = tangent * (oneBodyStream * pace * way - dot(v, tangent))
                + round * (oneBodySwirl * pace - dot(v, round));
            force = oneBodyRate * force - n * oneBodyGather * pull * min(d, oneBodyGatherOut * R);
            return u.oneBody.x * oneBodyNear(d, R) * force;
        }

        // A form's stroke at `x`, in shape radii, at the treatment's time `t`: x what its
        // width is multiplied by, which swells and thins along it and more with the music's
        // level, and y how much of its tight share it lets go, 0 to the lever, where it frays.
        static float2 oneBodyStroke(float3 x, float t, constant FlockUniforms &u) {
            float lever = u.oneBody.x;
            float level = u.oneBody.y;
            float swell = 0.45 * organicWave(x * 1.9, 1.6 * t, 19.0)
                + 0.35 * level * organicWave(x * 3.1, 2.3 * t, 23.0);
            float fray = smoothstep(0.4, 1.4, organicWave(x * 2.3, 2.0 * t, 29.0) + 0.6 * level);
            return float2(exp(lever * swell), lever * fray);
        }

        // A terrain's place moved off its even ring `ring` of `rings`: the rings bunch and
        // spread where a slow wave pushes them; each thickens and thins along its length,
        // more with the music's level; and in its gaps the spring eases, so the particles
        // there drift into the field. Each stays near enough its even ring that the share
        // still reads as the terrain from its framing camera (`MusicLegibilityTests`).
        // `h` is the particle's numbers. Returns what the line's spring is multiplied by.
        static float oneBodyRing(thread float2 &at, thread float &height, float ring, float rings,
                                 float4 h, float R, constant FlockUniforms &u) {
            float lever = u.oneBody.x;
            float t = u.shapeParams.x;
            float r = length(at);
            float2 out = at / max(r, 1e-4);
            float spacing = R / rings;
            float3 x = float3(at / R, 0.0);
            float bunch = organicWave(x * 1.7 + float3(0.0, 0.0, 0.37 * ring), 0.5 * t, 31.0);
            float swell = saturate(0.45 + 0.35 * organicWave(x * 3.3, 0.8 * t, 37.0)
                                   + 0.5 * u.oneBody.y);
            float gap = smoothstep(0.9, 1.5,
                                   organicWave(x * 2.4 + float3(0.0, 0.0, 0.61 * ring), 0.6 * t,
                                               41.0));
            r += lever * spacing * (0.25 * bunch + 0.8 * swell * (h.z - 0.5));
            height += lever * spacing * 1.2 * swell * (h.w - 0.5);
            at = out * max(r, 0.0);
            return 1.0 - 0.4 * lever * gap;
        }

        """

    /// The older formations as one body with the flock, after `source` and before
    /// `formationPull`, which calls it with the lever over 0. Every particle feels a formation
    /// (its pull goes as the distance to the nearest element), so there is no free flock
    /// apart from it to reach: instead each element streams the flock along it, swells, thins
    /// and lets go along its length and over time, and lights the particles by how near it
    /// they are.
    static let formations = """
        // The most a showing tilts the formations' axis, in radians.
        constant float oneBodyTilt = 0.4;
        // Where a showing's formation pulls hardest, in sphere radii from the center, and the
        // share of its pull it loses on the far side of the flock.
        constant float oneBodyOffCenter = 0.45;
        constant float oneBodyFarSide = 0.6;
        // At full unevenness: how far an element moves off its even place, in spacings; how
        // far its pull swells and thins, as a power of e; and the share of it let go in its
        // gaps.
        constant float oneBodyBunch = 0.15;
        constant float oneBodySwell = 0.6;
        constant float oneBodyThin = 0.85;
        // How near an element a particle is lit and streamed by, in spacings: half at this.
        constant float oneBodyElementReach = 0.4;
        // How far a particle on an element is kept out of the calm haze's drift, which would
        // move the field round the formations apart from them.
        constant float oneBodyHazeHold = 0.8;
        // The share of the lattice's and the columns' far-side loss that goes at full
        // firmness (ADR 0291).
        constant float oneBodyFirmNear = 0.7;

        // What an element of the formations, at `key` (where it is on the grid and the way
        // along it), does at the time `t`: x what its pull is multiplied by, swelling and
        // thinning along it and letting go in a second wave's crests, so the particles there
        // loosen and regather as the gap passes; y the way it streams, -1 to 1; z how far it
        // moves off its even place, in spacings.
        static float3 oneBodyElement(float3 key, float t, float uneven, float phase) {
            float swell = organicWave(key * 0.7, 0.4 * t, phase);
            float gap = smoothstep(0.6, 1.3,
                                   organicWave(key * 0.45 + 3.1, 0.3 * t, phase + 5.0));
            float pull = exp(oneBodySwell * uneven * swell)
                * max(1.0 - oneBodyThin * uneven * gap, 0.0);
            float way = clamp(2.0 * organicWave(key * 0.3 + 1.7, 0.15 * t, phase + 2.0), -1.0,
                              1.0);
            float bunch = oneBodyBunch * uneven
                * organicWave(key * 0.5 + 0.6, 0.25 * t, phase + 9.0);
            return float3(pull, way, bunch);
        }

        // The most a lattice line's own bend (ADR 0388) takes it off its even place, in
        // spacings: inside its cell, so a particle near the cell's edge isn't pulled across it
        // to a line that has left.
        constant float oneBodyBendReach = 0.45;
        // How many radians of the bend's waves a spacing along a line takes, and a spacing
        // across: a wave about eight spacings long, so a line sways across the flock rather
        // than wriggling, and neighbouring lines bent alike but not the same. At 1.2 and 0.8
        // the hard stills read as a sponge, at 0.5 along as a bowed grid.
        constant float oneBodyBendAlong = 0.8;
        constant float oneBodyBendAcross = 0.5;

        // How far the lattice's line through `cell` along `along` bends off straight at
        // `local` (ADR 0388), in the formations' frame and across the line only: a slow wave
        // along the line, other on each line, drifting with the time `t` at `bend.y`, as far
        // as `bend.x` spacings, eased so it never leaves the line's cell.
        static float3 oneBodyLatticeBend(float3 cell, float3 along, float3 local, float spacing,
                                         float t, float phase, float4 bend) {
            float3 keep = 1.0 - along;
            float3 x = oneBodyBendAcross * cell * keep
                + along * (oneBodyBendAlong * dot(local, along) / spacing + 2.3 * phase);
            float3 wave = bend.x * organicWave3(x + phase, bend.y * t) / oneBodyBendReach;
            return spacing * oneBodyBendReach * tanh(wave) * keep;
        }

        \(StrandLength.source)// What the older formations do to a particle under the Form and Field
        // lever.
        struct FormationBody {
            float3 pull;
            // What its light is multiplied by, and how far it is kept out of the calm haze's
            // drift, 0 to 1.
            float light;
            float cover;
        };

        // One element's share `f` of the formations on a particle `across` from it, in the
        // formations' frame: its pull, scaled by `stiff` and the element's own; the particle's
        // motion along `tangent` eased toward the element's stream, at a quarter of the
        // pull's own rate and by its nearness; and that nearness, summed into `near` by `f`.
        static void oneBodyElementPull(float f, float3 across, float3 tangent, float3 element,
                                       float3 v, float stiff, float stream, float spacing,
                                       float lever, thread float3 &pull, thread float &near,
                                       thread float &weights) {
            float close = oneBodyNear(length(across),
                                      oneBodyElementReach * spacing / oneBodyReach);
            pull -= f * stiff * element.x * across;
            pull += lever * close * 0.25 * sqrt(f) * (stream * element.y - dot(v, tangent))
                * tangent;
            near += f * close * min(element.x, 1.0);
            weights += f;
        }

        // A particle's motion across a line of the lattice or a column `across` from it, in
        // the formations' frame, damped at `drag` per second by its nearness (ADR 0291), which
        // keeps a firm line thin. Kept apart from `oneBodyElementPull`, which the sheets and
        // the rings share, so their code compiles as it did.
        static float3 oneBodyElementDrag(float3 across, float3 tangent, float3 v, float drag,
                                         float spacing, float lever) {
            if (drag <= 0.0) return float3(0.0);
            float close = oneBodyNear(length(across),
                                      oneBodyElementReach * spacing / oneBodyReach);
            return -lever * close * drag * (v - dot(v, tangent) * tangent);
        }

        // The formations of `formationPull` as one body with the flock: in a frame tilted
        // and turned by the showing (`u.oneBody.zw`), pulling hardest off the flock's center,
        // each element at its own uneven place and strength (`u.formMeasures`), streaming the
        // flock near it along it at up to half its top speed, and lighting it by its
        // nearness, dimmed where it is crowded so a dense element doesn't burn out. `crowd`
        // is the particle's density against the settling density.
        static FormationBody oneBodyFormation(float3 p, float3 v, float pick, float crowd,
                                              constant FlockUniforms &u, float4 form) {
            float lever = u.oneBody.x;
            float4 M = u.formMeasures;
            float drawn = u.oneBody.w;
            // A showing the director drew; the panel's formation has none of its placing.
            float shown = drawn > 0.0 ? lever : 0.0;
            float t = u.motion.w;
            float spacing = u.fold.w;
            float phase = 17.0 * drawn;
            float uneven = lever * M.y;
            // The frame: the axis leaned toward the showing's side, then turned about itself.
            // At no lean and no turn it is `formationPull`'s.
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
            // Off the grid's center by part of a spacing on each axis.
            float3 shift = shown * spacing
                * float3(fract(13.7 * drawn), fract(29.3 * drawn), fract(41.9 * drawn));
            float3 local = float3(dot(p, a), dot(p, b), dot(p, c)) + shift;
            float3 vl = float3(dot(v, a), dot(v, b), dot(v, c));
            // Strongest around a point off the flock's center, weaker on its far side.
            float height = 2.0 * fract(11.9 * drawn) - 1.0;
            float around = shapeTau * fract(5.3 * drawn);
            float wide = sqrt(1.0 - height * height);
            float3 strongest = oneBodyOffCenter * u.bounds.x
                * float3(wide * cos(around), wide * sin(around), height);
            float present = 1.0 - shown * oneBodyFarSide
                * smoothstep(0.3, 1.5, length(p - strongest) / u.bounds.x);
            float3 cell = rint(local / spacing);
            float3 off = local - spacing * cell;
            float stream = 0.5 * u.motion.y;
            float stiff = M.z * present;
            // The lattice and the columns lose less on the far side by a showing's
            // structure (ADR 0291); `stiff` exactly at none, worked out from it so the sheets'
            // code rounds as it did.
            float firmStiff = mix(stiff, M.z, oneBodyFirmNear * u.formFirm.x);
            float3 pull = float3(0.0);
            float near = 0.0;
            float weights = 0.0;
            if (steerSeldom && u.form.x > 0.0) {
                // Sheets: planes square to the axis, each streaming its own way in its plane.
                float3 element = oneBodyElement(float3(0.9 * cell.x, 4.0 * local.yz), t, uneven,
                                                phase);
                float angle = 3.0 * organicWave(float3(0.9 * cell.x, 1.5 * local.yz), 0.2 * t,
                                                phase + 7.0);
                oneBodyElementPull(form.x, float3(off.x - spacing * element.z, 0.0, 0.0),
                                   float3(0.0, cos(angle), sin(angle)), element, vl, stiff,
                                   stream, spacing, lever, pull, near, weights);
            }
            if (u.form.y > 0.0) {
                // A lattice of lines along all three axes, each particle drawn to one by the
                // showing's split.
                float second = M.x + 0.5 * (1.0 - M.x);
                float3 along = pick < M.x ? float3(1, 0, 0)
                    : (pick < second ? float3(0, 1, 0) : float3(0, 0, 1));
                float3 keep = 1.0 - along;
                float3 key = float3(dot(cell * keep, float3(0.9, 1.3, 0.7)),
                                    dot(along, float3(0.0, 2.3, 4.6)), 4.0 * dot(local, along));
                float lineStream = stream;
                float lineDrag = u.formFirm.y;
                if (u.lines.x > 0.0) strandLonger(u.lines.x, key, lineStream, lineDrag);
                float3 element = oneBodyElement(key, t, uneven, phase);
                float3 moved = spacing * oneBodyBunch * uneven
                    * organicWave3(key * 0.5 + phase, 0.25 * t);
                // The particle's offset from its line's bent place (ADR 0388); `off` itself at
                // no bend, so the straight lattice's positions step as they did.
                float3 bent = off;
                if (u.formBend.x > 0.0) {
                    bent -= oneBodyLatticeBend(cell, along, local, spacing, t, phase, u.formBend);
                }
                oneBodyElementPull(form.y, (bent - moved) * keep, along, element, vl, firmStiff,
                                   lineStream, spacing, lever, pull, near, weights);
                pull += oneBodyElementDrag((bent - moved) * keep, along, vl, lineDrag, spacing,
                                           lever);
            }
            if (u.form.z > 0.0) {
                // Rings about the axis, stacked along it, driven round by the circulation. They
                // keep their whole pull on the far side: losing it there spread hard music's
                // flock past the tightness the rings are held to (`FlockRendererTests`).
                float r = length(local.yz);
                float2 out = local.yz / max(r, 1e-4);
                float index = max(rint(r / spacing), 1.0);
                float3 element = oneBodyElement(float3(0.9 * index + 0.37 * cell.x,
                                                       4.0 * local.yz), t, uneven, phase);
                float ring = spacing * (index + element.z);
                float3 round = float3(0.0, -out.y, out.x);
                element.y = 1.0;
                oneBodyElementPull(form.z, float3(off.x, (r - ring) * out), round, element, vl,
                                   M.z, stream, spacing, lever, pull, near, weights);
                pull += M.w * form.z * spacing * round;
            }
            if (steerSeldom && u.form.w > 0.0) {
                // Columns along the axis, each where its walk has taken it.
                float glides = 0.0;
                float2 rate = 0.0;
                if (u.strandWalk[2].x > 0.0) {
                    float2 at;
                    float2 from;
                    glides = strandNearest(local.yz / spacing, vl.yz / spacing, 1.0, 77u, u, at, from,
                                           rate);
                    cell.yz = at;
                    off.yz = spacing * from;
                }
                float3 key = float3(0.9 * cell.y + 1.3 * cell.z, 0.0, 4.0 * local.x);
                float lineStream = stream;
                float lineDrag = u.formFirm.z;
                if (u.lines.x > 0.0) strandLonger(u.lines.x, key, lineStream, lineDrag);
                float3 element = oneBodyElement(key, t, uneven, phase);
                float3 moved = spacing * oneBodyBunch * uneven
                    * organicWave3(key * 0.5 + phase, 0.25 * t);
                oneBodyElementPull(form.w, float3(0.0, off.yz - moved.yz), float3(1, 0, 0),
                                   element, vl, firmStiff, lineStream, spacing, lever, pull, near,
                                   weights);
                pull += oneBodyElementDrag(float3(0.0, off.yz - moved.yz), float3(1, 0, 0), vl,
                                           lineDrag, spacing, lever);
                if (glides > 0.0) {
                    pull += form.w / max(u.form.w, 1e-6) * glides
                        * strandCarried(float3(0.0, off.yz), float3(0.0, vl.yz - spacing * rate),
                                        u.motion.y, u);
                }
            }
            float close = near / max(weights, 1e-6);
            FormationBody body;
            body.pull = pull.x * a + pull.y * b + pull.z * c;
            float lit = (0.45 + 0.85 * close) * (0.7 + 0.3 * present)
                / (1.0 + 0.3 * max(crowd - 1.5, 0.0));
            body.light = mix(1.0, lit, lever);
            body.cover = oneBodyHazeHold * lever * close;
            return body;
        }

        // The share of a formation particle's color the Formation Light's tone takes at its
        // whole (ADR 0298), as `organicLight` toned a held particle; how far off the focus
        // plane through the flock's center its light halves, in sphere radii; and the density,
        // against the settling density, past which its light tops out.
        constant float oneBodyToneShare = 0.65;
        constant float oneBodyFocus = 1.0;
        constant float oneBodyLitCrowd = 1.5;

        // What the layers' gray share is multiplied by in `formationGray`: half the color gone
        // to their gray counts as all of it, as the stills on 06 at 12 s showed (`tint.w`
        // 0.49, the lower half pastel).
        constant float oneBodyGrayLayers = 2.0;

        // The least `formationGray` gives at the music's full level (ADR 0396), by the level:
        // a palette of one family on loud music still takes this much of the tone, the focus
        // plane and the crowd's cap, so a filled body in one saturated hue isn't one flat,
        // evenly lit ball. Quiet music keeps its light, the calm haze its white.
        constant float oneBodyGrayFloor = 0.5;

        // How far a formation particle's color is being grayed, 0 to 1, from what the frame's
        // color already says (ADR 0298): the layers' near-gray kick, by the share of the color
        // it takes (`1 − tint.w`), doubled; a palette of opposite hues a particle each, the
        // complement or the triad, whose hues add up to gray on a dense element; and the hit's
        // wash toward white, by how struck the particle is, `struck`. A vivid palette of one
        // family with no hit gives `oneBodyGrayFloor` times the music's level; the black and
        // white palettes, mono and the melody's, by their share in a cross-fade, none.
        static float formationGray(float struck, constant FlockUniforms &u) {
            float layered = saturate(oneBodyGrayLayers * (1.0 - u.tint.w));
            float from = (u.palette.x == 7.0 || u.palette.x == 8.0) ? 1.0 - u.palette.z : 0.0;
            float to = (u.palette.y == 7.0 || u.palette.y == 8.0) ? u.palette.z : 0.0;
            // A scheme's colors don't add up to gray, so they show through the tone.
            from *= 1.0 - u.scheme[8].w;
            to *= 1.0 - u.scheme[8].w;
            float plainFrom = (u.palette.x == 1.0 || u.palette.x == 6.0) ? 1.0 - u.palette.z : 0.0;
            float plainTo = (u.palette.y == 1.0 || u.palette.y == 6.0) ? u.palette.z : 0.0;
            float least = oneBodyGrayFloor * u.oneBody.y * (1.0 - plainFrom - plainTo);
            return saturate(max(max(max(layered, from + to), struck * u.flock.w), least));
        }

        // The share of the flock `lightFormations` relights (ADR 0396): all of it while an
        // older formation pulls; under a free look, the share no shape holds, since a held
        // particle takes `organicLight`.
        static float formationLitShare(constant FlockUniforms &u) {
            return any(u.form != 0.0) ? 1.0 : 1.0 - saturate(u.shapeLook.w);
        }

        // A formation particle at `p` lit as the field forms are, by the Formation Light value
        // `u.shapeLight.w` and by how far its color is being grayed, `gray` (ADR 0298): toned
        // warm toward the light and cool away by where it lies across the flock, at its own
        // brightest channel, so its neighbours share its hue, a dense element keeps it instead
        // of adding its particles' mixed hues up to gray, and no channel passes the old
        // light's brightest; dimmed off a focus plane through the flock's center, so the near
        // and far layers part; and topping out where it crowds, `crowd` its density against
        // the settling density. A vivid frame, `gray` 0, keeps its light as it was.
        static float3 formationLit(float3 light, float3 p, float depth, float crowd, float gray,
                                   constant FlockUniforms &u) {
            float R = u.bounds.x;
            float3 view = u.noteShape.xyz;
            float3 aside = u.shapeLight.xyz - dot(u.shapeLight.xyz, view) * view;
            float side = dot(p, aside / max(length(aside), 1e-4)) / R;
            float toLight = smoothstep(-0.7, 0.7, side);
            float3 tone = mix(u.scheme[5].rgb, u.scheme[6].rgb, toLight);
            float brightest = max(light.r, max(light.g, light.b));
            float3 toned = tone * (brightest / max(tone.r, max(tone.g, tone.b)));
            toned *= mix(u.scheme[7].w, 1.0, toLight);
            float off = (depth - u.viewProjection[3].w) / (oneBodyFocus * R);
            float soft = 1.0 / (1.0 + off * off);
            float top = min(1.0, oneBodyLitCrowd / max(crowd, 1e-3));
            float3 lit = mix(light, toned, oneBodyToneShare) * soft * top;
            return mix(light, lit, u.shapeLight.w * gray);
        }

        // The `light` of a particle at `p` in a cell of `density`, relit by `formationLit`. After
        // the steer, and only with the Formation Light over 0: in the steer kernel its code moved
        // the compiler's rounding of the sheets' light at 0. A struck particle's flash keeps its
        // light and takes the tone too.
        __attribute__((noinline)) static half4 formationRelit(half4 light, float3 p,
                                                              float density,
                                                              constant FlockUniforms &u) {
            float depth = (u.viewProjection * float4(p, 1.0)).w;
            float gray = formationGray(float(light.a), u) * formationLitShare(u);
            float3 lit = formationLit(float3(light.rgb), p, depth, density / u.steer.z, gray, u);
            return half4(half3(lit), light.a);
        }

        """

    /// Whether the steer's lights take the older formations' light (ADR 0298): the Formation
    /// Light over 0, the formations treated as one body, and one of them in the look, or a free
    /// look with some of the flock no shape holds (ADR 0396).
    static func relights(_ u: FlockUniforms) -> Bool {
        u.shapeLight.w > 0 && u.oneBody.x > 0 && (u.form != .zero || u.shapeLook.w < 1)
    }

    /// The terrains' field round their free particles, after `ShapeHold`, which it fills.
    static let around = """
        // The cover of a terrain's free particle `d` from its disc, `near` its nearness. Off
        // the organic treatment, its nearness, which keeps it out of the calm haze's drift.
        // Under it, the cover `organicLight` lights a particle by, so as the treatment comes in
        // it eases to a field form's flock's (ADR 0287): lit only close to the disc, past
        // `oneBodyLitOut` the dark free flock. Lit by its nearness, the flock filling the ball
        // round the disc was a bright haze, a fog round the terrain.
        static float oneBodyAroundCover(float near, float d, float R, constant FlockUniforms &u) {
            if (u.organicA.x <= 0.0) return near;
            float lit = 1.0 - smoothstep(0.0, oneBodyLitOut * R, d);
            float cover = oneBodyCover * u.oneBody.x * saturate(u.shapeLook.w) * lit;
            return mix(near, cover, saturate(5.0 * u.organicA.x));
        }

        // A free particle near a terrain (ADR 0282), which holds none of it: streamed round
        // the axis along its rings and gathered toward its disc by its nearness, lit by it,
        // and kept out of the calm haze's drift as near as it is. A bent plate (ADR 0289)
        // gathers it to the bent sheet, and as it curls the stream turns from round the axis
        // to across the bend, so in a tube the field streams round through it. Any other shape
        // leaves `hold` as it is.
        static ShapeHold oneBodyAround(float3 p, float3 v, ShapeHold hold,
                                       constant FlockUniforms &u) {
            if (!steerMusic || (steerOneField && steerFieldKind != 9u && steerFieldKind != 10u)
                || u.oneBody.x <= 0.0) return hold;
            float weight = 0.0;
            for (uint slot = 0; slot < 2; slot++) {
                uint kind = uint((slot == 0 ? u.shapeKinds.x : u.shapeKinds.z) + 0.5);
                if (kind == 9u || kind == 10u) weight += u.shapeWeights[slot];
            }
            if (weight <= 0.0) return hold;
            float R = u.shapeWeights.z;
            float3 a = u.axis.xyz;
            float3 b = sideOf(a);
            float3 c = cross(a, b);
            // From where the disc stands (ADR 0287), as its places are.
            float3 local = float3(dot(p, a), dot(p, b), dot(p, c)) - R * u.organicF.xyz;
            if (terrainBends(u)) {
                // Its own lines, apart from the flat plate's below: shared, they compile to
                // other roundings and the flat plate's field no longer draws bit for bit.
                float d;
                float3 n;
                float3 tangent;
                terrainAround(local, R, u, d, n, tangent);
                float3 force = oneBodyStreamForce(float3(dot(v, a), dot(v, b), dot(v, c)), n,
                                                  tangent, d, 1.0, R, weight, u);
                float near = oneBodyNear(d, R) * saturate(u.shapeLook.w);
                hold.pull = force.x * a + force.y * b + force.z * c;
                hold.light = mix(1.0, 0.3 + 0.9 * near, u.oneBody.x);
                // Lit by the treatment as a field form's flock is, as on the flat plate.
                hold.organic = oneBodyAroundCover(near, d, R, u);
                return hold;
            }
            float r = length(local.yz);
            float2 out = local.yz / max(r, 1e-4);
            // From the disc: along the axis, and past its rim.
            float3 off = float3(local.x, max(r - R, 0.0) * out);
            float d = length(off);
            float3 n = off / max(d, 1e-4);
            float3 tangent = float3(0.0, -out.y, out.x);
            float3 force = oneBodyStreamForce(float3(dot(v, a), dot(v, b), dot(v, c)), n, tangent,
                                              d, 1.0, R, weight, u);
            float near = oneBodyNear(d, R) * saturate(u.shapeLook.w);
            hold.pull = force.x * a + force.y * b + force.z * c;
            hold.light = mix(1.0, 0.3 + 0.9 * near, u.oneBody.x);
            // Out of the calm haze's drift as near the terrain as it is, and lit by the
            // treatment as a field form's flock is.
            hold.organic = oneBodyAroundCover(near, d, R, u);
            return hold;
        }

        """
}
