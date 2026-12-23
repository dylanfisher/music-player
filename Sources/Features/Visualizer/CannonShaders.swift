import Choreography
import Metal
import simd

/// The cannon in Metal (ADR 0511, `Cannon`): a pass after the steer that eases each particle's
/// velocity toward a flow round the rings' own axis. The share of the flock that streams, by its
/// number, is drawn in behind the breech, runs down the shaft, spreads and slows past the mouth
/// and drifts back outside the hoops; the rest are held out of the shaft, in an uneven
/// stack of hoops, no two alike. The axis wanders, the shaft breathes and is lobed, and each
/// particle has a pace, a radius and a turning point of its own, so the stream is ragged and
/// nothing moves as one. A kick's slug is a front the stream near it closes on.
///
/// In a showing of the swimmers' the swimmers take the same way round, slower and looser, so
/// their cells hold.
///
/// The lanes are the pass's own, not `FlockUniforms`', and it runs only during a cannon.
enum CannonShaders {
    /// The amount under which the pass doesn't run.
    static let least: Float = 1e-3
    /// The pass's buffer, the split's, which binds its own lanes at each of its dispatches.
    static let index = CellSplitShaders.index
    /// The stream's pace in the shaft at the voice's least and most, and the way back's, in
    /// body radii a second.
    static let paces: ClosedRange<Float> = 0.7...1.5
    static let back: Float = 0.65
    /// How fast a particle in the shaft or the plume, and one outside, takes the flow's
    /// velocity, a second. The steer cuts a speed over the flock's pace at each step, so the
    /// shaft's has to win it back.
    static let grip: Float = 24
    static let looseGrip: Float = 14
    /// How fast the stream eddies outside the shaft, in body radii a second.
    static let eddying: Float = 0.12
    /// How much of the rings' axis's way off the flock's centre is taken back.
    static let centred: Float = 0.75
    /// How far apart the hoops are along the axis, in body radii, and how fast a particle takes
    /// its hoop's pull, a second.
    static let hoopsApart: Float = 0.29
    static let hoopGrip: Float = 18
    /// How fast a hoop turns at the most, either way, and the stream round its axis, in body
    /// radii a second.
    static let hoopTurn: Float = 0.35
    static let swirl: Float = 0.2
    /// How fast a hoop's particles run off its turn at the most, either way, and at the least
    /// half of it, in body radii a second.
    static let hoopSpread: Float = 0.9
    /// How fast the stream's particle goes round the axis on its own at the most, either way.
    static let spreading: Float = 0.6
    /// What a swimmer's pace is in the shaft and outside it, and its grip and its shaft's width,
    /// as shares of the stream's.
    static let swimPace: ClosedRange<Float> = 0.3...1.4
    static let swimGrip: Float = 0.6
    static let swimWide: Float = 1.7
    /// The share of the body's stream that runs among the swimmers.
    static let swimStream: Float = 0.3

    /// The pass's lanes for the director's `frame`: the amount, the stream's clock, the seed
    /// and whether the swimmers swim through; the shaft, the wall, the breech and the mouth; the
    /// stream's share, the mouth's way, the voice and a drop's fire; then each slug's place
    /// and strength.
    static func lanes(_ frame: Cannon.Frame) -> [SIMD4<Float>] {
        let draw = frame.draw
        var lanes = [
            SIMD4(frame.amount, frame.clock, draw.seed, frame.hasSwimmers ? 1 : 0),
            SIMD4(draw.shaft, draw.wall, draw.breech, draw.mouth),
            SIMD4(
                draw.stream * (0.75 + 0.5 * frame.voice) * (frame.hasSwimmers ? swimStream : 1),
                draw.sense, frame.voice, frame.fire),
        ]
        for index in 0..<Cannon.mostSlugs {
            guard index < frame.slugs.count else {
                lanes.append(.zero)
                continue
            }
            let slug = frame.slugs[index]
            let (from, to) = (draw.breech - 0.15, draw.mouth + 0.3)
            lanes.append(SIMD4(from + (to - from) * slug.along, slug.strength, 0, 0))
        }
        return lanes
    }

    /// What the rings' own pull is multiplied by under the director's `frame`, 1 for none and 0
    /// for a whole cannon, whose hoops the pass stacks itself: the rings' springs hold every
    /// particle to a plane, and stopped the stream's way back.
    static func rings(under frame: Cannon.Frame?) -> Float { 1 - (frame?.amount ?? 0) }

    /// Whether the pass runs for the director's `frame` on the steer uniforms `u`.
    static func runs(_ frame: Cannon.Frame?, _ u: FlockUniforms) -> Bool {
        guard let frame else { return false }
        return frame.amount > least && u.oneBody.x > 0
    }

