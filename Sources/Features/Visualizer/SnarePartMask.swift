import Choreography

/// The part of the body the snare's throw takes (ADR 0442, `SnareParts`), as
/// `FlockUniforms.snarePart` holds it: a share, 0 to 1, of each particle's throw strength, so
/// the particles outside the part hold while those in it are thrown each its own way, as the
/// whole body's are (rule 17). The part's place is new to each snare, picked by the throw's
/// number. Its edge is soft and uneven, a smooth noise through the body, so a part follows the
/// form's own particles and never reads as a cut along a plane or a cell.
enum SnarePartMask {
    /// A side's edge: the width of its soft edge and how far the noise moves it, in the cosine
    /// of the angle from the side's axis, and the size of the noise's cells, in radii.
    static let sideEdge: Float = 0.15
    static let sideWobble: Float = 0.6
    static let sideCells: Float = 0.6
    /// How far a side's axis tilts out of the camera's plane at most, against 1 in it, so its
    /// edge shows as a curve across the body, not a line through its middle.
    static let sideTilt: Float = 0.6
    /// The pieces: the size of the noise's cells, in radii, and the width of their soft edge in
    /// the noise's units.
    static let pieceCells: Float = 0.35
    static let pieceEdge: Float = 0.04
    /// How far a panned snare turns a side's axis toward its side along the camera's right,
    /// at a lean of 1 (ADR 0444): past the random axis's length of at most about 1.7.
    static let panLean: Float = 2.5
    /// The edges' highlight: how far the noise moves a particle's way from the camera's line
    /// in or out of the lit edge, the noise's cells, the soft edge's width, the radii over
    /// which the light comes in (the body's inside, seen through its middle, is no edge), the
    /// share of the throw's speed a lit particle takes, and its light against the throw's
    /// most: the light is the whole answer, so it is brighter than a thrown particle's.
    static let edgeWobble: Float = 0.5
    static let edgeCells: Float = 0.3
    static let edgeSoftness: Float = 0.08
    static let edgeInside: ClosedRange<Float> = 0.5...0.8
    static let edgeMove: Float = 0.15
    static let edgeLight: Float = 2.5

    /// The lanes for `part`: x the kind (0 the whole, 1 a side, 2 pieces, 3 dust, 4 the
    /// edges' highlight), y the share, z the threshold that takes about that share: for a side
    /// the cosine from its axis, the share of an even spread of ways; for pieces the noise's
    /// value, from `pieceLevels`; for dust the share itself; for the edges the cosine from the
    /// camera's line, whose size is even over an even spread of ways. All 0 for the whole
    /// body, which the steer pass skips.
    static func lane(_ part: SnareParts.Part) -> SIMD4<Float> {
        let share = min(max(part.share, 0), 1)
        if part.edges { return SIMD4(4, share, share, 0) }
        switch part.kind {
        case .whole: return .zero
        case .side: return SIMD4(1, share, 1 - 2 * share, 0)
        case .pieces: return SIMD4(2, share, pieceThreshold(share), 0)
        case .dust: return SIMD4(3, share, share, 0)
        }
    }

    /// The noise's value above which `share` of it lies, from `pieceLevels`.
    static func pieceThreshold(_ share: Float) -> Float {
        let levels = pieceLevels
        let place = min(max(1 - share, 0), 1) * Float(levels.count - 1)
        let below = min(Int(place), levels.count - 2)
        let t = place - Float(below)
        return levels[below] + (levels[below + 1] - levels[below]) * t
    }

    /// The noise's quantiles at each hundredth, from 20,000 draws made as the shader makes its
    /// noise from corners it takes as even and apart: two octaves of smooth value noise, the
    /// first weighted 2 to the second's 1.
    static let pieceLevels: [Float] = {
        var random = SeededRandom(seed: 0x0441)
        func octave() -> Float {
            let corners = (0..<8).map { _ in random.next() }
            let f = (0..<3).map { _ -> Float in
                let x = random.next()
                return x * x * (3 - 2 * x)
            }
            func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
            let x00 = mix(corners[0], corners[1], f[0])
            let x10 = mix(corners[2], corners[3], f[0])
            let x01 = mix(corners[4], corners[5], f[0])
            let x11 = mix(corners[6], corners[7], f[0])
            return mix(mix(x00, x10, f[1]), mix(x01, x11, f[1]), f[2])
        }
        let draws = (0..<20_000).map { _ in (2 * octave() + octave()) / 3 }.sorted()
        return (0...100).map { draws[min($0 * (draws.count - 1) / 100, draws.count - 1)] }
    }()

