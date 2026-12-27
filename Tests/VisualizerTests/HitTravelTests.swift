import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The kick that travels through the body (ADR 0445): its two slots, its fronts on the grid on
/// this Mac's GPU, and from the director's kick wave to the steer pass.
@Suite(.largeStack) struct HitTravelTests {
    static let step: Float = 1.0 / 60
    static let frame = HitTravel.Frame(share: 1, speed: 4, way: SIMD3(1, 0, 0))

    /// Two throws run at once in the two slots and a third waits for one to end; each runs the
    /// throw and the longest wait; the latest's number and the slots' lanes; a slot's front is
    /// seeded once; nothing starts at Hits Travel 0, and a step of 0 gives no lanes. Fails if
    /// a start replaces a running slot, the run ends before its longest wait, or `seeds` gives
    /// a slot again. Each wave is paired with its slot by its centre (mutation: `waveSlots`
    /// pairing by order).
    @Test func twoThrowsRunAndEachEndsAfterItsLongestWait() {
        var tuning = TuningValues()
        tuning[.kickThrow] = 1
        let camera = FlockCamera(azimuth: 0, elevation: 0, distance: 3)
        var travel = KickTravel()
        travel.start(size: 1, lever: 1, frame: .none, camera: camera, wave: nil)
        #expect(!travel.running)
        travel.start(size: 0.5, lever: 1, frame: Self.frame, camera: camera, wave: SIMD3(0.1, 0, 0))
        travel.start(size: 1, lever: 1, frame: Self.frame, camera: camera, wave: SIMD3(0, 0.2, 0))
        travel.start(size: 1, lever: 1, frame: Self.frame, camera: camera, wave: SIMD3(0, 0, 0.3))
        #expect(travel.count == 2)
        #expect(travel.runs.map { $0?.size } == [1, 0.5])
        let seeds = travel.seeds()
        #expect(seeds.allSatisfy { $0 != nil })
        // `Self.frame` enters at the core: each aims at its wave's centre.
        #expect(seeds[1] == SIMD3(0.1, 0, 0) && seeds[0] == SIMD3(0, 0.2, 0))
        // Each wave is carried by the slot it started with, by its centre; one started with
        // none is not.
        let waves: FlockUniforms.KickWaves = (
            SIMD4(0, 0.2, 0, 0.1), SIMD4(0.1, 0.4, 0.5, 2), SIMD4(0, 0, 0.3, 0.3),
            SIMD4(0.1, 0.4, 0.5, 2), SIMD4(0.1, 0, 0, 0.5), SIMD4(0.1, 0.4, 0.5, 2), .zero, .zero
        )
        #expect(travel.waveSlots(waves) == SIMD4(0, -1, 1, -1))
        #expect(travel.seeds().allSatisfy { $0 == nil })
        let lanes = travel.uniform(dt: Self.step, tuning: tuning)
        let most = KickTravel.lift * KickThrow.speed * FlockSpace.sphereRadius
        #expect(lanes.travel == SIMD4(1, 4, 2, KickTravel.light))
        #expect(lanes.runs == SIMD4(Self.step, most, Self.step, 0.5 * most))
        #expect(travel.uniform(dt: 0, tuning: tuning) == (.zero, .zero))
        let seconds = KickThrow.seconds + KickTravel.reach / 4
        travel.advance(dt: seconds - 0.01)
        #expect(travel.running)
        travel.advance(dt: 0.02)
        #expect(!travel.running)
        travel.start(size: 1, lever: 1, frame: Self.frame, camera: camera, wave: nil)
        #expect(travel.count == 3 && travel.runs[1] != nil && travel.runs[0] == nil)
    }

