import Choreography
import Metal
import simd

/// The light a particle of the flocks that have parted from the body catches as it turns sharply (ADR 0661),
/// as the flash that crosses a shoal is the fish's own sides as they turn.
///
/// **What feeds it.** How fast its own heading turns in its own step, whatever turned it, times how fast it
/// goes: a slow one that wobbles gives nothing. The way it turns, against the eye and a light that wanders
/// slowly, so those that turn alike flash alike and the rest hardly. And how far those round it go as one, so
/// a flock that a hit throws apart, or thin dust, doesn't sparkle.
///
/// **What drains it.** Nothing is kept from step to step: it is gone when the turn is. Only the heading before the
/// step is held while the step runs, by the place in the list of those that live by themselves.
///
/// At Turn Glint 0, or with no flocks out, nothing runs and nothing is made.
final class TurnGlint {
    /// The slot of the headings, no other's on the steer's encoder.
    static let waysIndex = 20

    private var ways: MTLBuffer?

    var isMade: Bool { ways != nil }

    /// Binds the headings of up to half of a flock of `capacity`, more than ever part from the body.
    fileprivate func bind(
        _ encoder: MTLComputeCommandEncoder, _ device: MTLDevice, capacity: Int
    ) -> Bool {
        let length = 4 * max(capacity / 2, 1)
        if ways == nil || ways!.length < length {
            ways = device.makeBuffer(length: length, options: .storageModePrivate)
        }
        guard let ways else { return false }
        encoder.setBuffer(ways, offset: 0, index: Self.waysIndex)
        return true
    }
}

extension FlockRenderer {
    /// How far they glint, 0 for not at all.
    private var glintAmount: Float {
        guard pipelines.optional[.glintWays] != nil, pipelines.optional[.glintParticles] != nil
        else { return 0 }
        return direction?.turnGlint ?? 0
    }

    /// Keeps the headings of those listed, before their step.
    func encodeGlintWays(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard glintAmount > 0, steering.motion.x > 0,
            swarmGrid.turnGlint.bind(encoder, device, capacity: capacity)
        else { return }
        encodePass(.glintWays, encoder, threads: HalfSteer.partThreads(steering))
    }

    /// The glint of those listed after their step and every turn of it, and with it the light they carry by
    /// `carried`, 0 for none; false if there is none and that is still to be given.
    func encodeGlint(
        _ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms, carried: Float,
        after lanes: [SIMD4<Float>]
    ) -> Bool {
        guard glintAmount > 0, steering.motion.x > 0, swarmGrid.turnGlint.isMade else {
            return false
        }
        // Read all the same, for nothing.
        if carried == 0 {
            encoder.setTexture(swarmGrid.tempers.like, index: CarriedLightField.beforeIndex)
        }
        encoder.setLanes(
            lanes + [SIMD4(carried, glintAmount, 0, 0)], index: TemperField.lanesIndex)
        encodePass(.glintParticles, encoder, threads: HalfSteer.partThreads(steering))
        return true
    }
}

/// The glint in Metal (`TurnGlint`).
enum TurnGlintShaders {
    /// How fast a heading turns where the glint starts and where it is whole, in radians a second.
    static let turns: ClosedRange<Float> = 3.5...11
    /// How fast one goes where it starts and where it is whole, in body radii a second.
    static let paces: ClosedRange<Float> = 0.3...0.8
    /// How fast those round it go as one, of its own pace, where it starts and where it is whole.
    static let together: ClosedRange<Float> = 0.2...0.6
    /// How much light a whole glint adds, in the particle's own, and the most it comes to with what it carries.
    static let adds: Float = 2
    static let most: Float = 4
    /// The share left to one that turns with its side away from the light.
    static let away: Float = 0.25
    /// How far a whole glint takes the color to its own brightness, and what one that doesn't turn gives up
    /// for it, in hard music: in soft music hardly one glints.
    static let pale: Float = 0.75
    static let gives: Float = 0.08

