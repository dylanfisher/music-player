import Metal
import TestSupport
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// Where a travelling kick's front enters the body (ADR 0445), on this Mac's GPU.
@Suite(.largeStack) struct HitFrontEntryTests {
    /// A ball with one stray cell far outside it, on the side the kick enters from: the front
    /// starts at the ball's edge, not at the stray, which is nearer the aim and leaves it a gap
    /// to cross at the empty cells' cost. With the stray alone, it starts there.
    @Test func aKickEntersAtTheBodyNotAtAStray() throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1024)
        let first = try #require(made.makeCommandBuffer())
        made.encodeStep(features: .untapped, dt: 1.0 / 60, on: first)
        first.commit()
        first.waitUntilCompleted()
        var uniforms = try #require(made.lastStep)
        uniforms.gridShift = .zero
        uniforms.hits.w = 0.5
        uniforms.steer.z = 1
        let stray = SIMD3<Float>(1.4, 0, 0)
        #expect(try entry(made, &uniforms, ball: 0.4, stray: stray, near: SIMD3(0.35, 0, 0)) < 0.1)
        #expect(try entry(made, &uniforms, ball: 0, stray: stray, near: stray) < 0.1)
    }

    /// The front's distance at the cell nearest `point`, a few passes after a kick aimed from
    /// outside on +x, over a ball of radius `ball` and one cell at `stray`.
    private func entry(
        _ made: FlockRenderer, _ uniforms: inout FlockUniforms, ball: Float, stray: SIMD3<Float>,
        near point: SIMD3<Float>
    ) throws -> Float {
        let cells = FlockRenderer.gridCells
        let columns = FlockRenderer.atlasColumns
        let half = FlockSpace.gridHalfWidth
        func cell(_ p: SIMD3<Float>) -> SIMD3<Int> {
            let place = ((p / half * 0.5 + 0.5) * Float(cells)).rounded(.down)
            return SIMD3(Int(place.x), Int(place.y), Int(place.z))
        }
        let side = cells * columns
        var pixels = [Float](repeating: 0, count: side * side * 4)
        let strayCell = cell(stray)
        for z in 0..<cells {
            for y in 0..<cells {
                for x in 0..<cells {
                    let center = (SIMD3(Float(x), Float(y), Float(z)) + 0.5) / Float(cells)
                    let inside = simd_length((center * 2 - 1) * half) < ball
                    guard inside || SIMD3(x, y, z) == strayCell else { continue }
                    let (across, down) = (z % columns * cells + x, z / columns * cells + y)
                    pixels[(down * side + across) * 4 + 3] = 1
                }
            }
        }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: side, height: side, mipmapped: false)
        descriptor.usage = .shaderRead
        let atlas = try #require(made.device.makeTexture(descriptor: descriptor))
        atlas.replace(
            region: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0, withBytes: pixels,
            bytesPerRow: side * 16)
        let commands = try #require(made.makeCommandBuffer())
        let fronts = made.swarmGrid.fronts
        #expect(
            fronts.encode(
                on: commands, uniforms: &uniforms, atlas: atlas,
                seeds: [SIMD3(KickTravel.outside, 0, 0), nil], passes: 4))
        let bytes = cells * cells * cells * 8
        let buffer = try #require(
            made.device.makeBuffer(length: bytes, options: .storageModeShared))
        let blit = try #require(commands.makeBlitCommandEncoder())
        blit.copy(
            from: try #require(fronts.field), sourceSlice: 0, sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: cells, height: cells, depth: cells), to: buffer,
            destinationOffset: 0, destinationBytesPerRow: cells * 8,
            destinationBytesPerImage: cells * cells * 8)
        blit.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        let at = cell(point)
        let halves = buffer.contents().bindMemory(to: UInt16.self, capacity: bytes / 2)
        return HitTravelTests.float(halves[((at.z * cells + at.y) * cells + at.x) * 4])
    }
}
