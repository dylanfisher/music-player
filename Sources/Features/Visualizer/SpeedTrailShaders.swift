import Choreography
import Metal
import simd

/// The streaks a change of speed leaves (`SpeedTrails`, ADR 0589): a pass after the flock's own time
/// that reads how far each trailing particle really went in the step against its velocity, keeps an
/// eased share of it, and from the two draws its streak longer: by how much slower it goes than it
/// did, which lingers as it brakes, and by how much faster, as it is let go. The draws read the
/// extra seconds of its way from the w of its place before the step, below 0, where every other
/// particle has its number. A freeze that spreads (`SpreadingFreeze`) dims what stands still through
/// the same number. Runs only from a catch until its streaks are gone, and where the flock steps in
/// parts, in the kernel that moves and lists them (`CarriedFlock`).
enum SpeedTrailShaders {
    /// How far each particle lags its own speed, by identity, and the pass's lanes: the slots of
    /// the flock's own time, which has run by then.
    static let index = LocalTimeShaders.index
    static let lanesIndex = LocalTimeShaders.lanesIndex

    /// The light a pixel of a long streak has against the particle's own.
    static let light: Float = 0.055

    static func lanes(_ frame: SpeedTrails.Frame, dims: Float, fresh: Bool) -> [SIMD4<Float>] {
        [
            SIMD4(frame.share, frame.brake * frame.amount, frame.release * frame.amount, 0),
            SIMD4(max(frame.memory, 0.05), fresh ? 1 : 0, dims, 0),
        ]
    }

    /// Whether `lanes` start the lags, of every particle, anew.
    static func starts(_ lanes: [SIMD4<Float>]) -> Bool { lanes.count > 1 && lanes[1].y > 0 }

    static let source = """
        // Whether a particle has a trail or a dimming to work out.
        static bool speedTrails(uint identity, constant float4 *lanes) {
            return lanes[1].z > 0.0 || random01(identity * 67u + 589u) < lanes[0].x;
        }

        // What the draws read in the w of `before`, a particle's place before the step, now at
        // `place` and going at `moving`; its lag moves on, by the seconds `late` too where the last
        // frame left it.
        static float speedTrailed(float3 place, float4 moving, float3 before, uint identity,
                                  device half *lags, constant float4 *lanes,
                                  constant FlockUniforms &u, float late = 0.0) {
            float dt = u.motion.x - u.dense.z;
            float way = length(moving.xyz) * dt;
            float lack = way > 1e-5 ? 1.0 - min(length(place - before) / way, 1.0) : 0.0;
            // The dimming of one that stands still, in whole numbers, the streak's seconds under them.
            float left = rint(63.0 * lanes[1].z * lack);
            if (random01(identity * 67u + 589u) >= lanes[0].x) return -left;
            float held = lanes[1].y > 0.5 ? 0.0 : float(lags[identity]);
            held += (lack - held) * (1.0 - exp(-(dt + late) / lanes[1].x));
            lags[identity] = half(held);
            float seconds = lack > held ? lanes[0].y * (lack - held)
                                        : lanes[0].z * 4.0 * (1.0 - held) * (held - lack);
            // A length of its own for each, few near the longest, so their ends fade out; and short
            // where few fly, where each would show as a line drawn on the dark.
            float own = random01(identity * 71u + 13u);
            seconds *= (0.15 + 0.85 * own * sqrt(own))
                * smoothstep(1.0, 5.0, moving.w / max(u.hits.w, 1e-3));
            return -(left + min(0.5 * seconds, 0.99));
        }

        kernel void trailSpeeds(const device float4 *positions [[buffer(0)]],
                                const device float4 *velocities [[buffer(1)]],
                                constant FlockUniforms &u [[buffer(2)]],
                                device float4 *previous [[buffer(4)]],
                                const device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                                device half *lags [[buffer(\(index))]],
                                constant float4 *lanes [[buffer(\(lanesIndex))]],
                                uint id [[thread_position_in_grid]]) {
            if (id >= uint(u.grid.w)) return;
            uint identity = identities[id];
            if (!speedTrails(identity, lanes)) return;
            previous[id].w = speedTrailed(positions[id].xyz, velocities[id], previous[id].xyz, identity,
                                          lags, lanes, u);
        }

        """

    /// The draws' share of it.
    static let drawing = """
        // The seconds of its way a particle's streak is longer by for a change of its speed, from
        // where it was before the step (`SpeedTrails`), 0 for one that trails none.
        static float speedTrail(float4 before, constant FlockUniforms &u) {
            return u.densityDrag.w == 0.0 ? 0.0 : 2.0 * fract(max(-before.w, 0.0));
        }
        // The share of its light a particle keeps for how still it is in a freeze that spreads.
        static float stillLight(float4 before, constant FlockUniforms &u) {
            return u.densityDrag.w == 0.0 ? 1.0 : 1.0 - floor(max(-before.w, 0.0)) * (1.0 / 63.0);
        }
        constant float speedTrailLight = \(light);
        // The longest such streak in pixels, or a tenth of the frame's height: the tiles hold no
        // line with an end `endReach` pixels before one.
        constant float longestTrail = 90.0;

        """
}

/// Each particle's lag, made the first time some trail.
struct SpeedTrailMemory {
    private(set) var lags: MTLBuffer?
    /// Whether the pass ran in the last step, so the lags are the last step's.
    fileprivate(set) var isRunning = false

    fileprivate mutating func make(_ device: MTLDevice, capacity: Int) {
        let length = capacity * MemoryLayout<UInt16>.stride
        guard lags?.length != length else { return }
        (lags, isRunning) = (device.makeBuffer(length: length, options: .storageModePrivate), false)
    }
}

extension FlockRenderer {
    /// Whether the pass runs in a step with this direction.
    var trailsSpeeds: Bool {
        (direction?.speedTrails.amount ?? 0) > 0 && pipelines.optional[.trailSpeeds] != nil
    }

    /// The pass on the steer's encoder, after every pass that moves the flock.
    func encodeSpeedTrails(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard steering.motion.x > 0 else { return }
        let frame = trailsSpeeds ? direction?.speedTrails ?? .init() : .init()
        let freeze = direction?.freeze ?? .init()
        let dims = steering.densityDrag.w > 0 ? freeze.dims * freeze.amount : 0
        guard frame.amount > 0 || dims > 0 else {
            speedTrails.isRunning = false
            return
        }
        speedTrails.make(device, capacity: capacity)
        let lanes = SpeedTrailShaders.lanes(frame, dims: dims, fresh: !speedTrails.isRunning)
        speedTrails.isRunning = frame.amount > 0
        // Read once the parts that take no forces have moved, too.
        if carried.waits {
            carried.trails(lanes, lags: speedTrails.lags)
        } else {
            encodeSpeedTrails(encoder, lanes, lags: speedTrails.lags)
        }
    }

    func encodeSpeedTrails(
        _ encoder: MTLComputeCommandEncoder, _ lanes: [SIMD4<Float>], lags: MTLBuffer?
    ) {
        encoder.setBuffer(lags, offset: 0, index: SpeedTrailShaders.index)
        lanes.withUnsafeBytes {
            encoder.setBytes(
                $0.baseAddress!, length: $0.count, index: SpeedTrailShaders.lanesIndex)
        }
        encodePass(.trailSpeeds, encoder)
    }
}
