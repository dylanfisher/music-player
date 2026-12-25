import Choreography
import simd

/// A collision in Metal (ADR 0566, `StagedImpact`): a pass after the steer that parts the body along a
/// ragged gap, lets the two sides fall into each other, each particle at a pace of its own so all of
/// them reach the middle about the beat, and sprays what meets there out sideways in uneven tongues,
/// over a contact that is bowed, thick and leans out of the picture. At an amount of 0 the pass
/// doesn't run.
enum CollisionShaders {
    static let index = 21
    /// How firmly a particle takes each speed, a second; the fastest fall and the fastest spray, in
    /// body radii a second.
    static let grip: Float = 26
    static let fall: Float = 6.5
    static let spray: Float = 7.4

    static let source = """
        // A step of the collision on particle `identity`, at the place the steer moved it to.
        static void collided(thread float3 &place, thread float3 &v, uint identity,
                             constant FlockUniforms &u, constant float4 *hit) {
            float dt = u.motion.x;
            if (dt <= 0.0 || hit[0].w <= 0.0) return;
            float reach = max(u.reach.x, 1e-3);
            float3 way = hit[0].xyz;
            float t = hit[1].x;
            float apart = hit[1].y;
            float size = hit[1].z;
            float phase = hit[1].w * 0.0137;
            uint key = identity * 47u + uint(hit[1].w) * 7919u;
            float own = random01(key);
            float turns = random01(key + 1u);
            float third = random01(key + 2u);
            // A few are never taken: they hang between the halves and round the sheet.
            if (third > 0.8 + 0.14 * size) return;
            float3 p = (canvasIn(place, u) - canvasIn(u.thrown.xyz, u)) / reach;
            float3 flat = p - dot(p, way) * way;
            float round = length(flat);
            // Each its own way out, so none of them share a spoke near the middle.
            float3 astray = float3(own, turns, random01(key + 3u)) - 0.5;
            float3 out = flat + 0.35 * (astray - dot(astray, way) * way);
            out /= max(length(out), 1e-3);
            float broad = organicWave(2.1 * flat, 0.0, phase);
            float fine = organicWave(5.7 * flat, 0.0, phase + 4.0);
            float s = dot(p, way) - 0.17 * broad - 0.07 * fine;
            float side = s >= 0.0 ? 1.0 : -1.0;
            float far = abs(s);
            float3 now = canvasIn(v, u) / reach;
            float along = dot(now, way);
            // How thick this one lies on the contact.
            float rest = 0.02 + 0.26 * own * own * (0.6 + 0.5 * round);
            float falls = smoothstep(-\(StagedImpact.fallSeconds), -\(StagedImpact.fallSeconds) + 0.1,
                                     t - 0.1 * turns);
            float3 want = now;
            float take;
            if (t < 0.0 && falls <= 0.0) {
                // Parted along a ragged gap, what is near it first, and the rest carried a little.
                float gap = apart * (0.24 + 0.26 * size) * (0.6 + 0.8 * own) * (1.0 + 0.45 * fine);
                float open = clamp(4.0 * (gap - far), 0.0, 1.5);
                want += side * (open + 0.12 * apart * exp(-2.0 * far) - side * along) * way;
                // Each draws in unevenly, so the sheet starts from the middle with room to fly.
                float wide = 0.3 + 0.3 * turns + 0.14 * broad;
                float outside = smoothstep(wide, wide + 0.35, round);
                want -= 1.5 * apart * (0.35 + 0.95 * own) * outside * flat / max(round, 1e-3);
                take = apart * max(1.0 - smoothstep(gap, gap + 0.25, far), 0.75 * outside)
                    + 0.1 * apart;
                want = shortOfBound(want, p, 0.6 + 0.5 * turns);
            } else {
                float late = 0.14 * turns + 0.05 * (1.0 + broad);
                float left = max(late - t, 0.05);
                float drop = min((far - rest) / left, \(fall) * (0.45 + 0.6 * turns));
                float arrived = 1.0 - smoothstep(0.03, 0.2, far - rest);
                // The sheet: a few uneven tongues, gaps between them, none two alike.
                float tongue = organicWave(2.7 * out + 0.7 * flat, 0.0, phase + 11.0)
                    + 0.6 * organicWave(6.7 * out + 1.9 * flat, 0.0, phase + 15.0);
                float splash = t - 0.12 * turns;
                float goes = smoothstep(-0.9, 1.2, tongue);
                float speed = \(spray) * (0.4 + 0.6 * size) * (0.12 + 0.88 * goes)
                    * (0.3 + 0.95 * own) * arrived * smoothstep(0.0, 0.05, splash)
                    * exp(-max(splash, 0.0) / 0.4);
                float3 bends = organicWave3(1.7 * flat + phase + 23.0, 0.0);
                want = -side * drop * way;
                want += (0.7 - 0.6 * arrived) * (now - along * way);
                // It flies out bowed and frayed, further off the contact the further out it is.
                want += speed * (out + 0.35 * min(1.6 * round, 1.0)
                                     * (bends - dot(bends, way) * way)
                                 + (0.55 * bends.x + 0.8 * (turns - 0.5)) * round * way);
                want = shortOfBound(want, p, 0.74 + 0.45 * turns);
                take = falls * exp(-max(splash - 0.25, 0.0) / 0.45);
            }
            float3 change = hit[0].w * take * (1.0 - exp(-\(grip) * dt)) * (want - now);
            change = canvasOut(reach * change, u);
            v += change;
            place += change * (dt - u.dense.z);
        }

        """
}

