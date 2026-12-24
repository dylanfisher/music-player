import Choreography
import simd

/// A swell's sound in Metal (ADR 0550, `SwellSound`), in the pass of a drop's act, as pushes on
/// each particle (rule 17). The wobble rocks torn parts of the body to and fro, each its own way,
/// by its own amount and out of step with the next, and some hardly at all, so the body shivers
/// as a struck thing does and never swings whole. The noise stirs eddies of three sizes, and
/// a pitch that moves faster hands over from the large ones to the small.
enum SwellSoundShaders {
    /// How far a whole wobble takes a particle each way, in body radii, the fastest it drives
    /// one, in radii a second, and how firmly, a second.
    static let swing: Float = 0.16
    static let fastest: Float = 2.6
    static let grip: Float = 26
    /// How fast the eddies go at most, in radii a second, and how firmly.
    static let eddies: Float = 1.5
    static let stirGrip: Float = 13

    static func runs(_ frame: SwellSoundFrame?) -> Bool { frame?.runs == true }

    /// The lanes for `frame`: the rocking's pace, its angle, how far apart its parts are and its
    /// seed; then the stirring, how fine it is and how far it has turned. For the half of the
    /// flock that `u` steers over two steps, each amount is the mean of theirs.
    static func lanes(_ frame: SwellSoundFrame?, _ u: FlockUniforms) -> [SIMD4<Float>] {
        guard let frame, frame.runs else { return [.zero, .zero] }
        let earlier = u.motion.x > 0 ? u.dense.z / u.motion.x : 0
        let turn = 2 * Float.pi * frame.rate
        let rock = frame.rock + (frame.rocked - frame.rock) * earlier
        return [
            SIMD4(
                rock * min(swing * turn, fastest),
                frame.phase - turn * 0.5 * u.dense.z, frame.apart, frame.seed),
            SIMD4(
                frame.stir + (frame.stirred - frame.stir) * earlier, frame.fine, frame.turned, 0),
        ]
    }

    static let source = """
        // A step of a swell's sound on particle `identity`, at the place the steer moved it to.
        static void swellMoved(thread float3 &place, thread float3 &v, uint identity,
                               constant FlockUniforms &u, constant float4 *sound) {
            float dt = u.motion.x;
            float4 rock = sound[0];
            float4 stir = sound[1];
            if (dt <= 0.0 || (rock.x <= 0.0 && stir.x <= 0.0)) return;
            float reach = max(u.reach.x, 1e-3);
            float3 p = (canvasIn(place, u) - canvasIn(u.thrown.xyz, u)) / reach;
            float own = random01(identity * 37u + 4111u);
            // How far out each may be driven, so none pile up at one distance.
            float limit = 0.9 + 0.8 * random01(identity * 19u + 71u);
            float room = 1.0 - smoothstep(limit - 0.25, limit + 0.3, length(p));
            float3 change = float3(0.0);
            if (rock.x > 0.0) {
                float phase = rock.w * 0.0173;
                float part = organicWave(1.7 * p, 0.0, phase);
                float torn = organicWave(4.6 * p, 0.0, phase + 4.0);
                // Some parts swing far and some stand nearly still.
                float takes = clamp(0.45 + 0.6 * organicWave(1.3 * p, 0.0, phase + 9.0)
                                        + 0.3 * torn, 0.04, 1.4) * (0.35 + 0.95 * own);
                float late = (1.4 + 1.6 * rock.z) * part + 0.25 * torn + 0.9 * (own - 0.5);
                // Out and in, and to a side that turns through the body: opposite sides go
                // opposite ways, so it isn't carried along as one.
                float3 out = p / max(length(p), 0.05);
                float3 way = normalize(out + 0.9 * cross(out, organicWave3(1.6 * p + phase, 0.0))
                                       + 1e-3);
                float pace = reach * room * rock.x * takes * cos(rock.y - late);
                float along = dot(v, way);
                float more = pace > 0.0 ? max(pace - along, 0.0) : min(pace - along, 0.0);
                change += (1.0 - exp(-\(grip) * dt)) * more * way;
            }
            if (stir.x > 0.0) {
                // The shares of the large, the middling and the small eddies.
                float small = smoothstep(0.35, 0.95, stir.y);
                float large = 1.0 - smoothstep(0.05, 0.55, stir.y);
                float middling = max(1.0 - small - large, 0.0);
                float t = stir.z;
                float3 eddy = float3(0.0);
                if (large > 0.0) eddy += large * organicWave3(2.2 * p, t);
                if (middling > 0.0) eddy += middling * organicWave3(5.2 * p.zxy, t);
                if (small > 0.0) eddy += small * organicWave3(11.0 * p.yzx, t);
                // Across the way out for the most part, so they roll over the body and don't shift it.
                eddy = 1.2 * cross(p / max(length(p), 0.05), eddy) + 0.3 * eddy;
                float where = clamp(0.55 + 0.6 * organicWave(1.6 * p, t, 5.0), 0.05, 1.3);
                float3 flow = \(eddies) * reach * room * where * (0.4 + 0.8 * own) * eddy;
                change += stir.x * (1.0 - exp(-\(stirGrip) * dt)) * (flow - 0.35 * v);
            }
            v += change;
            place += change * (dt - u.dense.z);
        }

        """
}
