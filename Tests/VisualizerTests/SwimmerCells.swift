import simd

@testable import Choreography

/// The head-and-tail cells in a flock, counted from its particles' places and velocities
/// (ADR 0433), so a render can say whether the swimmers formed. The flock's space is cut into
/// cubes of `side`; a structure is a run of touching cubes each holding over `dense` times the
/// mean of the cubes the flock fills, with `fewest` particles or more and under `most` of the
/// flock, so the body itself is never one. A structure is a cell when it swims as one, is long
/// along its own heading and has its head in front: its particles' velocities agree
/// (`coherence`), its length along the heading is `elongation` times its width or more, and its
/// densest cube lies ahead of its middle by a fifth of its length (`headAhead`), the tail
/// trailing behind.
enum SwimmerCells {
    static let side: Float = 0.02
    static let dense: Float = 2
    static let fewest = 30
    static let most: Float = 0.002
    static let coherence: Float = 0.7
    static let elongation: Float = 2.5
    static let headAhead: Float = 0.2

    struct Measure {
        /// Structures, and those that are cells.
        var structures = 0
        var cells = 0
        /// The cells' median particles, length and speed, in world units.
        var medianParticles = 0
        var medianLength: Float = 0
        var medianSpeed: Float = 0
        /// The share of the particles measured that are in a cell.
        var inCells: Float = 0

        var line: String {
            String(
                format: "structures %d, cells %d, in cells %.4f, cell median %d particles, "
                    + "length %.3f, speed %.3f", structures, cells, inCells, medianParticles,
                medianLength, medianSpeed)
        }
    }

    /// The measure of the particles at `positions` with `velocities`, those `counted` picks
    /// (by index; all when nil).
    static func measure(
        positions: [SIMD4<Float>], velocities: [SIMD4<Float>], counted: ((Int) -> Bool)? = nil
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
        let indices = positions.indices.filter { counted?($0) ?? true }
        var counts = [Int32](repeating: 0, count: n * n * n)
        var cubes = [Int](repeating: -1, count: positions.count)
        for index in indices {
            guard let c = cube(positions[index]) else { continue }
            cubes[index] = c
            counts[c] += 1
        }
        let occupied = counts.reduce(0) { $0 + ($1 > 0 ? 1 : 0) }
        guard occupied > 0 else { return Measure() }
        let threshold = Int32((dense * Float(indices.count) / Float(occupied)).rounded(.up))
        // The particles of each cube, by a counting sort.
        var starts = [Int32](repeating: 0, count: n * n * n + 1)
        for c in 0..<(n * n * n) { starts[c + 1] = starts[c] + counts[c] }
        var fill = starts
        var members = [Int32](repeating: 0, count: Int(starts[n * n * n]))
        for index in indices where cubes[index] >= 0 {
            let c = cubes[index]
            members[Int(fill[c])] = Int32(index)
            fill[c] += 1
        }
        var seen = [Bool](repeating: false, count: n * n * n)
        var measure = Measure()
        var particles: [Int] = []
        var lengths: [Float] = []
        var speeds: [Float] = []
        var inCells = 0
        let largest = Int(most * Float(indices.count))
        for start in 0..<(n * n * n) where !seen[start] && counts[start] >= threshold {
            var stack = [start]
            var run: [Int] = []
            seen[start] = true
            while let c = stack.popLast() {
                run.append(c)
                let x = c % n
                let y = (c / n) % n
                let z = c / (n * n)
                for dz in -1...1 {
                    for dy in -1...1 {
                        for dx in -1...1 {
                            let (a, b, d) = (x + dx, y + dy, z + dz)
                            guard a >= 0, b >= 0, d >= 0, a < n, b < n, d < n else { continue }
                            let other = (d * n + b) * n + a
                            if !seen[other] && counts[other] >= threshold {
                                seen[other] = true
                                stack.append(other)
                            }
                        }
                    }
                }
            }
            let total = run.reduce(0) { $0 + Int(counts[$1]) }
            guard total >= fewest, total < largest else { continue }
            measure.structures += 1
            var centre = SIMD3<Float>.zero
            var heading = SIMD3<Float>.zero
            var speed: Float = 0
            var densest = run[0]
            for c in run {
                if counts[c] > counts[densest] { densest = c }
                for k in Int(starts[c])..<Int(starts[c + 1]) {
                    let i = Int(members[k])
                    centre += SIMD3(positions[i].x, positions[i].y, positions[i].z)
                    let v = SIMD3(velocities[i].x, velocities[i].y, velocities[i].z)
                    heading += v
                    speed += simd_length(v)
                }
            }
            centre /= Float(total)
            speed /= Float(total)
            guard simd_length(heading) / Float(total) > coherence * speed, speed > 0 else {
                continue
            }
            let way = simd_normalize(heading)
            var along: [Float] = []
            var across: [Float] = []
            for c in run {
                for k in Int(starts[c])..<Int(starts[c + 1]) {
                    let i = Int(members[k])
                    let offset = SIMD3(positions[i].x, positions[i].y, positions[i].z) - centre
                    let s = simd_dot(offset, way)
                    along.append(s)
                    across.append(simd_length(offset - s * way))
                }
            }
            along.sort()
            across.sort()
            let length = along[along.count * 95 / 100] - along[along.count * 5 / 100]
            let width = max(2 * across[across.count / 2], side)
            let dx = densest % n
            let dy = (densest / n) % n
            let dz = densest / (n * n)
            let head =
                (SIMD3(Float(dx), Float(dy), Float(dz)) + 0.5) * side - half
            guard length >= elongation * width,
                simd_dot(head - centre, way) >= headAhead * length
            else { continue }
            measure.cells += 1
            inCells += total
            particles.append(total)
            lengths.append(length)
            speeds.append(speed)
        }
        func median<T: Comparable>(_ values: [T], _ empty: T) -> T {
            values.isEmpty ? empty : values.sorted()[values.count / 2]
        }
        measure.medianParticles = median(particles, 0)
        measure.medianLength = median(lengths, 0)
        measure.medianSpeed = median(speeds, 0)
        measure.inCells = Float(inCells) / Float(max(indices.count, 1))
        return measure
    }
}