    static let source = """
        // How fast the 9 bits over a temper's hold the most, in body radii a second.
        constant float glintFastest = 4.0;

        // The heading of one that lives by itself before its step, as a temper is packed, and over that how fast
        // it goes.
        kernel void glintWays(const device float4 *velocities [[buffer(1)]],
                              constant FlockUniforms &u [[buffer(2)]],
                              device uint *ways [[buffer(\(TurnGlint.waysIndex))]],
                              const device uint *parted [[buffer(\(TemperField.listIndex))]],
                              uint index [[thread_position_in_grid]]) {
            if (index >= parted[0] || index >= uint(u.grid.w) / 2u) return;
            float3 v = velocities[parted[\(PackedFlock.header)u + index]].xyz;
            float pace = length(v) / (glintFastest * u.reach.x);
            ways[index] = pace > 1e-4 ? temperPacked(v) | uint(saturate(pace) * 511.0) << 23 : 0u;
        }

        // The light it catches in a turn, 0 to 1, from the heading `was` to the velocity `v` in `dt` seconds.
        static float glintOf(uint was, float3 v, float dt, constant FlockUniforms &u) {
            float speed = length(v);
            if (was == 0u || speed < 1e-4) return 0.0;
            float3 way = v / speed;
            float3 turned = way - temperOf(was & temperBits);
            float far = length(turned);
            // By the slower of before and after: one that a hit throws off its way was no swimmer turning.
            float pace = min(speed / u.reach.x, float(was >> 23) * (glintFastest / 511.0));
            float glint = smoothstep(\(turns.lowerBound), \(turns.upperBound),
                                     2.0 * asin(min(0.5 * far, 1.0)) / dt)
                * smoothstep(\(paces.lowerBound), \(paces.upperBound), pace);
            if (glint <= 0.0) return 0.0;
            // It turns with its side to the inside of the turn, and that catches the light where it lies half way
            // between the light and the eye.
            float3 side = normalize(turned - dot(turned, way) * way + 1e-5);
            float3 toEye = -normalize(float3(u.viewProjection[0].w, u.viewProjection[1].w,
                                             u.viewProjection[2].w));
            float3 toLight = normalize(float3(sin(0.11 * u.motion.w), 0.9, cos(0.07 * u.motion.w)));
            float faces = dot(side, normalize(toEye + toLight + 1e-4));
            return glint * mix(\(away), 1.0, faces * faces);
        }

        // The light of one that lives by itself, after its step: by what its cell carries, and what it catches
        // as it turns.
        kernel void glintParticles(const device float4 *positions [[buffer(0)]],
                                   const device float4 *velocities [[buffer(1)]],
                                   constant FlockUniforms &u [[buffer(2)]],
                                   device half4 *lights [[buffer(5)]],
                                   const device uint *ways [[buffer(\(TurnGlint.waysIndex))]],
                                   constant float4 *lanes [[buffer(\(TemperField.lanesIndex))]],
                                   texture3d<float, access::sample> going
                                       [[texture(\(TemperField.goingIndex))]],
                                   texture3d<float, access::sample> carried
                                       [[texture(\(CarriedLightField.beforeIndex))]],
                                   const device uint *parted [[buffer(\(TemperField.listIndex))]],
                                   uint index [[thread_position_in_grid]]) {
            if (index >= parted[0]) return;
            uint id = parted[\(PackedFlock.header)u + index];
            \(CarriedLightShaders.lit)
            float glint = index < uint(u.grid.w) / 2u
                ? glintOf(ways[index], velocities[id].xyz, u.motion.x, u) : 0.0;
            // Thin dust gets none, or it would sparkle, nor one that those round it don't go along with: a hit
            // throws a flock apart, each its own way.
            float4 moved = going.sample(worldSampler, place);
            float along = length(moved.xyz) / max(moved.w * length(velocities[id].xyz), 1e-4);
            glint *= smoothstep(0.6 * most, 2.0 * most, much)
                * smoothstep(\(together.lowerBound), \(together.upperBound), along);
            float amount = lanes[\(CarriedLightField.firstLane)].y;
            float shown = min(1.0 + \(adds) * glint, max(\(TurnGlintShaders.most) / max(gives, 1.0), 1.0));
            color *= mix(1.0, (1.0 - \(TurnGlintShaders.gives) * (1.0 - lanes[3].w)) * shown, amount);
            // Between its light and its strongest channel, or a violet one would gain several times its light.
            float bright = 0.5 * (max(color.r, max(color.g, color.b)) + dot(color, float3(0.2126, 0.7152, 0.0722)));
            color = mix(color, float3(bright), \(pale) * amount * glint);
            lights[id].rgb = half3(color);
        }

        """
}
