import Foundation
import Metal
import Testing
import simd

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The flash's chain (ADR 0460) on the `flashField` kernel alone, over a density the test
/// fills: a lit cell passes the flash to each of its 26 neighbors by a seeded chance, so the
/// lit set wanders and branches where an even spread on six ways would fill an octahedron.
@Suite(.largeStack) struct FlashChainTests {
    static let cells = SwarmHarness.cells
    /// Frames from the seed to mid-travel at 60 a second: the old spread's front is 16 cells
    /// out, well inside the grid.
    static let midTravel = 22

    /// The cells' states after `steps` frames at 60 a second over `density`, a flash of size 1
    /// and seed `seed` started at the grid's centre, and the seed's cell; x is the flash a
    /// cell was reached by, 0 for none. With `note`, a note of the same seed starts from the same
    /// place at that step. `light` is what the particles' pass samples.
    static func chain(
        _ harness: SwarmHarness, seed: Float, steps: Int = midTravel,
        density: (Int, Int, Int) -> Float, noteAt note: Int? = nil,
        timed: ((Double) -> Void)? = nil
    ) throws -> (
        state: (Int, Int, Int) -> SIMD4<Float>, light: (Int, Int, Int) -> SIMD4<Float>,
        seed: SIMD3<Int>
    ) {
        let atlas = try harness.atlas()
        harness.fill(atlas) { SIMD4(0, 0, 0, density($0, $1, $2)) }
        var states = [try harness.atlas(), try harness.atlas()]
        let lit = try harness.grid()
        let densest = try harness.buffer([UInt32(0)])
        let near = try harness.buffer(
            [UInt32](repeating: 0, count: FlashField.nearLength / MemoryLayout<UInt32>.stride))
        let pipeline = try harness.device.makeComputePipelineState(
            function: FlockRenderer.function("flashField", in: harness.library))
        var uniforms = harness.uniforms()
        uniforms.hits.w = 1
        let slots = FlashField.stateIndices
        for step in 0..<steps {
            let isNote = note.map { step >= $0 } ?? false
            let stage = isNote ? step - note! : step
            let lighting = -1 - seed - (isNote ? FlashField.noteSeeds : 0)
            let seeding: Float =
                stage == 0 ? FlashField.reach * FlockSpace.sphereRadius : stage == 1 ? lighting : 0
            if stage == 0 { densest.contents().storeBytes(of: 0, as: UInt32.self) }
            uniforms.flash = SIMD4(1, FlashField.cellsPerSecond, seeding, 1)
            uniforms.flashOrigin = SIMD4(0, 0, 0, (step == 0 ? 1 : 0) + (isNote ? 2 : 0))
            let commands = try #require(harness.queue.makeCommandBuffer())
            let encoder = try #require(commands.makeComputeCommandEncoder())
            encoder.setComputePipelineState(pipeline)
            encoder.setTexture(atlas, index: slots.atlas)
            encoder.setTexture(states[0], index: slots.before)
            encoder.setTexture(states[1], index: slots.after)
            encoder.setTexture(lit, index: slots.grid)
            encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
            encoder.setBuffer(densest, offset: 0, index: FlashField.densestIndex)
            encoder.setBuffer(near, offset: 0, index: FlashField.nearIndex)
            var count = UInt32(step + 2)
            encoder.setBytes(&count, length: 4, index: FlashField.stepIndex)
            encoder.dispatchThreads(
                MTLSize(width: atlas.width, height: atlas.height, depth: 1),
                threadsPerThreadgroup: MTLSize(width: 16, height: 16, depth: 1))
            encoder.endEncoding()
            commands.commit()
            commands.waitUntilCompleted()
            timed?(commands.gpuEndTime - commands.gpuStartTime)
            states.swapAt(0, 1)
        }
        let found = Int(densest.contents().load(as: UInt32.self) & 0x3FFFF)
        let place = SIMD3(found % cells, found / cells % cells, found / (cells * cells))
        return (try harness.read(states[0]), try harness.readGrid(lit), place)
    }

    /// The cells the flash reached, as offsets from the seed's cell.
    static func reached(_ state: (Int, Int, Int) -> SIMD4<Float>, from seed: SIMD3<Int>)
        -> [SIMD3<Int>]
    {
        var out: [SIMD3<Int>] = []
        for z in 0..<cells {
            for y in 0..<cells {
                for x in 0..<cells where state(x, y, z).x > 0 { out.append(SIMD3(x, y, z) &- seed) }
            }
        }
        return out
    }

