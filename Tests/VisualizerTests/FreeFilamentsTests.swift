import Metal
import Testing

@testable import Choreography
@testable import Visualizer

/// Filaments in the free looks (ADR 0425): past `FlockRenderer.grainCount` particles a free
/// look's flock is pulled toward the zeros of a noise field; at the count or under, at 0, and
/// on a look all shape, the cells or the vortex, nothing changes.
@Suite(.largeStack) struct FreeFilamentsTests {
    /// A renderer of `count` with the director off, `formation` held and Filaments at `lever`,
    /// stepped and drawn a few frames; its particles, its last frame's pixels and its last
    /// uniform's `fine`.
    static func run(count: Int, lever: Double, formation: Formation = .field) throws -> (
        positions: [SIMD4<Float>], pixels: [Float], fine: SIMD4<Float>
    ) {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: count)
        renderer.tuning[.director] = 0
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        renderer.tuning[.filaments] = lever
        let target = try renderer.makeTarget(width: 160, height: 90)
        for _ in 0..<3 {
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: .untapped, dt: 1.0 / 120, headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
        return (
            try renderer.readPositions(), try renderer.pixels(of: target),
            try #require(renderer.lastStep).fine
        )
    }

    /// At the grain's count a free look steps and draws the same bit for bit at the lever's
    /// most as at 0. Mutation: the reach taken against half the count fails.
    @Test func atTheGrainsCountNothingChanges() throws {
        let count = Int(FlockRenderer.grainCount)
        let off = try Self.run(count: count, lever: 0)
        let on = try Self.run(count: count, lever: 1)
        #expect(on.fine.z == 0)
        #expect(off.positions == on.positions)
        #expect(off.pixels == on.pixels)
    }

    /// The panel's value reaches the step of a free look past the count, and none of a look a
    /// formation holds whole, nor the vortex's. Mutation: the lever not read, taken as 1,
    /// fails; the free share not read fails; the vortex's share not read fails.
    @Test func pastItsCountTheLeverReachesAFreeLooksStep() throws {
        let count = 2 * Int(FlockRenderer.grainCount)
        let off = try Self.run(count: count, lever: 0)
        let on = try Self.run(count: count, lever: 1)
        #expect(off.fine.z == 0)
        let reach = 1 - Float(0.5).squareRoot()
        #expect(abs(on.fine.z - reach) < 1e-6, "\(on.fine)")
        #expect(off.positions != on.positions)
        let sheets = try Self.run(count: count, lever: 1, formation: .sheets)
        #expect(sheets.fine.z == 0, "\(sheets.fine)")
        let vortex = try Self.run(count: count, lever: 1, formation: .vortex)
        #expect(vortex.fine.z == 0, "\(vortex.fine)")
    }

    /// Fails if a particle that a sheet pulls swings through it wider each turn instead of settling
    /// in it, at any length of turn the flock takes, in loud music (ADR 0612).
    @Test(arguments: [1.0 / 120, 1.0 / 30, HalfSteer().turn, HalfSteer.restTurn] as [Float])
    func aSheetHoldsWhatItPulls(_ turn: Float) throws {
        let device = try FlockRenderer.systemDevice()
        let library = try device.makeLibrary(
            source: FlockShaders.source + """
                kernel void probeSheet(device float2 *out [[buffer(0)]],
                                       constant float &dt [[buffer(1)]]) {
                    float place = 0.02;
                    float speed = 0.0;
                    for (float t = 0.0; t < 1.0; t += dt) {
                        float x = place * filamentScale / filamentCapture;
                        speed -= filamentPull(0.65, 2.0 * x, 2.0, speed, dt) * dt;
                        place += speed * dt;
                    }
                    out[0] = float2(place, speed);
                }
                """, options: FlockPipelines.compileOptions(accents: false))
        let pipeline = try device.makeComputePipelineState(
            function: FlockRenderer.function("probeSheet", in: library))
        let out = try #require(device.makeBuffer(length: 8, options: .storageModeShared))
        let commands = try #require(device.makeCommandQueue()?.makeCommandBuffer())
        let encoder = try #require(commands.makeComputeCommandEncoder())
        encoder.setComputePipelineState(pipeline)
        encoder.setBuffer(out, offset: 0, index: 0)
        var dt = turn
        encoder.setBytes(&dt, length: 4, index: 1)
        let one = MTLSize(width: 1, height: 1, depth: 1)
        encoder.dispatchThreadgroups(one, threadsPerThreadgroup: one)
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let end = out.contents().load(as: SIMD2<Float>.self)
        #expect(abs(end.x) < 0.001 && abs(end.y) < 0.02, "\(end)")
    }

    /// A free look's flock on busy music with distinct bands after `seconds` and again 5 s on,
    /// the director off and the swarm's frame `SwarmPhysics`', its field turning if `turns`.
    static func walls(
        turns: Bool, after seconds: Int = 8
    ) throws -> (before: [SIMD4<Float>], after: [SIMD4<Float>]) {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        made.tuning[.director] = 0
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .ribbons)!)
        var physics = SwarmPhysics()
        physics.tearing = turns ? 1 : 0
        var before: [SIMD4<Float>] = []
        for frame in 1...(seconds + 5) * 60 {
            made.swarm = physics.step(
                SwarmPhysics.Moment(
                    kind: .main, isBreakdown: false, build: 0, calm: 0, isIdle: false,
                    beatSeconds: 60 / 128, dt: 1 / 60, drive: 0.9, distinctBands: 0.9))
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(
                features: CellFoamTests.busy(Double(frame) / 60), dt: 1 / 60, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            if frame == seconds * 60 { before = try made.readPositions() }
        }
        return (before, try made.readPositions())
    }

    /// The web of walls doesn't stand (ADR 0520): 5 s on, far less of it is where it was than
    /// with the field standing, however the whole of it has slid.
    @Test func theWallsDoNotStand() throws {
        func kept(turns: Bool) throws -> Float {
            let run = try Self.walls(turns: turns)
            return WebWalls(run.after).kept(from: WebWalls(run.before))
        }
        let (standing, turning) = (try kept(turns: false), try kept(turns: true))
        print("filaments' walls after 5 s: standing \(standing), turning \(turning)")
        #expect(turning < 0.6 * standing, "\(turning) \(standing)")
    }

    /// At Filaments tear 0, the director on, the field stands and no step takes the turned
    /// field's branch; at 1 it does.
    @Test func atZeroTheFieldStands() throws {
        for (lever, turns) in [(0.0, false), (1.0, true)] {
            let made = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 600_000)
            made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .ribbons)!)
            made.tuning[.filamentTear] = lever
            let commands = try #require(made.makeCommandBuffer())
            for frame in 0..<120 {
                made.encodeStep(
                    features: CellFoamTests.busy(Double(frame) / 60), dt: 1 / 60, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            let fine = try #require(made.lastStep).fine
            #expect(turns ? fine.z < 0 && fine.w > 0 : fine.z > 0 && fine.w == 0, "\(fine)")
        }
    }
}
