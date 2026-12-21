import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// Rift punches (ADR 0499) on this Mac's GPU: with the lever at 1 a piano note opens a rift
/// whose emptied region lies away from the body's centre and is longer one way than another,
/// not a round hole. Two renderers run alike, the director on over a held piano, the second
/// with every rift's push zeroed before the pass, so both drop the piano's pushes from the
/// steer and differ only by the pass. At 0 no rift runs and the steer keeps the piano's pushes
/// (`LeverZeroPassesTests`).
@Suite(.serialized, .largeStack)
struct RiftPunchWiringTests {
    static let dt: Float = 1.0 / 60
    static let particles = 32768
    /// The frame the note is struck, after the glints have come in, and the frames after it
    /// the hole is read at.
    static let strike = 240
    static let after = 18
    /// The grid's cells along each side of the box the body is binned in.
    static let cells = 20

    static func features(_ frame: Int) -> LiveFeatures {
        var made = LiveFeatures(
            bands: SIMD16(repeating: 0.2), level: 0.4, onsets: .zero, isTapped: true,
            notes: .zero, piano: 0.9)
        if frame >= strike {
            made.notes = SIMD8(64, 0.9 * exp(-Float(frame - strike) * dt / 2), 0, 0, 0, 0, 0, 0)
        }
        return made
    }

    /// Each cell's count of particles, the box `reach` round `centre` on each side.
    static func counts(_ made: FlockRenderer, centre: SIMD3<Float>, reach: Float) throws -> [Int] {
        var counts = [Int](repeating: 0, count: cells * cells * cells)
        for p in try made.readPositions() {
            let cell = (SIMD3(p.x, p.y, p.z) - centre + reach) / (2 * reach) * Float(cells)
            let index = SIMD3<Int>(Int(floor(cell.x)), Int(floor(cell.y)), Int(floor(cell.z)))
            guard index.min() >= 0, index.max() < cells else { continue }
            counts[(index.z * cells + index.y) * cells + index.x] += 1
        }
        return counts
    }

    /// The largest of a symmetric 3×3 matrix's eigenvalues, by power iteration.
    static func largest(_ m: simd_double3x3) -> Double {
        var v = simd_normalize(SIMD3<Double>(1, 0.7, 0.4))
        for _ in 0..<200 { v = simd_normalize(m * v + 1e-12) }
        return simd_dot(v, m * v)
    }

    /// A note's rift empties a region whose middle lies off the body's centre and whose
    /// spread along its longest way is clearly more than along its shortest.
    @Test func aRiftEmptiesARegionOffCentreThatIsNotRound() throws {
        func renderer(rifts: Bool) throws -> FlockRenderer {
            let made = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: Self.particles)
            made.tuning.silenceSwarm()
            made.tuning.holdNewLevers()
            made.tuning[.riftPunch] = 1
            made.tuning[.pianoAnswers] = 0
            made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .sphere)!)
            if !rifts {
                made.steerUniforms = {
                    $0.rifts.0.w = 0
                    $0.rifts.4.w = 0
                    $0.rifts.8.w = 0
                    $0.rifts.12.w = 0
                }
            }
            made.follow(track: VisualizedTrack(title: "piano", artist: nil, genre: nil), seed: 1)
            return made
        }
        let (on, off) = (try renderer(rifts: true), try renderer(rifts: false))
        var opened = false
        for index in 0...(Self.strike + Self.after) {
            for made in [on, off] {
                let commands = try #require(made.makeCommandBuffer())
                made.encodeStep(features: Self.features(index), dt: Self.dt, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
            if let step = on.lastStep, RiftPunchShaders.runs(step) { opened = true }
        }
        #expect(opened)
        let step = try #require(on.lastStep)
        let centre = SIMD3(step.thrown.x, step.thrown.y, step.thrown.z)
        let reach = 1.5 * step.reach.x
        let (kept, whole) = (
            try Self.counts(on, centre: centre, reach: reach),
            try Self.counts(off, centre: centre, reach: reach)
        )
        var (weight, sum) = (0.0, SIMD3<Double>.zero)
        var points: [(SIMD3<Double>, Double)] = []
        for index in kept.indices {
            let emptied = Double(max(whole[index] - kept[index], 0))
            guard emptied > 0 else { continue }
            let cell = SIMD3<Double>(
                Double(index % Self.cells), Double(index / Self.cells % Self.cells),
                Double(index / (Self.cells * Self.cells)))
            let place = (cell + 0.5) / Double(Self.cells) * 2 * Double(reach) - Double(reach)
            points.append((place, emptied))
            weight += emptied
            sum += emptied * place
        }
        #expect(weight > 50)
        let middle = sum / max(weight, 1)
        var spread = simd_double3x3(0)
        for (place, emptied) in points {
            let d = place - middle
            spread += emptied / weight * simd_double3x3(columns: (d * d.x, d * d.y, d * d.z))
        }
        let most = Self.largest(spread)
        let least = most - Self.largest(most * matrix_identity_double3x3 - spread)
        let ratio = (most / max(least, 1e-9)).squareRoot()
        print(
            "rift: emptied \(weight) particles, middle \(simd_length(middle)) from the centre "
                + "of reach \(step.reach.x), spread \(most.squareRoot()) by \(least.squareRoot()),"
                + " ratio \(ratio)")
        #expect(simd_length(middle) > 0.25 * Double(step.reach.x))
        #expect(ratio > 1.5)
    }
}