    /// The share of the octahedron the lit set reaches out to, |x|+|y|+|z| up to its farthest
    /// cell's, that it fills: about 1 for an even spread on six ways, far less for a chain.
    static func octahedronFill(_ lit: [SIMD3<Int>]) -> Double {
        let reach = lit.map { abs($0.x) + abs($0.y) + abs($0.z) }.max() ?? 0
        var inside = 0
        for x in -reach...reach {
            for y in -reach...reach {
                for z in -reach...reach where abs(x) + abs(y) + abs(z) <= reach { inside += 1 }
            }
        }
        return Double(lit.count) / Double(max(inside, 1))
    }

    /// A dense, even body over the whole grid.
    static func even(_ x: Int, _ y: Int, _ z: Int) -> Float { 1 }

    /// In an even body the old spread lit a whole octahedron (fill 0.98); the chain fills
    /// about 0.01 of it and still travels well out from the seed. Fails if the light spreads
    /// evenly to its neighbors again, or the chain dies at its seed.
    @Test func aChainFillsLittleOfItsOctahedronAndStillTravels() throws {
        let harness = try SwarmHarness()
        var seconds: [Double] = []
        let run = try Self.chain(harness, seed: 7, density: Self.even) { seconds.append($0) }
        let lit = Self.reached(run.state, from: run.seed)
        let fill = Self.octahedronFill(lit)
        let far = lit.map { simd_length(SIMD3<Float>($0)) }.max() ?? 0
        let cost = seconds.dropFirst(2).reduce(0, +) / Double(max(seconds.count - 2, 1)) * 1000
        print(
            String(
                format: "flash chain: fill %.3f, %d cells, %.1f out, %.3f ms a step",
                fill, lit.count, far, cost))
        #expect(fill > 0.004 && fill < 0.2, "fill \(fill)")
        #expect(far > 8, "the chain reached \(far) cells out")
    }