    /// The fronts on a ring of occupied cells round an empty hole, its quarter at -x, -y twice
    /// as dense, entered on the ring's +x side: the entry is 0; the far side is reached round
    /// the ring, further than across the hole and nearer than across it at the empty cells'
    /// cost; a quarter of the way round is about a quarter of the ring's length away; three
    /// eighths round through the dense quarter is nearer than three eighths round the other
    /// way; and the second slot is untouched. Fails if an
    /// empty cell costs no more than an occupied one (the front crosses the hole), the cost
    /// ignores the density, or the entry is not the occupied cell nearest the aim.
    @Test func aFrontGoesRoundAHole() throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1024)
        let first = try #require(made.makeCommandBuffer())
        made.encodeStep(features: Self.features(0), dt: Self.step, on: first)
        first.commit()
        first.waitUntilCompleted()
        var uniforms = try #require(made.lastStep)
        uniforms.gridShift = .zero
        uniforms.thrown = SIMD4(0, 0, 0, 1)
        uniforms.hits.w = 0.5
        uniforms.steer.z = 1
        let cells = FlockRenderer.gridCells
        let columns = FlockRenderer.atlasColumns
        let half = FlockSpace.gridHalfWidth
        func center(_ index: Int) -> Float { ((Float(index) + 0.5) / Float(cells) * 2 - 1) * half }
        // A ring of radius 0.6 and tube 0.15 in the z = 0 plane.
        let ring: Float = 0.6
        let tube: Float = 0.15
        var pixels = [Float](repeating: 0, count: cells * columns * cells * columns * 4)
        for z in 0..<cells {
            for y in 0..<cells {
                for x in 0..<cells {
                    let p = SIMD3(center(x), center(y), center(z))
                    let off = SIMD2(simd_length(SIMD2(p.x, p.y)) - ring, p.z)
                    guard simd_length(off) < tube else { continue }
                    let pixel = SIMD2(z % columns * cells + x, z / columns * cells + y)
                    // The ring's quarter at -x, -y twice as dense, which the front crosses faster.
                    let dense: Float = p.x < 0 && p.y < 0 ? 2 : 1
                    pixels[(pixel.y * cells * columns + pixel.x) * 4 + 3] = dense
                }
            }
        }
        let side = cells * columns
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: side, height: side, mipmapped: false)
        descriptor.usage = .shaderRead
        let atlas = try #require(made.device.makeTexture(descriptor: descriptor))
        atlas.replace(
            region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: pixels,
            bytesPerRow: side * 16)
        let fronts = made.swarmGrid.fronts
        let commands = try #require(made.makeCommandBuffer())
        #expect(
            fronts.encode(
                on: commands, uniforms: &uniforms, atlas: atlas,
                seeds: [SIMD3(KickTravel.outside, 0, 0), nil],
                passes: HitFronts.mostPasses))
        for _ in 0..<12 {
            _ = fronts.encode(
                on: commands, uniforms: &uniforms, atlas: atlas, seeds: [nil, nil],
                passes: HitFronts.mostPasses)
        }
        let field = try #require(fronts.field)
        let bytes = cells * cells * cells * 8
        let buffer = try #require(
            made.device.makeBuffer(length: bytes, options: .storageModeShared)
        )
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: field, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: cells, height: cells, depth: cells), to: buffer,
            destinationOffset: 0, destinationBytesPerRow: cells * 8,
            destinationBytesPerImage: cells * cells * 8)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let halves = buffer.contents().bindMemory(to: UInt16.self, capacity: bytes / 2)
        // The field at the cell nearest `p`, slot `slot`.
        func reached(_ p: SIMD3<Float>, slot: Int = 0) -> Float {
            let unit: SIMD3<Float> = p / half * 0.5 + 0.5
            let cell = (unit * Float(cells) - 0.5).rounded(.toNearestOrAwayFromZero)
            let (x, y, z) = (Int(cell.x), Int(cell.y), Int(cell.z))
            return Self.float(halves[((z * cells + y) * cells + x) * 4 + slot])
        }
        let entry = reached(SIMD3(ring + 0.1, 0, 0))
        let quarter = reached(SIMD3(0, ring, 0))
        let diagonal = ring / Float(2).squareRoot()
        let thin = reached(SIMD3(-diagonal, diagonal, 0))
        let dense = reached(SIMD3(-diagonal, -diagonal, 0))
        let far = reached(SIMD3(-ring, 0, 0))
        let across = 2 * ring
        let report =
            "entry \(entry), quarter \(quarter), thin \(thin), dense \(dense), far \(far), "
            + "slot 1 \(reached(.zero, slot: 1))"
        #expect(entry < 0.1, "\(report)")
        #expect(far > 1.1 * across && far < HitFronts.emptyCost * across, "\(report)")
        #expect(abs(quarter / (Float.pi / 2 * ring) - 1) < 0.25, "\(report)")
        #expect(dense < 0.9 * thin, "\(report)")
        #expect(reached(.zero, slot: 1) == KickTravel.reach, "\(report)")
    }

    /// A half float's value from its bits.
    static func float(_ bits: UInt16) -> Float {
        let sign: Float = bits & 0x8000 != 0 ? -1 : 1
        let exponent = Int(bits >> 10 & 0x1F)
        let fraction = Float(bits & 0x3FF) / 1024
        if exponent == 0 { return sign * fraction * pow(2, -14) }
        return sign * (1 + fraction) * pow(2, Float(exponent - 15))
    }

    /// The generated beat of heard kicks (`KickThrowTests`).
    static func features(_ frame: Int) -> LiveFeatures {
        let quietFrames = 180
        let beatFrames = 30
        guard frame >= quietFrames else {
            return LiveFeatures(
                bands: SIMD16(repeating: 0.05), level: 0.05, onsets: .zero, isTapped: true)
        }
        let low = Float(exp(-Double(frame % beatFrames) * Double(Self.step) / 0.15))
        var bands = SIMD16<Float>(repeating: 0.5)
        for band in 0..<5 { bands[band] = 0.6 + 0.3 * low }
        var made = LiveFeatures(bands: bands, level: 0.8, onsets: SIMD3(low, 0, 0), isTapped: true)
        if frame % beatFrames == 0 {
            made.drums = DrumReading(
                kick: 0.8, snare: 0, hat: 0, kickConfidence: 0.4, snareConfidence: 0,
                hatConfidence: 0)
        }
        return made
    }

    /// From the director's kick to the steer pass, 16k particles, each run against the same
    /// run with Kick Throw 0 from the frame before the kick: with Hits Travel 1 the throw starts
    /// in the slot with the director's frame, and 100 ms after the kick the third of the
    /// particles nearest the entry have been thrown far more than the furthest third, where
    /// with Hits Travel 0 both are thrown alike; each particle goes its own way, the affine share
    /// low. Fails if the renderer doesn't start the travelling throw (mutation: the `start`
    /// call left out), or the steer pass leaves out the wait (mutation: `wait` 0).
    @Test func aKicksThrowCrossesTheBodyFromItsEntry() throws {
        // The thread's own CPU time, not the wall clock: in a full run sixteen renderers share
        // the GPU, and the wait for this one's four command buffers took 414 s on mbp2021 for
        // 3 s of work. The ceiling guards the work, not the queue.
        let began = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        do { try check() } catch { Issue.record(error) }
        let took = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - began) / 1e9
        #expect(took < 30, "took \(took) s of CPU")
    }

    private func check() throws {
        let after = 6
        func run(_ travels: Double, offFrom: Int? = nil, frames: Int? = nil) throws -> (
            first: Int?, positions: [SIMD3<Float>], lanes: SIMD4<Float>, way: SIMD3<Float>,
            thump: Float
        ) {
            let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 16384)
            made.tuning.silenceSwarm()
            made.tuning[.director] = 1
            // The throw measured across the whole body: Edge Patches (ADR 0491) would take most
            // of it back outside its patches.
            made.tuning[.edgePatches] = 0
            // And flocks past the edge (ADR 0603) would hold on to theirs.
            made.tuning[.smallFlocks] = 0
            // The kick's way in as it was drawn, not turned from a bass note's side (ADR 0542).
            made.tuning[.bassNotes] = 0
            // Nor the areas' own answer, which crosses the body in its own time (ADR 0640).
            made.tuning[.listeningAreas] = 0
            made.tuning[.hitsTravel] = travels
            made.tuning[.hitTravelSpeed] = 1
            // A bare drum loop with no hats can read as a swell (ADR 0550), which moves the body.
            (made.tuning[.swellStir], made.tuning[.wobbleRock]) = (0, 0)
            // A round body, which the throw's band and the front cross evenly. A calm free look's
            // own shape (ADR 0614) lies unevenly in the band and has thin parts the front crosses
            // slower; what its edge lets a kick do is `theEdgeLetsAKickThrough`'s.
            made.directing = { $0.body.free = FreeGrowth.Frame() }
            var first: Int?
            var lanes = SIMD4<Float>.zero
            var way = SIMD3<Float>.zero
            // The thump's strongest push after frame 600: it moves the body as one, so a
            // wholly travelling kick gives it up.
            var thump: Float = 0
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<(frames ?? 1200) {
                if frame == offFrom { made.tuning[.kickThrow] = 0 }
                made.encodeStep(features: Self.features(frame), dt: Self.step, on: commands)
                if frame > 600 { thump = max(thump, abs(made.lastStep?.kick.y ?? 0)) }
                if first == nil, frame > 600, let wave = made.direction?.kickWave, wave > 0.2 {
                    first = frame
                    lanes = made.lastStep?.kickTravel ?? .zero
                    let travel = made.kickPush.travel
                    way = travel.runs[Int(travel.count % 2)]?.aim ?? .zero
                }
                if frames == nil, let first, frame >= first + after { break }
            }
            commands.commit()
            commands.waitUntilCompleted()
            let positions = try made.readPositions().map { SIMD3($0.x, $0.y, $0.z) }
            return (first, positions, lanes, way, thump)
        }
        var shares: [Double: (near: Double, far: Double)] = [:]
        for travels in [1.0, 0] {
            let thrown = try run(travels)
            let first = try #require(thrown.first, "no kick wave over 0.2")
            let still = try run(travels, offFrom: first - 1, frames: first + after + 1)
            let moves = zip(thrown.positions, still.positions).map { $0 - $1 }
            if travels > 0 {
                #expect(thrown.lanes.x == 1 && thrown.lanes.y > 0, "lanes \(thrown.lanes)")
                #expect(thrown.thump == 0, "thump \(thrown.thump)")
                let figure = HitStills.rigidity(moves, at: still.positions)
                #expect(figure.affine < 0.2, "affine share \(figure.affine)")
            } else {
                #expect(thrown.lanes == .zero, "lanes \(thrown.lanes)")
                #expect(thrown.thump > 0, "no thump at once")
            }
            // The particles by how far they lie from the point the entry is nearest, a third
            // each end.
            let aim = thrown.way
            let order = still.positions.indices.sorted {
                simd_distance(still.positions[$0], aim) > simd_distance(still.positions[$1], aim)
            }
            let third = order.count / 3
            let floor = 0.05 * moves.map(simd_length).max()!
            func share(_ indices: ArraySlice<Int>) -> Double {
                let moved = indices.filter { simd_length(moves[$0]) > floor }.count
                return Double(moved) / Double(indices.count)
            }
            shares[travels] = (share(order.suffix(third)), share(order.prefix(third)))
        }
        let travelled = try #require(shares[1])
        let atOnce = try #require(shares[0])
        #expect(
            travelled.near > 2 * travelled.far && travelled.near > 0.2,
            "travelling: near \(travelled.near), far \(travelled.far)")
        #expect(
            atOnce.far > 0.5 * atOnce.near, "at once: near \(atOnce.near), far \(atOnce.far)")
    }
}
