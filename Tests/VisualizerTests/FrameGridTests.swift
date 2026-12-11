import Foundation
import Metal
import Testing

@testable import Choreography
@testable import Visualizer

/// The light grid and the reduced frame read back from a drawn frame (ADR 0273).
struct FrameGridTests {
    static let width = 128
    static let height = 72

    /// A float texture, `width` by `height`, its left half black, its right half `right`.
    static func frame(_ device: MTLDevice, right: SIMD4<Float>) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: width, height: height, mipmapped: false)
        descriptor.usage = [.shaderRead]
        descriptor.storageMode = .shared
        let texture = try #require(device.makeTexture(descriptor: descriptor))
        var pixels = [SIMD4<Float>](repeating: SIMD4(0, 0, 0, 1), count: width * height)
        for y in 0..<height { for x in (width / 2)..<width { pixels[y * width + x] = right } }
        pixels.withUnsafeBytes {
            texture.replace(
                region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
                withBytes: $0.baseAddress!, bytesPerRow: width * 16)
        }
        return texture
    }

    static func grid(_ device: MTLDevice) throws -> FrameGrid {
        try FrameGrid(
            device: device, columns: 8, rows: 4, lit: 0.02, nearWhite: LightCeiling.nearWhite,
            pastel: 0.6, imageWidth: 16, imageHeight: 9)
    }

    @Test func eachCellIsItsPixelsMeanLuminanceAndTheFramesLitAndWhiteShares() throws {
        let device = try FlockRenderer.systemDevice()
        let grid = try Self.grid(device)
        let queue = try #require(device.makeCommandQueue())
        // Saturated green is white by its brightest channel but not by every channel, nor
        // washed out; a pastel pink is washed out but not white by every channel.
        for (right, luminance, white, lumaWhite, pastel) in [
            (SIMD4<Float>(1, 1, 1, 1), Float(1), Float(0.5), Float(0.5), Float(1)),
            (SIMD4<Float>(0.5, 0.5, 0.5, 1), 0.5, 0, 0, 0),
            (SIMD4<Float>(0, 1, 0, 1), 0.6917385, 0.5, 0, 0),
            (SIMD4<Float>(1, 0.75, 0.75, 1), 0.80724365, 0.5, 0, 1),
        ] {
            let frame = try Self.frame(device, right: right)
            let cells = try grid.makeGridBuffer()
            let image = try grid.makeImageBuffer()
            let commands = try #require(queue.makeCommandBuffer())
            grid.encodeGrid(of: frame, into: cells, on: commands)
            grid.encodeImage(of: frame, into: image, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            let read = grid.cells(cells)
            #expect(read.luminance.count == 32)
            #expect(read.luminance[0] == 0)
            #expect(abs(read.luminance[7] - luminance) < 1e-5)
            #expect(abs(read.lit - 0.5) < 1e-6)
            #expect(abs(read.white - white) < 1e-6)
            #expect(abs(read.lumaWhite - lumaWhite) < 1e-6)
            #expect(abs(read.pastel - pastel) < 1e-6)
            let pixels = grid.pixels(image)
            #expect(pixels.count == 16 * 9 * 4)
            #expect(pixels[0] == 0)
            #expect(abs(pixels[4 * 15 + 1] - right.y) < 1e-5)
        }
    }
}