/// A snap in Metal (ADR 0566, `StagedImpact`): a pass after the steer that draws the body in across a
/// line and out along it, toward the crests of a field of waves long along the line, so it thins into
/// strands that join and part and that nothing counts; then it tears where another field is low, and
/// each piece recoils to its own thick part. At an amount of 0 the pass doesn't run.
enum SnapShaders {
    static let index = 22
    static let grip: Float = 14
    static let recoil: Float = 6.5

    static let source = """
        // The slope of `organicWave` at a phase of 0.
        static float3 waveSlope(float3 x, float seed) {
            constexpr float3 a = float3(1.31, 0.67, -0.92);
            constexpr float3 b = float3(-0.58, 1.19, 0.83);
            constexpr float3 c = float3(0.79, -1.07, 1.23);
            return 0.6 * (cos(dot(x, a) + seed) * a + cos(dot(x, b) + 1.7 * seed) * b
                          + cos(dot(x, c) + 2.9 * seed) * c);
        }

        // A step of the snap on particle `identity`, at the place the steer moved it to.
        static void snapped(thread float3 &place, thread float3 &v, uint identity,
                            constant FlockUniforms &u, constant float4 *snap) {
            float dt = u.motion.x;
            if (dt <= 0.0 || snap[0].w <= 0.0) return;
            float reach = max(u.reach.x, 1e-3);
            float3 way = snap[0].xyz;
            float t = snap[1].x;
            float drawn = snap[1].y;
            float size = snap[1].z;
            float phase = snap[1].w * 0.0137;
            float torn = snap[2].x;
            uint key = identity * 53u + uint(snap[1].w) * 7919u;
            float own = random01(key);
            float turns = random01(key + 1u);
            // A loose tenth stays out as a haze round it.
            if (random01(key + 2u) > 0.82 + 0.1 * size) return;
            float3 p = (canvasIn(place, u) - canvasIn(u.thrown.xyz, u)) / reach;
            float3 now = canvasIn(v, u) / reach;
            // The line bends, so the body is drawn along no straight one.
            float along = dot(p, way);
            float3 bend = organicWave3(1.3 * along * way + phase, 0.0);
            bend -= dot(bend, way) * way;
            float3 off = p - along * way - 0.22 * bend;
            // Where along it, and on which side, it gives first.
            float3 thick = 3.6 * along * way + 1.9 * off + 0.5 * organicWave3(2.9 * p + phase, 0.0);
            float whole = organicWave(thick, 0.0, phase + 7.0)
                + 0.3 * organicWave(2.6 * thick, 0.0, phase + 9.0);
            float gives = t >= 0.0 ? 1.0
                : smoothstep(1.8 - 2.4 * torn, 2.2 - 2.4 * torn, -whole + 0.4 * (turns - 0.5));
            float3 want;
            float take;
            // Drawn out: in across the line, toward the strands, and out along it.
            float3 strands = waveSlope(3.4 * off + 0.5 * along * way, phase + 3.0);
            strands -= dot(strands, way) * way;
            float wide = 0.1 + 0.3 * own * (1.0 + 0.6 * whole);
            float across = length(off);
            want = -3.6 * drawn * (0.5 + size) * smoothstep(wide, wide + 0.4, across) * off
                    / max(across, 1e-3)
                + 0.55 * drawn * strands
                + 0.9 * drawn * (0.4 + size) * along * (0.4 + 1.1 * turns) * way;
            want = shortOfBound(want, p, 0.7 + 0.55 * turns);
            take = 0.9 * drawn * (0.4 + 0.6 * own);
            if (gives > 0.0) {
                // Torn: back along the line to the thick part of its own piece, and out across.
                float3 toThick = waveSlope(thick, phase + 7.0);
                float slope = dot(toThick, way);
                float fresh = t < 0.0 ? 0.45 : exp(-t / 0.2);
                float3 back = \(recoil) * (0.45 + 0.55 * size) * (0.35 + 0.95 * own) * fresh
                        * clamp(1.1 * slope, -1.2, 1.2) * way
                    + 1.3 * fresh * (toThick - slope * way)
                    + 1.5 * fresh * off + 0.6 * fresh * strands;
                want = mix(want, shortOfBound(back, p, 0.7 + 0.5 * turns), gives);
                take = mix(take, t < 0.0 ? 0.8 : exp(-t / 0.7), gives);
            }
            float3 change = snap[0].w * take * (1.0 - exp(-\(grip) * dt)) * (want - now);
            change = canvasOut(reach * change, u);
            v += change;
            place += change * (dt - u.dense.z);
        }

        """
}

