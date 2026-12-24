import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The steer's work read once a cell, and the passes after it run as one (ADR 0510), against
/// the same work done for each particle and each pass, on a flock two seconds into hard music.
@Suite(.serialized, .largeStack)
struct CellForcesTests {
    static func stepped() throws -> (renderer: FlockRenderer, step: FlockUniforms) {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 20_000)
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .sphere)!)
        var shaping = AudioShaping()
        let commands = try #require(renderer.makeCommandBuffer())
        for frame in 0..<240 {
            let features = shaping.features(
                live: DirectorTests.hard(Double(frame) / 120), mode: .live, smoothingSeconds: 0,
                dt: 1.0 / 120)
            renderer.encodeStep(features: features, dt: 1.0 / 120, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        return (renderer, try #require(renderer.lastStep))
    }

    /// The flow, the orbs' pull, their hue and the hits' place, under each part of the body a
    /// snare takes by place, read from the cells are those at the particle to a few hundredths
    /// of their size. Fails with a cell's middle placed half a cell off
    /// (`center` in `fillCellForces` without its 0.5).
    @Test(arguments: [
        SnareParts.Part(kind: .side, share: 0.5), SnareParts.Part(kind: .pieces, share: 0.5),
        SnareParts.Part(share: 0.5, edges: true),
    ]) func aCellHoldsWhatItsParticlesRead(_ part: SnareParts.Part) throws {
        var (renderer, step) = try Self.stepped()
        (step.snareWay, step.snareAxis) = (SIMD4(1, 0, 0, 1), SIMD4(0, 1, 0, 0.5))
        step.snarePart = SnarePartMask.lane(part)
        step.stereoSide = SIMD4(1, 0, 0, 0.3)
        let device = renderer.device
        let probe = """
            kernel void probeCells(const device float4 *positions [[buffer(0)]],
                                   device float4 *out [[buffer(1)]],
                                   constant FlockUniforms &u [[buffer(2)]],
                                   constant Orb *orbs [[buffer(3)]],
                                   \(CellForces.arguments)
                                   uint id [[thread_position_in_grid]]) {
                float3 p = positions[id].xyz;
                float3 cell = clamp(densityCellOf(p, u), 0.0, u.grid.x - 1.0);
                float3 pulled = 0.0;
                for (uint orb = 0; orb < uint(u.orbShape.z); orb++)
                    pulled += orbAcceleration(p, orbs[orb], u);
                out[8u * id] = float4(slowAt(cell, cellFlow, u), 0.0);
                out[8u * id + 1u] = float4(flowAt(p, u.motion.w, u.flock.y), 0.0);
                out[8u * id + 2u] = float4(slowAt(cell, cellPull, u), 0.0);
                out[8u * id + 3u] = float4(pulled, 0.0);
                out[8u * id + 4u] = float4(slowAt(cell, cellHue, u), 0.0);
                out[8u * id + 5u] = float4(orbHue(p, u, orbs), 0.0);
                out[8u * id + 6u] = float4(slowAt(cell, cellHit, u).xy, 0.0, 0.0);
                out[8u * id + 7u] = float4(hitPlaceOf(p, u), 0.0, 0.0);
            }
            """
        let library = try device.makeLibrary(
            source: FlockShaders.source + probe,
            options: FlockPipelines.compileOptions(accents: false))
        let pipeline = try device.makeComputePipelineState(
            function: FlockRenderer.function("probeCells", in: library))
        let count = renderer.particleCount
        let out = try #require(
            device.makeBuffer(length: 8 * 16 * count, options: .storageModeShared))
        let commands = try #require(renderer.makeCommandBuffer())
        // The orbs as they stand now, for the cells and the probe alike.
        renderer.encodeCellForces(step, on: commands)
        let encoder = try #require(commands.makeComputeCommandEncoder())
        var uniforms = step
        encoder.setBuffer(renderer.positions, offset: 0, index: 0)
        encoder.setBuffer(out, offset: 0, index: 1)
        encoder.setBytes(&uniforms, length: MemoryLayout<FlockUniforms>.stride, index: 2)
        renderer.setOrbs(encoder.setBytes, index: 3)
        renderer.cellForces.bind(to: encoder)
        encoder.setComputePipelineState(pipeline)
        encoder.dispatchThreadgroups(
            MTLSize(width: count / 32, height: 1, depth: 1),
            threadsPerThreadgroup: MTLSize(width: 32, height: 1, depth: 1))
        encoder.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let read = out.contents().bindMemory(to: SIMD4<Float>.self, capacity: 8 * count)
        for (at, name) in ["flow", "pull", "hue", "hit"].enumerated() {
            var (apart, size): (Float, Float) = (0, 0)
            for id in 0..<count {
                let exact = read[8 * id + 2 * at + 1]
                apart += simd_length_squared(read[8 * id + 2 * at] - exact)
                size += simd_length_squared(exact)
            }
            let share = (apart / max(size, 1e-12)).squareRoot()
            print("cells", name, share, (size / Float(count)).squareRoot())
            #expect(size > 0 && share < 0.06, "\(name) \(share) apart, of \(size)")
        }
    }
}
