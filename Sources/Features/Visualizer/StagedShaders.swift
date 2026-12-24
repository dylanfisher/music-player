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

/// The line a collision or a snap acts along, taken from the view as it starts and kept, so the
/// camera's own move doesn't turn it.
struct StagedView {
    private var seed: Float = 0
    private var way = SIMD3<Float>(1, 0, 0)

    /// The lanes of either's pass for `frame`, the camera's `facing` its right, up and back. For a
    /// part of the flock, steered over a few steps, the hold is between the last two's.
    mutating func lanes(_ frame: StagedImpact.Frame, _ u: FlockUniforms, facing: simd_float3x3?)
        -> [SIMD4<Float>]
    {
        if frame.seed != seed {
            (seed, way) = (frame.seed, facing.map { $0 * frame.way } ?? frame.way)
        }
        let hold =
            frame.amount + (frame.before - frame.amount)
            * (u.motion.x > 0 ? u.dense.z / u.motion.x : 0)
        return [
            SIMD4(way, hold), SIMD4(frame.since, frame.drawn, frame.size, frame.seed),
            SIMD4(frame.torn, 0, 0, 0),
        ]
    }
}

extension StagedImpact.Frame {
    /// Whether the pass of `kind` runs.
    func runs(_ kind: StagedImpact.Kind) -> Bool {
        self.kind == kind && (amount > 0 || before > 0)
    }
}

extension FlockRenderer {
    /// The collision or the snap now: the director's, or by hand with it off.
    var stagedFrame: StagedImpact.Frame { direction?.staged ?? director.impacts.staged.frame }
}
