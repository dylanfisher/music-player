import Choreography
import Metal
import simd

/// The stillness that spreads (`SpreadingFreeze`, ADR 0589) on the grid: each cell holds how long it has
/// been frozen and how long broken, below 0 before either, and takes the most of its neighbors' less
/// the time the stillness takes to cross to it. That time is the cell's own, by a noise, long where
/// few particles fly and endless past the reach, so the front is torn, follows the body's strands
/// and leaves places out. Before the steer the flock's own time (`LocalTimeShaders`) reads
/// it at each particle. Runs only while one spreads, holds or breaks.
enum SpreadingFreezeShaders {
    /// The textures the kernel reads the last step's from and writes this one's to.
    static let beforeIndex = 12
    static let afterIndex = 13
    static let lanesIndex = LocalTimeShaders.lanesIndex
    /// The seconds a cell takes to stop once the stillness reaches it, and to go on once broken.
    static let stops: Float = 0.12

    static let source = """
        // How long a cell has been frozen and broken before it is either, for the grid's edge too.
        constant float freezeNever = -8.0;

        kernel void spreadFreeze(texture3d<float, access::sample> density [[texture(0)]],
                                 texture3d<float, access::read> before [[texture(\(beforeIndex))]],
                                 texture3d<float, access::write> after [[texture(\(afterIndex))]],
                                 constant FlockUniforms &u [[buffer(2)]],
                                 constant float4 *lanes [[buffer(\(lanesIndex))]],
                                 uint3 at [[thread_position_in_grid]]) {
            int cells = int(u.grid.x);
            int3 cell = int3(at);
            if (any(cell >= cells)) return;
            float dt = u.motion.x - u.dense.z;
            float side = 2.0 * u.grid.z / u.grid.x;
            float3 middle = canvasIn(u.thrown.xyz, u);
            float3 inside = ((float3(cell) + 0.5) / u.grid.x * 2.0 - 1.0) * u.grid.z;
            float radius = max(u.reach.x, 1e-3);
            float3 q = (inside - middle) / radius;
            float phase = lanes[1].y;
            float coarse = organicWave(2.1 * q, 0.0, phase);
            float fine = organicWave(6.3 * q.yzx, 0.0, phase + 3.0);
            float torn = saturate(0.5 + 0.36 * coarse + 0.22 * fine);
            float3 away = q - lanes[0].xyz;
            float far = length(away) * (1.0 + 0.35 * organicWave(1.6 * q.zxy, 0.0, phase + 5.0));
            float crowd = densityAt(canvasOut(inside, u), density, u).a / max(u.hits.w, 1e-3);
            // The cells a second the stillness crosses, and the break, which goes through the empty.
            float2 pace = float2(lanes[0].w * mix(0.3, 1.7, torn) * smoothstep(0.15, 0.8, crowd)
                                     * (1.0 - smoothstep(0.8, 1.0, far / lanes[1].x)),
                                 lanes[2].w * mix(0.5, 1.5, torn)) * radius / side;
            bool clear = lanes[1].z > 0.5;
            float2 held = clear ? float2(freezeNever) : before.read(at).xy;
            held = select(held, held + dt, held > freezeNever * 0.5);
            float2 wait = 1.0 / max(pace, 1e-4);
            for (int way = 0; way < 27 && !clear; way++) {
                int3 step = int3(way % 3, way / 3 % 3, way / 9) - 1;
                int3 there = cell + step;
                if (way == 13 || any(there < 0) || any(there >= cells)) continue;
                float2 passed = before.read(uint3(there)).xy + dt - length(float3(step)) * wait;
                held = select(held, max(held, passed), passed > 0.0 && pace > 1e-2);
            }
            // Where it begins, a patch that starts from its middle.
            float seed = length(away) * (1.0 + 0.4 * fine);
            if (clear && seed < 0.3) held.x = max(held.x, 0.02 - 0.4 * seed / lanes[0].w);
            if (lanes[1].w > 0.5) {
                float struck = length(q - lanes[2].xyz) * (1.0 + 0.3 * fine);
                if (struck < 0.2) held.y = max(held.y, 0.02);
            }
            after.write(float4(held, 0.0, 0.0), at);
        }

        // How far a particle at `p` is frozen, 0 to 1, each later or sooner than the next one, so
        // the front has no edge and no cell shows.
        static float frozenAt(float3 p, uint identity, texture3d<float, access::sample> freeze,
                              constant FlockUniforms &u) {
            float3 at = cellOf(p, u);
            at += 0.8 * sin(at.yzx * 1.1 + 1.3 * sin(at.zxy * 0.77) + float3(0.0, 1.7, 4.1));
            float2 held = freeze.sample(gridSampler, (at + 0.5) / u.grid.x).xy;
            float late = 0.1 * random01(identity * 73u + 17u);
            return smoothstep(late, late + \(stops), held.x)
                * (1.0 - smoothstep(0.4 * late, 0.4 * late + \(0.5 * stops), held.y));
        }

        """
}