/// The line a collision or a snap acts along, taken from the view as it starts and kept, so the
/// camera's own move doesn't turn it.
struct StagedView {
    private var seed: Float = 0
    private var way = SIMD3<Float>(1, 0, 0)
    private var path = FlybyPath()

    /// The lanes of either's pass for `frame`, the camera's `facing` its right, up and back. For a
    /// part of the flock, steered over a few steps, the hold is between the last two's.
    mutating func lanes(_ frame: StagedImpact.Frame, _ u: FlockUniforms, facing: simd_float3x3?)
        -> [SIMD4<Float>]
    {
        let hold = take(frame, u, facing: facing)
        return [
            SIMD4(way, hold), SIMD4(frame.since, frame.drawn, frame.size, frame.seed),
            SIMD4(frame.torn, 0, 0, 0),
        ]
    }

    /// Those of a flyby's (`FlybyShaders`).
    mutating func flybyLanes(
        _ frame: StagedImpact.Frame, _ u: FlockUniforms, facing: simd_float3x3?
    ) -> [SIMD4<Float>] {
        let hold = take(frame, u, facing: facing)
        return [
            SIMD4(path.near, hold), SIMD4(path.heading, frame.along),
            SIMD4(path.nearest, path.bend, path.goes, frame.rate),
            SIMD4(frame.seed, FlockRenderer.hasWorld(u) ? 1 : 0, 0, 0),
        ]
    }

    /// Takes the view for a new one, and returns the hold.
    private mutating func take(
        _ frame: StagedImpact.Frame, _ u: FlockUniforms, facing: simd_float3x3?
    ) -> Float {
        if frame.seed != seed {
            (seed, way, path) = (frame.seed, facing.map { $0 * frame.way } ?? frame.way, frame.path)
            if let facing {
                (path.near, path.heading) = (facing * path.near, facing * path.heading)
            }
        }
        return frame.amount + (frame.before - frame.amount)
            * (u.motion.x > 0 ? u.dense.z / u.motion.x : 0)
    }
}

extension StagedImpact.Frame {
    /// Whether the pass of `kind` runs.
    func runs(_ kind: StagedImpact.Kind) -> Bool {
        self.kind == kind && (amount > 0 || before > 0)
    }
}

extension FlockRenderer {
    /// The collision, the snap or the flyby now: the director's, or by hand with it off.
    var stagedFrame: StagedImpact.Frame { direction?.staged ?? director.impacts.staged.frame }
}
