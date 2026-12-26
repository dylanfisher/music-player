import Choreography
import Metal
import simd

/// The flock's start (ADR 0626): with no seed, six swirling clumps in the same places each time;
/// with a play's seed, clumps whose number, shares, sizes, stretch, bend and places are all drawn
/// from it, one of them the largest, so each opening is its own lopsided shape.
enum FlockStart {
    /// One drawn clump, laid out as the shader's.
    struct Clump {
        /// Its center, and the share of the particles in it and the clumps before it.
        var center: SIMD4<Float>
        /// Its three half axes, at right angles.
        var long: SIMD4<Float>
        var across: SIMD4<Float>
        var thin: SIMD4<Float>
        /// What its long axis curves by, and how fast its particles start around `spin`.
        var bend: SIMD4<Float>
        /// The axis it swirls about, and how far its particles gather to its middle.
        var spin: SIMD4<Float>
    }

    /// The farthest from the middle a particle starts: today's centers reach 0.6 and their
    /// clumps 0.35 more.
    static let bound: Float = 0.95
    /// The longest a clump reaches from its center.
    static let mostReach: Float = 0.75

    static func clumps(seed: UInt32) -> [Clump] {
        var random = SeededRandom(seed: seed ^ 0x5EED_F10C)
        func span(_ low: Float, _ high: Float) -> Float { low + (high - low) * random.next() }
        func direction() -> SIMD3<Float> {
            let z = span(-1, 1)
            let angle = span(0, 2 * .pi)
            let round = max(1 - z * z, 0).squareRoot()
            return SIMD3(round * cos(angle), round * sin(angle), z)
        }
        // A play leans toward few clumps as often as many.
        let count = 2 + Int(random.next() * 11)
        let largest = count < 4 ? span(0.5, 0.8) : span(0.3, 0.7)
        let weights = (1..<count).map { _ in 0.04 + pow(random.next(), 3) }
        let rest = weights.reduce(0, +)
        let shares = [largest] + weights.map { (1 - largest) * $0 / rest }
        // Particles per unit of a clump's volume: today's six have 3.9.
        let packing = span(2, 6)
        var made: [Clump] = []
        var total: Float = 0
        for (index, share) in shares.enumerated() {
            total += share
            let size = min(cbrt(share / (packing * pow(2, span(-1, 0.7)))), 0.5)
            let stretch = 1 + pow(random.next(), 1.5) * 1.5
            let wide = span(0.7, 1.3)
            let along = direction()
            let across = simd_normalize(simd_cross(along, direction()))
            var axes = [
                along * size * stretch, across * size * wide,
                simd_cross(along, across) * size / (stretch * wide).squareRoot(),
            ]
            var bend = across * size * stretch * span(-0.7, 0.7)
            var reach = axes.map(simd_length).max()! + simd_length(bend)
            if reach > mostReach {
                let fit = mostReach / reach
                axes = axes.map { $0 * fit }
                bend *= fit
                reach = mostReach
            }
            var center = direction() * (index == 0 ? span(0, 0.45) : span(0.2, bound))
            // Some grow off an end of an earlier one, so clumps trail into each other.
            if index > 0, random.next() < 0.5 {
                let parent = made[Int(random.next() * Float(made.count))]
                let end = SIMD3(parent.long.x, parent.long.y, parent.long.z)
                center =
                    SIMD3(parent.center.x, parent.center.y, parent.center.z)
                    + end * (random.next() < 0.5 ? -1 : 1) * span(0.8, 1.5)
                    + direction() * size * span(0.2, 0.9)
            }
            let room = max(bound - reach, 0)
            if simd_length(center) > room { center *= room / simd_length(center) }
            made.append(
                Clump(
                    center: SIMD4(center, index == count - 1 ? 1 : total),
                    long: SIMD4(axes[0], 0), across: SIMD4(axes[1], 0), thin: SIMD4(axes[2], 0),
                    bend: SIMD4(bend, span(0.25, 0.65)), spin: SIMD4(direction(), span(0, 0.5))))
        }
        return made
    }

