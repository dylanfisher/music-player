import Foundation
import Metal

/// Reads a drawn frame back small, for the corpus renders' picture figures (ADR 0273): a grid
/// of cells, each its pixels' mean relative luminance in linear light and the shares of them
/// lit and near white, and the frame reduced to a small image. Each is a compute pass into a
/// shared buffer the caller reads once the command buffer is done, so a run of every frame
/// never reads the whole frame back. The caller gives the sizes and thresholds, which the
/// figures define.
final class FrameGrid {
    static let source = """
        #include <metal_stdlib>
        using namespace metal;

        struct GridParams {
            uint2 cells;
            float lit;
            float nearWhite;
            float pastel;
        };

        // Display P3's relative luminance of linear red, green and blue.
        constant float3 p3Luminance = float3(0.2289746, 0.6917385, 0.0792869);

        kernel void lightGrid(
            texture2d<float, access::read> frame [[texture(0)]],
            device float4 *cells [[buffer(0)]],
            constant GridParams &p [[buffer(1)]],
            uint2 cell [[thread_position_in_grid]])
        {
            if (cell.x >= p.cells.x || cell.y >= p.cells.y) return;
            uint2 size = uint2(frame.get_width(), frame.get_height());
            uint2 from = cell * size / p.cells;
            uint2 to = (cell + 1) * size / p.cells;
            float light = 0, lit = 0, white = 0, luma = 0, pale = 0;
            for (uint y = from.y; y < to.y; y++) {
                for (uint x = from.x; x < to.x; x++) {
                    float3 c = frame.read(uint2(x, y)).rgb;
                    float l = dot(clamp(c, 0.0, 1.0), p3Luminance);
                    light += l;
                    bool on = l > p.lit;
                    lit += on ? 1.0 : 0.0;
                    white += max(max(c.r, c.g), c.b) >= p.nearWhite ? 1.0 : 0.0;
                    // White by every channel: a flat white or pastel core, not a saturated hue.
                    luma += min(min(c.r, c.g), c.b) >= p.nearWhite ? 1.0 : 0.0;
                    // Washed out: lit, with no channel dark, a pastel short of white too.
                    pale += on && min(min(c.r, c.g), c.b) >= p.pastel ? 1.0 : 0.0;
                }
            }
            float n = max(float((to.x - from.x) * (to.y - from.y)), 1.0);
            uint at = 2 * (cell.y * p.cells.x + cell.x);
            cells[at] = float4(light / n, lit / n, white / n, luma / n);
            cells[at + 1] = float4(pale / n, 0.0, 0.0, 0.0);
        }

        kernel void reducedImage(
            texture2d<float, access::read> frame [[texture(0)]],
            device float4 *pixels [[buffer(0)]],
            constant uint2 &size [[buffer(1)]],
            uint2 at [[thread_position_in_grid]])
        {
            if (at.x >= size.x || at.y >= size.y) return;
            uint2 full = uint2(frame.get_width(), frame.get_height());
            uint2 from = at * full / size;
            uint2 to = max((at + 1) * full / size, from + 1);
            float4 sum = 0;
            for (uint y = from.y; y < to.y; y++) {
                for (uint x = from.x; x < to.x; x++) sum += frame.read(uint2(x, y));
            }
            pixels[at.y * size.x + at.x] = sum / float((to.x - from.x) * (to.y - from.y));
        }
        """

    /// What the grid kernel reads, laid out as its `GridParams`.
    private struct GridParams {
        var cells: SIMD2<UInt32>
        var lit: Float
        var nearWhite: Float
        var pastel: Float
    }

    let device: MTLDevice
    let columns: Int
    let rows: Int
    let imageWidth: Int
    let imageHeight: Int
    private var params: GridParams
    private let gridPipeline: MTLComputePipelineState
    private let imagePipeline: MTLComputePipelineState