/// The grid's two states, made the first time a stillness spreads.
struct FreezeGrid {
    private var states: [MTLTexture] = []
    private var latest = 0
    /// Whether one is running, and whether its break has begun.
    private var isRunning = false
    private var isBroken = false
    /// Where the break begins, in body radii from the body's middle.
    private var struck = SIMD3<Float>.zero

    /// The last step's, which the particles read.
    var state: MTLTexture? { states.isEmpty ? nil : states[latest] }

    /// None spreads now, so the next one starts from a clear grid.
    mutating func rest() { isRunning = false }

    /// Makes the states; false if the GPU couldn't.
    fileprivate mutating func make(_ device: MTLDevice) -> Bool {
        guard states.isEmpty else { return true }
        guard let first = FlockRenderer.gridTexture(device),
            let second = FlockRenderer.gridTexture(device)
        else { return false }
        states = [first, second]
        return true
    }

    /// The step's lanes: its place and speed; its reach, noise, whether it starts and whether it
    /// starts to break; and where that starts and its speed. `hit` is where a kick lands now.
    fileprivate mutating func lanes(_ frame: SpreadingFreeze.Frame, hit: SIMD3<Float>?)
        -> [SIMD4<Float>]
    {
        let starts = !isRunning
        if starts { (isRunning, isBroken) = (true, false) }
        // A kick may be heard before its wave starts, which then breaks it there too.
        let breaks = frame.breaking > 0 && (!isBroken || hit != nil)
        if breaks {
            isBroken = true
            struck = frame.isStruck ? hit ?? -0.5 * frame.place : frame.place
        }
        return [
            SIMD4(frame.place, frame.speed),
            SIMD4(frame.reach, frame.seed, starts ? 1 : 0, breaks ? 1 : 0),
            SIMD4(struck, frame.breaking),
        ]
    }

    /// Binds the two states and turns them round.
    fileprivate mutating func bind(_ encoder: MTLComputeCommandEncoder) {
        encoder.setTexture(states[latest], index: SpreadingFreezeShaders.beforeIndex)
        encoder.setTexture(states[1 - latest], index: SpreadingFreezeShaders.afterIndex)
        latest = 1 - latest
    }
}

extension FlockRenderer {
    /// Steps the stillness on the steer's encoder before the flock's own time, which then reads it at
    /// `beforeIndex`; with none, or where the grid couldn't be made, what it reads there is unused.
    func encodeFreeze(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard let frame = direction?.freeze, frame.amount > 0,
            let pipeline = pipelines.optional[.spreadFreeze], freezeGrid.make(device)
        else {
            encoder.setTexture(grid, index: SpreadingFreezeShaders.beforeIndex)
            return
        }
        // A kick's wave starts where it lands.
        let middle = SIMD3(steering.thrown.x, steering.thrown.y, steering.thrown.z)
        let hit = events.newWave.map { ($0 - middle) / max(steering.reach.x, 1e-3) }
        freezeGrid.lanes(frame, hit: hit).withUnsafeBytes {
            encoder.setBytes(
                $0.baseAddress!, length: $0.count, index: SpreadingFreezeShaders.lanesIndex)
        }
        freezeGrid.bind(encoder)
        encoder.setComputePipelineState(pipeline)
        let side = Self.gridCells
        encoder.dispatchThreadgroups(
            MTLSize(width: side / 8, height: side / 8, depth: side / 4),
            threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 4))
        encoder.setTexture(freezeGrid.state, index: SpreadingFreezeShaders.beforeIndex)
    }
}