    /// The kernel, after the shader's `hash`, `random01` and `inBall`.
    static let source = """
        struct StartClump {
            float4 center;
            float4 along;
            float4 across;
            float4 thin;
            float4 bend;
            float4 spin;
        };

        // Starts the flock as swirling clumps, from a hash of each index so a run repeats:
        // the `drawn` clumps of a play's seed, or with none six in places of their own.
        kernel void seedParticles(device float4 *positions [[buffer(0)]],
                                  device float4 *velocities [[buffer(1)]],
                                  constant uint &count [[buffer(2)]],
                                  device float4 *previous [[buffer(3)]],
                                  device half4 *lights [[buffer(4)]],
                                  constant StartClump *clumps [[buffer(5)]],
                                  constant uint &drawn [[buffer(6)]],
                                  device uint *slots [[buffer(\(ParticleSort.slotsIndex))]],
                                  device uint *identities [[buffer(\(ParticleSort.identitiesIndex))]],
                                  uint id [[thread_position_in_grid]]) {
            if (id >= count) return;
            // Its alpha holds what's left of the last hit, which the first step reads.
            lights[id] = half4(0.0h);
            float3 place;
            float3 velocity;
            if (drawn == 0) {
                uint clump = hash(id * 3u + 1u) % 6u;
                float3 center = inBall(random01(clump * 7u + 11u), random01(clump * 7u + 12u),
                                       random01(clump * 7u + 13u)) * 0.6;
                float3 axis = normalize(inBall(random01(clump * 7u + 14u),
                                               random01(clump * 7u + 15u), 1.0) + 0.001);
                float3 offset = inBall(random01(id * 5u + 101u), random01(id * 5u + 102u),
                                       random01(id * 5u + 103u)) * 0.35;
                place = center + offset;
                velocity = cross(axis, offset) * 0.6;
            } else {
                float share = random01(id * 5u + 105u);
                uint clump = 0u;
                while (clump + 1u < drawn && share >= clumps[clump].center.w) clump++;
                StartClump c = clumps[clump];
                float3 b = inBall(random01(id * 5u + 101u), random01(id * 5u + 102u),
                                  random01(id * 5u + 103u));
                // Gathered to the middle, so no clump has a ball's hard edge.
                b *= pow(length(b) + 0.001, c.bend.w);
                float3 offset = c.along.xyz * b.x + c.across.xyz * b.y + c.thin.xyz * b.z
                    + c.bend.xyz * (b.x * b.x - 0.3);
                place = c.center.xyz + offset;
                place *= min(1.0, \(bound) / max(length(place), 0.001));
                velocity = cross(c.spin.xyz, offset) * c.spin.w;
            }
            positions[id] = float4(place, random01(id * 5u + 104u));
            previous[id] = positions[id];
            // Its identity, which the sort keeps with it.
            identities[id] = id;
            slots[id] = id;
            velocities[id] = float4(velocity, 0.0);
        }
        """
}

extension FlockRenderer {
    /// Starts the flock over as `seed` draws it; a later `rebuild` starts it the same way. For
    /// a flock no one has seen yet.
    func start(seed: UInt32) throws {
        startSeed = seed
        try seedFlock()
    }

    func seedFlock() throws {
        guard let commands = queue.makeCommandBuffer(),
            let encoder = commands.makeComputeCommandEncoder()
        else { throw VisualizerError(description: "The GPU couldn't seed the particles.") }
        var count = UInt32(capacity)
        let clumps = startSeed.map(FlockStart.clumps) ?? []
        var drawn = UInt32(clumps.count)
        encoder.setComputePipelineState(seedPipeline)
        encoder.setBuffer(positions, offset: 0, index: 0)
        encoder.setBuffer(velocities, offset: 0, index: 1)
        encoder.setBytes(&count, length: MemoryLayout<UInt32>.size, index: 2)
        encoder.setBuffer(previous, offset: 0, index: 3)
        encoder.setBuffer(lights, offset: 0, index: 4)
        // Metal wants bytes even where the kernel reads none.
        let bound = clumps.isEmpty ? [FlockStart.Clump.none] : clumps
        bound.withUnsafeBytes { encoder.setBytes($0.baseAddress!, length: $0.count, index: 5) }
        encoder.setBytes(&drawn, length: MemoryLayout<UInt32>.size, index: 6)
        encoder.setBuffer(slots, offset: 0, index: ParticleSort.slotsIndex)
        encoder.setBuffer(identities, offset: 0, index: ParticleSort.identitiesIndex)
        dispatch(encoder, seedPipeline)
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        try Self.check(commands.status, commands.error, doing: "seed the particles")
    }
}

extension FlockStart.Clump {
    static let none = Self(
        center: .zero, long: .zero, across: .zero, thin: .zero, bend: .zero, spin: .zero)
}
