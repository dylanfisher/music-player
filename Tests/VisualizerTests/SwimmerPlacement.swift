import simd

@testable import Choreography

/// Where the swimmers sit against the body (ADR 0440), from the particles read back at a still
/// and the camera's matrix: in the flock's space, how much of the body's density a swimmer
/// finds where it is against what a body particle finds; and on the screen, whether it lies in
/// front of the body, among it or behind it where the body covers the frame, or off the body.
/// The owner's question, 2026-12-17: whether the swimmers "sit separate" behind the body.
enum SwimmerPlacement {
    /// The side of the cubes the body's density is counted in, in world units.
    static let side: Float = 0.05
    /// The screen's bins across and down.
    static let columns = 48
    static let rows = 27
    /// A bin is the body's on the screen when it holds this share of the mean body bin's count.
    static let covered: Float = 0.2

    struct Measure {
        /// The body's density at the swimmers over its density at its own particles: 1 mixed
        /// through it evenly, 0 none inside it.
        var mingle: Float = 0
        /// The share of the swimmers in the body's denser half, by its particles' own median.
        var inside: Float = 0
        /// The swimmers' mean distance from the body's centre over the body's own.
        var radius: Float = 0
        /// On the screen: the share of the swimmers off the body, and of the rest the shares
        /// in front of its nearest quarter, among its middle half and behind its farthest
        /// quarter, by depth in their bin.
        var offBody: Float = 0
        var front: Float = 0
        var among: Float = 0
        var behind: Float = 0
        /// The density grid's density the swimmers' step read, over the body's settling
        /// density: the swimmers' tenth, median and ninetieth percentiles, and the body's median.
        var crowd = SIMD4<Float>.zero
        /// The speed of the mean velocity of a swimmer's cube over its top speed: the median
        /// and ninetieth percentile where the body holds most of the cube, then where the
        /// swimmers do.
        var speeds = SIMD4<Float>.zero

        var line: String {
            String(
                format: "mingle %.3f, inside %.3f, radius %.3f, off the body %.3f, "
                    + "in front %.3f, among %.3f, behind %.3f, crowd %.3f %.3f %.3f body %.3f, "
                    + "speeds %.2f %.2f swimmers' %.2f %.2f",
                mingle, inside, radius, offBody, front, among, behind, crowd.x, crowd.y, crowd.z,
                crowd.w, speeds.x, speeds.y, speeds.z, speeds.w)
        }
    }