    /// A grid of `columns` by `rows`, a pixel lit over relative luminance `lit` and near white
    /// at `nearWhite` in its brightest channel, and washed out, if lit, with every channel at
    /// `pastel` or over; the image `imageWidth` by `imageHeight`.
    init(
        device: MTLDevice, columns: Int, rows: Int, lit: Float, nearWhite: Float,
        pastel: Float, imageWidth: Int, imageHeight: Int
    ) throws {
        self.device = device
        (self.columns, self.rows, self.imageWidth, self.imageHeight) =
            (columns, rows, imageWidth, imageHeight)
        params = GridParams(
            cells: SIMD2(UInt32(columns), UInt32(rows)), lit: lit, nearWhite: nearWhite,
            pastel: pastel)
        do {
            let library = try device.makeLibrary(source: Self.source, options: nil)
            gridPipeline = try device.makeComputePipelineState(
                function: FlockRenderer.function("lightGrid", in: library))
            imagePipeline = try device.makeComputePipelineState(
                function: FlockRenderer.function("reducedImage", in: library))
        } catch {
            throw VisualizerError(
                description:
                    "The frame grid's shaders didn't compile:\n\(error.localizedDescription)")
        }
    }

    /// Two values a cell: its light and shares, then its washed-out share.
    func makeGridBuffer() throws -> MTLBuffer {
        try buffer(2 * columns * rows)
    }

    func makeImageBuffer() throws -> MTLBuffer {
        try buffer(imageWidth * imageHeight)
    }

    private func buffer(_ count: Int) throws -> MTLBuffer {
        guard
            let buffer = device.makeBuffer(
                length: count * MemoryLayout<SIMD4<Float>>.stride, options: .storageModeShared)
        else { throw VisualizerError(description: "The GPU couldn't hold a frame's grid.") }
        return buffer
    }

    /// Reads `frame`'s grid into `buffer`, one of `makeGridBuffer`'s.
    func encodeGrid(of frame: MTLTexture, into buffer: MTLBuffer, on commands: MTLCommandBuffer) {
        guard let encoder = commands.makeComputeCommandEncoder() else { return }
        encoder.setComputePipelineState(gridPipeline)
        encoder.setTexture(frame, index: 0)
        encoder.setBuffer(buffer, offset: 0, index: 0)
        encoder.setBytes(&params, length: MemoryLayout<GridParams>.stride, index: 1)
        dispatch(encoder, gridPipeline, columns, rows)
    }

    /// Reduces `frame` into `buffer`, one of `makeImageBuffer`'s.
    func encodeImage(of frame: MTLTexture, into buffer: MTLBuffer, on commands: MTLCommandBuffer) {
        guard let encoder = commands.makeComputeCommandEncoder() else { return }
        var size = SIMD2(UInt32(imageWidth), UInt32(imageHeight))
        encoder.setComputePipelineState(imagePipeline)
        encoder.setTexture(frame, index: 0)
        encoder.setBuffer(buffer, offset: 0, index: 0)
        encoder.setBytes(&size, length: MemoryLayout<SIMD2<UInt32>>.stride, index: 1)
        dispatch(encoder, imagePipeline, imageWidth, imageHeight)
    }

    private func dispatch(
        _ encoder: MTLComputeCommandEncoder, _ pipeline: MTLComputePipelineState, _ width: Int,
        _ height: Int
    ) {
        let side = 8
        encoder.dispatchThreadgroups(
            MTLSize(width: (width + side - 1) / side, height: (height + side - 1) / side, depth: 1),
            threadsPerThreadgroup: MTLSize(width: side, height: side, depth: 1))
        encoder.endEncoding()
    }

    /// A finished grid: each cell's luminance, and the frame's lit and near-white shares, near
    /// white by its brightest channel and by every channel, and `pastel`, the share of its lit
    /// pixels washed out.
    func cells(_ buffer: MTLBuffer) -> (
        luminance: [Float], lit: Float, white: Float, lumaWhite: Float, pastel: Float
    ) {
        let count = columns * rows
        let values = UnsafeBufferPointer(
            start: buffer.contents().bindMemory(to: SIMD4<Float>.self, capacity: 2 * count),
            count: 2 * count)
        var lit: Float = 0
        var white: Float = 0
        var luma: Float = 0
        var pale: Float = 0
        var luminance: [Float] = []
        for index in 0..<count {
            let cell = values[2 * index]
            luminance.append(cell.x)
            lit += cell.y
            white += cell.z
            luma += cell.w
            pale += values[2 * index + 1].x
        }
        return (
            luminance, lit / Float(count), white / Float(count), luma / Float(count),
            lit > 0 ? pale / lit : 0
        )
    }

    /// A finished image as RGBA floats, rows from the top.
    func pixels(_ buffer: MTLBuffer) -> [Float] {
        let count = imageWidth * imageHeight * 4
        return Array(
            UnsafeBufferPointer(
                start: buffer.contents().bindMemory(to: Float.self, capacity: count), count: count))
    }
}