    /// The same seed lights the same cells; another seed lights others. Fails if the chance
    /// ignores the flash's seed or reads anything but the seed, the cell and the step.
    @Test func eachSeedLightsItsOwnCells() throws {
        let harness = try SwarmHarness()
        func lit(_ seed: Float) throws -> Set<SIMD3<Int>> {
            let run = try Self.chain(harness, seed: seed, density: Self.even)
            return Set(Self.reached(run.state, from: run.seed))
        }
        let first = try lit(7)
        #expect(try lit(7) == first)
        let other = try lit(700)
        let shared = first.intersection(other).count
        #expect(
            Double(shared) < 0.7 * Double(first.union(other).count),
            "\(shared) of \(first.union(other).count) shared")
    }

    /// Over a body with holes, every cell an arm reaches holds particles: a tenth of the
    /// occupancy at least. The seed's patch is round whatever it covers. Fails if the chain jumps into an empty or all but empty cell.
    @Test func aChainNeverLightsAnEmptyCell() throws {
        let harness = try SwarmHarness()
        func density(_ x: Int, _ y: Int, _ z: Int) -> Float {
            let key = UInt32(x) &* 73_856_093 ^ UInt32(y) &* 19_349_663 ^ UInt32(z) &* 83_492_791
            switch key % 10 {
            case 0..<3: return 0
            case 3: return 0.05
            default: return 1
            }
        }
        let lit = try [Float(11), 12, 13, 14].flatMap { seed in
            let run = try Self.chain(harness, seed: seed, density: density)
            return Self.reached(run.state, from: .zero).filter {
                Int(run.state($0.x, $0.y, $0.z).w) & 63 > 0
            }
        }
        #expect(lit.count > 30, "\(lit.count) cells lit")
        let empty = lit.filter { density($0.x, $0.y, $0.z) < 0.1 }
        #expect(empty.isEmpty, "\(empty.count) empty cells lit")
    }

    /// The share of the ball around the lit cells' middle, out to the farthest, that they fill,
    /// and the open faces a lit cell has on average, of 6: a solid blob has few.
    static func shape(_ lit: [SIMD3<Int>]) -> (fill: Double, open: Double) {
        let places = lit.map { SIMD3<Double>($0) }
        let middle = places.reduce(.zero, +) / Double(max(lit.count, 1))
        let radius = places.map { simd_length($0 - middle) }.max() ?? 0
        let cells = Set(lit)
        let ways = [SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1)]
        let open = lit.reduce(0) { sum, cell in
            sum + ways.filter { !cells.contains(cell &+ $0) }.count
                + ways.filter { !cells.contains(cell &- $0) }.count
        }
        let ball = 4 / 3 * Double.pi * pow(radius + 0.5, 3)
        return (Double(lit.count) / ball, Double(open) / Double(max(lit.count, 1)))
    }

    /// In an even body the light the particles sample runs as branches: it fills about a tenth
    /// of its ball, with over 4 of a cell's 6 faces open, where a chain that could fill in
    /// beside itself filled 0.35 to 0.39 with 1.1 open. Fails if a cell between two lit ones
    /// catches again, or the light spreads past the chain's own cells and closes the gaps.
    @Test func aChainRunsAsBranchesNotAFilledBall() throws {
        let harness = try SwarmHarness()
        for seed in [Float(7), 113, 400, 911] {
            let run = try Self.chain(harness, seed: seed, density: Self.even)
            let lit = Self.reached(
                { run.light($0, $1, $2).x > 0.2 ? SIMD4(repeating: 1) : .zero }, from: run.seed)
            let shape = Self.shape(lit)
            let far = lit.map { simd_length(SIMD3<Float>($0)) }.max() ?? 0
            #expect(shape.fill < 0.2, "seed \(seed): fill \(shape.fill)")
            #expect(shape.open > 3, "seed \(seed): \(shape.open) faces open")
            #expect(far > 8, "seed \(seed): \(far) cells out")
        }
    }

    /// A note struck where a hit's chain is running starts a chain of its own and changes no
    /// cell the hit's lit in the last quarter second. Fails if a note takes such a cell or has
    /// nowhere to start beside it, or its cells count against the hit's arms.
    @Test func aNotesChainLeavesAHitsAlone() throws {
        let harness = try SwarmHarness()
        func cells(note: Int?) throws -> (hit: [SIMD3<Int>: SIMD4<Float>], notes: Int) {
            let run = try Self.chain(harness, seed: 7, density: Self.even, noteAt: note)
            var (hit, notes): ([SIMD3<Int>: SIMD4<Float>], Int) = ([:], 0)
            for cell in Self.reached(run.state, from: .zero) {
                let state = run.state(cell.x, cell.y, cell.z)
                if state.z < FlashField.noteSeeds { hit[cell] = state } else { notes += 1 }
            }
            return (hit, notes)
        }
        let (alone, both) = (try cells(note: nil), try cells(note: 6))
        #expect(alone.notes == 0 && both.notes > 30, "\(both.notes) cells of the note's")
        let bright = alone.hit.filter { $0.value.y < 0.25 }
        let kept = bright.filter { both.hit[$0.key] == $0.value }.count
        print("a note beside a hit: \(both.notes) cells, \(kept) of \(bright.count) kept")
        #expect(bright.count > 80 && kept == bright.count)
    }

    /// Opt-in, `VISUALIZER_FLASH_STILLS=<folder>`: the flash's light mid-travel over a ball
    /// of uneven density, summed along z, in `<folder>/flash-<VISUALIZER_FLASH_NAME>.png`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_FLASH_STILLS"] != nil))
    func drawTheFlashMidTravel() throws {
        let environment = ProcessInfo.processInfo.environment
        let folder = URL(fileURLWithPath: try #require(environment["VISUALIZER_FLASH_STILLS"]))
        let harness = try SwarmHarness()
        func density(_ x: Int, _ y: Int, _ z: Int) -> Float {
            let offset = SIMD3<Float>(Float(x), Float(y), Float(z)) - Float(Self.cells) / 2
            let key = UInt32(x) &* 73_856_093 ^ UInt32(y) &* 19_349_663 ^ UInt32(z) &* 83_492_791
            let grain = Float(key % 1000) / 1000
            return simd_length(offset) < 26 ? 0.4 + 1.2 * grain : 0
        }
        let run = try Self.chain(harness, seed: 7, steps: 14, density: density)
        let scale = 8
        let side = Self.cells * scale
        var pixels = [Float](repeating: 0, count: side * side * 4)
        for y in 0..<Self.cells {
            for x in 0..<Self.cells {
                var light = SIMD2<Float>.zero
                var body: Float = 0
                for z in 0..<Self.cells {
                    let here = run.light(x, y, z)
                    light += SIMD2(here.x, here.y)
                    body += density(x, y, z)
                }
                // White at the seed, toward one hue along the chain.
                let level = min(light.x / 4, 1)
                let hue = light.y / max(light.x, 1e-4)
                let color = simd_mix(SIMD3(1, 1, 1), SIMD3(0.1, 0.3, 1), SIMD3(repeating: hue))
                let rgb = SIMD3<Float>(repeating: 0.002 * body) + level * color
                for dy in 0..<scale {
                    for dx in 0..<scale {
                        let at = ((y * scale + dy) * side + x * scale + dx) * 4
                        pixels.replaceSubrange(at..<at + 4, with: [rgb.x, rgb.y, rgb.z, 1])
                    }
                }
            }
        }
        let name = environment["VISUALIZER_FLASH_NAME"] ?? "chain"
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try StillImage.writePNG(
            try StillImage.image(pixels, width: side, height: side),
            to: folder.appendingPathComponent("flash-\(name).png"))
    }
}