    static let source = """
        // A smooth value noise through the body for the snare's part (ADR 0442), 0 to 1: two
        // octaves, picked by `seed`.
        static float partCorner(int3 c, uint seed) {
            return random01((uint(c.x) * 73856093u) ^ (uint(c.y) * 19349663u)
                            ^ (uint(c.z) * 83492791u) ^ (seed * 0x9E3779B9u));
        }

        static float partOctave(float3 x, uint seed) {
            float3 cell = floor(x);
            int3 i = int3(cell);
            float3 f = x - cell;
            float3 w = f * f * (3.0 - 2.0 * f);
            float x00 = mix(partCorner(i, seed), partCorner(i + int3(1, 0, 0), seed), w.x);
            float x10 = mix(partCorner(i + int3(0, 1, 0), seed),
                            partCorner(i + int3(1, 1, 0), seed), w.x);
            float x01 = mix(partCorner(i + int3(0, 0, 1), seed),
                            partCorner(i + int3(1, 0, 1), seed), w.x);
            float x11 = mix(partCorner(i + int3(0, 1, 1), seed),
                            partCorner(i + int3(1, 1, 1), seed), w.x);
            return mix(mix(x00, x10, w.y), mix(x01, x11, w.y), w.z);
        }

        static float partNoise(float3 x, uint seed) {
            return (2.0 * partOctave(x, seed) + partOctave(2.03 * x + 17.0, seed + 1u)) / 3.0;
        }

        // Where `p` lies against the snare's part (ADR 0442), before the part's own edge: for a
        // side the cosine from an axis from the bound's centre, mostly in the camera's plane and
        // new to each throw; for pieces a noise; for the form's lit edges the cosine from the
        // camera's line, so the particles whose way lies across it, at the form's outline, are
        // low; the side's and the edges' made uneven by a noise new to each throw. 0 for dust,
        // which is by the particle's number, and with no part.
        static float snarePlace(float3 p, constant FlockUniforms &u) {
            float kind = u.snarePart.x;
            if (kind <= 0.0 || (kind > 2.5 && kind < 3.5)) return 0.0;
            float3 q = (canvasIn(p, u) - u.thrown.xyz) / \(FlockSpace.sphereRadius);
            uint number = uint(u.snareWay.w) * 9173u;
            if (kind > 3.5) {
                float3 line = normalize(cross(u.snareWay.xyz, u.snareAxis.xyz) + 1e-6);
                return abs(dot(q, line)) / max(length(q), 0.05)
                    + \(edgeWobble) * (partNoise(q / \(edgeCells), number + 31u) - 0.5);
            }
            uint seed = number + 29u;
            if (kind > 1.5) return partNoise(q / \(pieceCells), seed);
            float3 way = normalize(u.snareWay.xyz + 1e-6);
            float3 across = normalize(u.snareAxis.xyz + 1e-6);
            float3 axis = normalize((2.0 * random01(seed) - 1.0) * way
                                    + (2.0 * random01(seed + 1u) - 1.0) * across
                                    + \(sideTilt) * (2.0 * random01(seed + 2u) - 1.0)
                                        * cross(way, across) + 1e-4);
            // Panned, the side leans toward the snare's (ADR 0444).
            if (u.stereoLight.w != 0.0) {
                axis = normalize(axis + \(panLean) * u.stereoLight.w * u.stereoSide.xyz);
            }
            return dot(q, axis) / max(length(q), 0.15)
                + \(sideWobble) * (partNoise(q / \(sideCells), seed + 5u) - 0.5);
        }

        // How much of the snare's throw, in x, and of its light, in y, particle `identity` at
        // `p` takes by the look's part in `u.snarePart` (ADR 0442): x the kind, 1 a side, 2
        // pieces, 3 dust, 4 the edges, which take a little of the throw, in the body's outer
        // shell alone; y the share; z the threshold the share sets. `place` is `snarePlace`'s.
        static float2 snarePart(float3 p, float place, uint identity,
                                constant FlockUniforms &u) {
            float kind = u.snarePart.x;
            if (kind > 2.5 && kind < 3.5) {
                return random01(identity * 0x2C1B3C6Du + uint(u.snareWay.w) * 7477u)
                    < u.snarePart.z ? 1.0 : 0.0;
            }
            bool edges = kind > 3.5;
            float soft = edges ? \(edgeSoftness) : (kind > 1.5 ? \(pieceEdge) : \(sideEdge));
            float inside = smoothstep(u.snarePart.z - soft, u.snarePart.z + soft, place);
            if (!edges) return inside;
            float r = length(canvasIn(p, u) - u.thrown.xyz) / \(FlockSpace.sphereRadius);
            return (1.0 - inside)
                * smoothstep(\(edgeInside.lowerBound), \(edgeInside.upperBound), r)
                * float2(\(edgeMove), \(edgeLight));
        }

        """
}
