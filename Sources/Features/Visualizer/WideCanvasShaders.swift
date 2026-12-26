import Choreography
import simd

/// The wide canvas in Metal (`WideCanvas`, ADR 0538). `space` maps a place to the flock's own
/// space, where the bound is a sphere and the grid a cube, by dividing its part along the
/// screen's horizontal by the stretch, and back; every read of the grid, the bound, its band and
/// the guard goes through it. Without `macro` both maps are the place itself, so the kernels of a
/// frame that isn't wide are the ones they were, to the instruction: the wide ones come from a
/// library of their own (`FlockRenderer.followCanvas`).
enum WideCanvasShaders {
    static let macro = "CANVAS_WIDE"
    /// `source` with the wide canvas's code in.
    static func wide(_ source: String) -> String { defining(macro, source) }

    /// `source` with `macro` set.
    static func defining(_ macro: String, _ source: String) -> String {
        "#define \(macro) 1\n" + source
    }

    /// The lanes: the horizontal's unit way, and one less the stretch's inverse; the stretch less
    /// one, how much more often than the body's the noise is read along the width, the lean and
    /// the throw; the waves; their height and tilt, the streams' push and phase; the camera's up
    /// and the streams' layers. All 0 with no canvas.
    static func encode(
        _ uniforms: inout FlockUniforms, _ frame: WideCanvas.Frame, axis: SIMD3<Float>,
        up: SIMD3<Float>
    ) {
        guard frame.share > 0 else { return }
        let stretch = frame.stretch
        uniforms.wide = (
            SIMD4(axis, 1 - 1 / stretch),
            SIMD4(
                stretch - 1, (stretch - 1) * (1 - frame.streaks), frame.lean * frame.share,
                frame.thrown * frame.share),
            frame.waves,
            SIMD4(
                frame.shape.x * frame.share, frame.shape.y, frame.shape.z * frame.share,
                frame.shape.w),
            SIMD4(up, frame.layers)
        )
    }

    /// How far along the width the field falls, against the way it falls across it.
    static let along: Float = 0.45
    /// How much the lean raises the field at the emptier end, and pushes the body there.
    static let leanRise: Float = 1.1
    static let leanPush: Float = 1.3
    /// The streams' push along the width, in reaches a second squared, before the stretch.
    static let streamPush: Float = 1.2
    /// The drop's throw, as the streams' push.
    static let throwPush: Float = 7
    /// How far past the middle, in reaches, a throw takes the body's particles toward an empty
    /// end instead of the one they are nearer to.
    static let throwLean: Float = 0.5

    static let space = """
        #if \(macro)
        // Where `p` lies in the flock's own space, and the place of `q` there.
        static float3 canvasIn(float3 p, constant FlockUniforms &u) {
            return p - u.wide[0].w * dot(p, u.wide[0].xyz) * u.wide[0].xyz;
        }
        static float3 canvasOut(float3 q, constant FlockUniforms &u) {
            return q + u.wide[1].x * dot(q, u.wide[0].xyz) * u.wide[0].xyz;
        }
        #else
        #define canvasIn(p, u) (p)
        #define canvasOut(q, u) (q)
        #endif

        """

    /// The field's and the pull's parts for the wide canvas, before `BodyGrowthShaders`'.
    static let field = """
        #if \(macro)
        // Where the noise is read for `q`: rounder than the flock's space is on the frame.
        static float3 canvasRead(float3 q, constant FlockUniforms &u) {
            return q + u.wide[1].y * dot(q, u.wide[0].xyz) * u.wide[0].xyz;
        }
        // The field's fall slowed along the width.
        static float3 canvasFall(float3 q, constant FlockUniforms &u) {
            return q - \(1 - along) * dot(q, u.wide[0].xyz) * u.wide[0].xyz;
        }
        // What the waves along the width and the lean add to the field at `q`: the slope in xyz.
        static float4 canvasWaves(float3 q, constant FlockUniforms &u) {
            float3 a = u.wide[0].xyz;
            float4 waves = u.wide[2];
            float x = dot(q, a);
            float tilt = u.wide[3].y;
            float y = dot(q, u.wide[4].xyz);
            float one = waves.x * x + tilt * y + waves.y;
            float two = waves.z * x - 1.7 * tilt * y + waves.w;
            float height = u.wide[3].x;
            float rise = \(leanRise) * u.wide[1].z;
            float value = height * (sin(one) + 0.6 * sin(two)) + rise * x;
            float along = height * (waves.x * cos(one) + 0.6 * waves.z * cos(two)) + rise;
            float up = height * tilt * (cos(one) - 1.02 * cos(two));
            return float4(along * a + up * u.wide[4].xyz, value);
        }
        // The streams along the width, each layer its own way, a push toward the emptier end,
        // and a drop's throw, each particle by its own number: in reaches a second squared.
        static float3 canvasPush(float3 q, float number, float inside, constant FlockUniforms &u) {
            float3 a = u.wide[0].xyz;
            float x = dot(q, a);
            float layer = u.wide[4].w * dot(q, u.wide[4].xyz)
                + 0.7 * u.wide[4].w * dot(q, cross(a, u.wide[4].xyz)) + 6.2831853 * u.wide[3].w;
            float way = sin(layer + 0.8 * sin(2.0 * x + u.wide[2].y));
            float room = 1.0 - smoothstep(0.7, 1.2, x * sign(way));
            float push = \(streamPush) * u.wide[3].z * way * room * inside;
            push += \(leanPush) * u.wide[1].z * (1.0 - smoothstep(0.6, 1.0, x * sign(u.wide[1].z)));
            if (u.wide[1].w > 1e-3) {
                float own = fract(number * 9173.0);
                float lean = \(throwLean) * clamp(u.wide[1].z, -1.0, 1.0);
                float side = x + 0.9 * (fract(number * 3191.0) - 0.5) + lean < 0.0 ? -1.0 : 1.0;
                push += \(throwPush) * u.wide[1].w * own * own * side
                    * (1.0 - smoothstep(0.9, 1.3, x * side));
            }
            return push * a;
        }
        // The shapes' hold, the two grounds' and the small flocks' stretched with the canvas, so
        // they run from edge to edge; the other shapes keep their proportions.
        static ShapeHold canvasHeld(float3 p, float3 v, uint id, float crowd,
                                    constant FlockUniforms &u) {
            uint kind = uint((u.shapeWeights.x >= u.shapeWeights.y ? u.shapeKinds.x
                                                                   : u.shapeKinds.z) + 0.5);
            bool spans = kind == \(ShapeKind.waveTerrain.rawValue)u
                || kind == \(ShapeKind.landscape.rawValue)u
                || kind == \(ShapeKind.subFlocks.rawValue)u;
            ShapeHold hold = shapeHold(spans ? canvasIn(p, u) : p, spans ? canvasIn(v, u) : v,
                                       id, crowd, u);
            if (spans) hold.pull = canvasOut(hold.pull, u);
            return hold;
        }
        #else
        #define canvasHeld shapeHold
        #endif

        """
}