    static let source = """
        // The stream's flow at `x` along the shaft and `r` out from it, in body radii: x along,
        // y out, both in radii a second, and z how firmly it holds. `own` and `turns` are the
        // particle's own numbers.
        static float3 cannonStream(float x, float r, float shaft, float own, float turns,
                                   float surge, constant float4 *cannon) {
            float wall = cannon[1].y;
            float breech = cannon[1].z;
            float mouth = cannon[1].w;
            float fire = cannon[2].w;
            float pace = mix(\(paces.lowerBound), \(paces.upperBound), cannon[2].z)
                * (0.7 + 0.6 * own) * surge;
            float inside = 1.0 - smoothstep(1.4 * shaft, 2.6 * shaft, r);
            float behind = 1.0 - smoothstep(breech - 0.05, breech + 0.1, x);
            float past = smoothstep(mouth - 0.05, mouth + 0.12, x);
            float between = (1.0 - behind) * (1.0 - past);
            float outer = 0.55 + 0.5 * own;
            // In the shaft, and back along the outside.
            float along = saturate(3.0 * inside) * pace
                - (1.0 - inside) * \(back) * smoothstep(2.0 * shaft, 1.2 * wall, r);
            float out = saturate(2.0 * inside) * 8.0 * (shaft * (0.1 + 0.75 * turns) - r)
                + (1.0 - saturate(2.0 * inside)) * 1.5 * (outer - r);
            float2 flow = between * float2(along, out);
            // Behind the breech, in toward the axis and on into the shaft.
            along = inside * 0.7 * pace + (1.0 - inside) * 2.0 * (breech - 0.2 * turns - x);
            flow += behind * float2(
                along, -1.4 * clamp((r - 0.6 * shaft * turns) / 0.12, -1.0, 1.0));
            // Past the mouth, a widening plume that slows and hangs, until each particle has
            // spread to a radius of its own and turns back.
            float gone = max(x - mouth, 0.0);
            float cone = 1.3 * shaft + 0.5 * gone;
            float run = (0.18 + 0.35 * turns * turns) * (1.0 + 1.2 * fire);
            float fade = exp(-min(gone / run, 8.0));
            float turned = smoothstep(0.15 + 0.35 * own, 0.3 + 0.4 * own, r);
            along = (1.0 - turned) * pace * fade - turned * \(back);
            out = (1.0 - turned) * 0.4 * pace * max(fade, 0.4) * clamp(r / cone, 0.4, 1.2)
                + turned * 1.1 * (outer - r);
            flow += past * float2(along, out);
            // A slug: the stream near its front keeps up with it and closes on it.
            float near = 0.0;
            for (uint index = 0; index < \(Cannon.mostSlugs)u; index++) {
                float4 slug = cannon[3u + index];
                if (slug.y <= 0.0) continue;
                float d = x - slug.x;
                float close = slug.y * exp(-min(d * d / 0.03, 12.0)) * inside;
                float front = (mouth - breech + 0.45) / \(Cannon.slugSeconds);
                flow.x = mix(flow.x, front - 5.0 * d, 0.8 * close);
                near = max(near, close);
            }
            flow.y += 0.3 * near;
            float firm = max(max(between, behind) * saturate(2.0 * inside), past * (1.0 - turned));
            return float3(clamp(flow, -4.0, 4.0), mix(\(looseGrip), \(grip), firm));
        }

        // The hoops' flow, as the stream's: toward the nearest of a stack of them, each at a
        // place, a radius, a lean and a thickness of its own that drift, with none in the shaft.
        static float3 cannonWall(float x, float r, float2 out, float shaft, float own,
                                 float turns, float phase, float t, constant float4 *cannon,
                                 thread float &round) {
            float breech = cannon[1].z;
            float apart = \(hoopsApart);
            float inX = clamp(x, breech + 0.5 * apart, cannon[1].w);
            float index = rint((inX - breech) / apart);
            uint key = uint(index + 8.0) * 7919u + uint(cannon[0].z);
            float2 lean = float2(random01(key), random01(key + 1u)) - 0.5;
            float place = breech + apart * (index + 0.4 * (random01(key + 2u) - 0.5))
                + r * dot(out, lean) * 0.25
                + 0.02 * organicWave(float3(1.7 * index, 2.0 * out), 0.3 * t, phase);
            float wall = cannon[1].y * (0.78 + 0.44 * random01(key + 3u)
                + 0.07 * organicWave(float3(2.3 * index, 1.3 * out), 0.25 * t, phase + 11.0));
            float thick = (0.03 + 0.1 * random01(key + 4u)) * (0.3 + 0.7 * turns);
            // Each hoop turns its own way, and each particle a little off it, so what comes to
            // a hoop from one side spreads round it. None stands still: the steer gathers the
            // flock a grid cell at a time, and on a thin hoop the particles that stood by a
            // cell packed into it, a bright bead in every cell.
            round = \(hoopTurn) * (2.0 * random01(key + 5u) - 1.0)
                + \(hoopSpread) * (own < 0.5 ? own - 1.0 : own);
            float off = r - wall - thick * (2.0 * own - 1.0);
            float along = x - place - 0.5 * thick * (2.0 * turns - 1.0);
            float clear = 1.0 - smoothstep(1.2 * shaft, 2.0 * shaft, r);
            return float3(clamp(-9.0 * along, -1.2, 1.2),
                          mix(clamp(-9.0 * off, -1.2, 1.2), 0.8, clear), \(hoopGrip));
        }

        // The pass: a step of the cannon's forces on each particle at the place the steer moved
        // it to.
        kernel void cannonParticles(
            device float4 *positions [[buffer(0)]], device float4 *velocities [[buffer(1)]],
            constant FlockUniforms &u [[buffer(2)]],
            constant float4 *cannon [[buffer(\(index))]],
            const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
            uint id [[thread_position_in_grid]]) {
            if (id >= uint(u.grid.w)) return;
            float dt = u.motion.x;
            if (dt <= 0.0) return;
            uint identity = identities[id];
            bool swimmer = u.swim.x > 0.0 && swims(identity, u);
            if (swimmer && cannon[0].w <= 0.0) return;
            float4 stored = positions[id];
            float3 v = velocities[id].xyz;
            float reach = max(u.reach.x, 1e-3);
            OneBodyFrame frame = oneBodyFrameOf(stored.xyz, u);
            float sense = cannon[2].y;
            float x = sense * dot(stored.xyz, frame.a) / reach;
            // The rings' axis runs up to two spacings off the flock's centre; the cannon's
            // keeps a part of that, so the way back has room on every side.
            float2 off = (u.oneBody.w > 0.0 ? u.oneBody.x : 0.0) * u.fold.w
                * fract(float2(29.3, 41.9) * u.oneBody.w);
            float2 q = (frame.local.yz - \(centred) * off) / reach;
            float t = u.motion.w;
            float clock = cannon[0].y;
            float phase = cannon[0].z * 0.0011;
            // The axis wanders along its length.
            q -= 0.03 * float2(organicWave(float3(1.9 * x, 0.7, 0.2), 0.3 * t, phase),
                               organicWave(float3(1.6 * x, 0.1, 1.1), 0.25 * t, phase + 4.0));
            float r = length(q);
            float2 out = q / max(r, 1e-4);
            float own = random01(identity * 31u + 7717u);
            float turns = random01(identity * 37u + 4111u);
            // The shaft breathes along its length and is lobed round it.
            float lobe = organicWave(float3(1.5 * out, 1.7 * x), 0.35 * t, phase + 2.0);
            float shaft = cannon[1].x * (1.0 + 0.14 * lobe + 0.25 * cannon[2].z);
            if (swimmer) shaft *= \(swimWide);
            float3 flow;
            float3 eddies = float3(0.0);
            float round = \(swirl) * (own - 0.2) + \(spreading) * (2.0 * turns - 1.0);
            if (swimmer || random01(identity * 41u + 911u) < cannon[2].x) {
                // Patches ride the stream, so it surges and thins.
                float surge = 1.0 + 0.22 * organicWave(
                    float3(3.0 * x - 2.2 * clock, 2.0 * q), 0.4 * t, phase + 7.0);
                flow = cannonStream(x, r, shaft, own, turns, surge, cannon);
                // Outside the shaft it eddies, so the way back is a drift and not a drawn loop.
                float3 eddy = organicWave3(4.0 * stored.xyz / reach + phase, 0.5 * t);
                eddies = \(eddying) * smoothstep(1.5 * shaft, 4.0 * shaft, r) * eddy;
                if (swimmer) {
                    // Slow in the shaft and quick on the way back, so most are seen inside.
                    float outside = smoothstep(shaft, 2.0 * shaft, r);
                    float pace = mix(\(swimPace.lowerBound), \(swimPace.upperBound), outside);
                    flow *= float3(float2(pace), \(swimGrip));
                }
            } else {
                flow = cannonWall(x, r, out, shaft, own, turns, phase, t, cannon, round);
            }
            float3 way = out.x * frame.b + out.y * frame.c;
            float3 turn = out.x * frame.c - out.y * frame.b;
            float take = cannon[0].x * (1.0 - exp(-flow.z * dt));
            float3 change = take * ((reach * flow.x - sense * dot(v, frame.a)) * sense * frame.a
                                    + (reach * flow.y - dot(v, way)) * way
                                    + 0.7 * (reach * round - dot(v, turn)) * turn
                                    + reach * eddies);
            velocities[id].xyz = v + change;
            positions[id] = float4(stored.xyz + change * dt, stored.w);
        }

        """
}

extension CellSplitShaders {
    /// The split's source and the cannon's, which the steer pass's source takes as one: one more
    /// piece there is past what the compiler type-checks in time.
    static let withCannon = source + CannonShaders.source
}

extension FlockRenderer {
    /// The cannon's pass (`CannonShaders`), after the steer on its encoder.
    func encodeCannon(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard let frame = direction?.cannon, CannonShaders.runs(frame, steering) else { return }
        let lanes = CannonShaders.lanes(frame)
        lanes.withUnsafeBytes {
            encoder.setBytes($0.baseAddress!, length: $0.count, index: CannonShaders.index)
        }
        encoder.setComputePipelineState(pipelines.cannonPipeline)
        dispatch(encoder, pipelines.cannonPipeline)
    }
}