    /// `velocities` carry the density each particle's step read in w; `settle` is the body's
    /// settling density.
    static func measure(
        positions: [SIMD4<Float>], velocities: [SIMD4<Float>], share: Float, settle: Float,
        top: Float, viewProjection: simd_float4x4
    ) -> Measure {
        let half = FlockSpace.gridHalfWidth
        let n = Int((2 * half / side).rounded(.up))
        func cube(_ p: SIMD4<Float>) -> Int? {
            let x = Int(((p.x + half) / side).rounded(.down))
            let y = Int(((p.y + half) / side).rounded(.down))
            let z = Int(((p.z + half) / side).rounded(.down))
            guard x >= 0, y >= 0, z >= 0, x < n, y < n, z < n else { return nil }
            return (z * n + y) * n + x
        }
        let swims = positions.indices.map { Swimmers.released(UInt32($0), share: share) }
        var counts = [Int32](repeating: 0, count: n * n * n)
        var centre = SIMD3<Double>.zero
        var bodies = 0
        for index in positions.indices where !swims[index] {
            let p = positions[index]
            centre += SIMD3(Double(p.x), Double(p.y), Double(p.z))
            bodies += 1
            if let c = cube(p) { counts[c] += 1 }
        }
        guard bodies > 0, bodies < positions.count else { return Measure() }
        let middle = SIMD3<Float>(centre / Double(bodies))
        func found(_ p: SIMD4<Float>) -> Int32 { cube(p).map { counts[$0] } ?? 0 }
        var bodyFound: [Int32] = []
        bodyFound.reserveCapacity(bodies)
        var bodyRadius = 0.0
        var swimRadius = 0.0
        var swimFound = 0.0
        var swimmers = 0
        for index in positions.indices {
            let p = positions[index]
            let r = Double(simd_length(SIMD3(p.x, p.y, p.z) - middle))
            if swims[index] {
                swimFound += Double(found(p))
                swimRadius += r
                swimmers += 1
            } else {
                bodyFound.append(found(p))
                bodyRadius += r
            }
        }
        let bodyMean = bodyFound.reduce(0.0) { $0 + Double($1) } / Double(bodies)
        let median = bodyFound.sorted()[bodies / 2]
        var inside = 0
        for index in positions.indices where swims[index] && found(positions[index]) >= median {
            inside += 1
        }
        // The screen: each bin's body depths, then each swimmer against its bin's quartiles.
        func bin(_ p: SIMD4<Float>) -> (Int, Float)? {
            let clip = viewProjection * SIMD4(p.x, p.y, p.z, 1)
            guard clip.w > 1e-4 else { return nil }
            let x = Int(((clip.x / clip.w + 1) / 2 * Float(columns)).rounded(.down))
            let y = Int(((clip.y / clip.w + 1) / 2 * Float(rows)).rounded(.down))
            guard x >= 0, y >= 0, x < columns, y < rows else { return nil }
            return (y * columns + x, clip.w)
        }
        var depths = [[Float]](repeating: [], count: columns * rows)
        for index in positions.indices where !swims[index] {
            if let (b, depth) = bin(positions[index]) { depths[b].append(depth) }
        }
        let filled = depths.filter { !$0.isEmpty }
        let meanBin = Float(filled.reduce(0) { $0 + $1.count }) / Float(max(filled.count, 1))
        var quartiles = [(Float, Float)?](repeating: nil, count: columns * rows)
        for b in depths.indices where Float(depths[b].count) >= covered * meanBin {
            let sorted = depths[b].sorted()
            quartiles[b] = (sorted[sorted.count / 4], sorted[sorted.count * 3 / 4])
        }
        var off = 0
        var front = 0
        var among = 0
        var behind = 0
        for index in positions.indices where swims[index] {
            guard let (b, depth) = bin(positions[index]), let (near, far) = quartiles[b] else {
                off += 1
                continue
            }
            if depth < near {
                front += 1
            } else if depth > far {
                behind += 1
            } else {
                among += 1
            }
        }
        let onBody = Float(max(front + among + behind, 1))
        var swimCrowd: [Float] = []
        var bodyCrowd: [Float] = []
        for index in velocities.indices {
            let crowd = velocities[index].w / max(settle, 1e-6)
            if swims[index] { swimCrowd.append(crowd) } else { bodyCrowd.append(crowd) }
        }
        swimCrowd.sort()
        bodyCrowd.sort()
        func at(_ sorted: [Float], _ q: Int) -> Float {
            sorted.isEmpty ? 0 : sorted[sorted.count * q / 100]
        }
        var flow = [SIMD4<Float>](repeating: .zero, count: n * n * n)
        var held = [Int32](repeating: 0, count: n * n * n)
        for index in positions.indices {
            guard let c = cube(positions[index]) else { continue }
            let v = velocities[index]
            flow[c] += SIMD4(v.x, v.y, v.z, 1)
            if !swims[index] { held[c] += 1 }
        }
        var bodyCubes: [Float] = []
        var swimCubes: [Float] = []
        for index in positions.indices where swims[index] {
            guard let c = cube(positions[index]) else { continue }
            let sum = flow[c]
            let speed = simd_length(SIMD3(sum.x, sum.y, sum.z)) / sum.w / max(top, 1e-6)
            let bodyShare = Float(held[c]) / sum.w
            if bodyShare > 0.6 {
                bodyCubes.append(speed)
            } else if bodyShare < 0.2 {
                swimCubes.append(speed)
            }
        }
        bodyCubes.sort()
        swimCubes.sort()
        return Measure(
            mingle: Float(swimFound / Double(swimmers) / max(bodyMean, 1e-9)),
            inside: Float(inside) / Float(swimmers),
            radius: Float(swimRadius / Double(swimmers) / max(bodyRadius / Double(bodies), 1e-9)),
            offBody: Float(off) / Float(swimmers), front: Float(front) / onBody,
            among: Float(among) / onBody, behind: Float(behind) / onBody,
            crowd: SIMD4(
                at(swimCrowd, 10), at(swimCrowd, 50), at(swimCrowd, 90), at(bodyCrowd, 50)),
            speeds: SIMD4(
                at(bodyCubes, 50), at(bodyCubes, 90), at(swimCubes, 50), at(swimCubes, 90)))
    }
}
