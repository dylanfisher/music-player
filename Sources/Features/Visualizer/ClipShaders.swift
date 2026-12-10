import Foundation
import Metal

/// The conversions from a drawn frame, in extended linear Display P3, to a clip's pixels
/// (ADR 0273), in shaders of our own so a frame never leaves the GPU before the encoder:
/// - SDR: a frame drawn at headroom 1 to BT.709 primaries, clipped to the gamut, encoded with
///   the 1.961 gamma Apple's players decode BT.709 video with, as 8-bit BGRA, which the writer
///   turns into Y'CbCr with the BT.709 matrix.
/// - HDR: a frame drawn at `hlgHeadroom` to BT.2020 primaries as scene light, the SDR white at
///   HLG's reference white, through HLG's OETF, to 10-bit 4:2:0 Y'CbCr in video range, the
///   BT.2020 non-constant-luminance matrix, chroma the mean of each 2 by 2 block.
enum ClipShaders {
    /// The scene light of HLG's reference white, 75% of the signal (ITU-R BT.2408): the
    /// picture's 1, its SDR white, maps to it, so an HDR clip's frames are drawn at a headroom of
    /// its inverse and their brightest maps to the signal's peak.
    static let hlgReferenceLight: Float = 0.2647
    static var hlgHeadroom: Float { 1 / hlgReferenceLight }

    static let source = """
        #include <metal_stdlib>
        using namespace metal;

        // Linear Display P3 to linear BT.709 and to linear BT.2020, both D65, by rows.
        constant float3 p3To709[3] = {
            float3(1.2249401, -0.2249404, 0.0),
            float3(-0.0420569, 1.0420571, 0.0),
            float3(-0.0196376, -0.0786361, 1.0982735)};
        constant float3 p3To2020[3] = {
            float3(0.7538330, 0.1985974, 0.0475696),
            float3(0.0457438, 0.9417772, 0.0124789),
            float3(-0.0012103, 0.0176017, 0.9836086)};

        static float3 times(constant float3 *rows, float3 c) {
            return float3(dot(rows[0], c), dot(rows[1], c), dot(rows[2], c));
        }

        kernel void clipSDR(
            texture2d<float, access::read> frame [[texture(0)]],
            texture2d<float, access::write> out [[texture(1)]],
            uint2 at [[thread_position_in_grid]])
        {
            if (at.x >= out.get_width() || at.y >= out.get_height()) return;
            float3 c = clamp(times(p3To709, frame.read(at).rgb), 0.0, 1.0);
            out.write(float4(pow(c, 1.0 / 1.961), 1.0), at);
        }

        // ITU-R BT.2100's HLG OETF of scene light from 0 to 1.
        static float3 hlg(float3 e) {
            const float a = 0.17883277, b = 0.28466892, c = 0.55991073;
            float3 low = sqrt(3.0 * e);
            float3 high = a * log(max(12.0 * e - b, 1e-6)) + c;
            return select(high, low, e <= 1.0 / 12.0);
        }

        kernel void clipHLG(
            texture2d<float, access::read> frame [[texture(0)]],
            texture2d<float, access::write> luma [[texture(1)]],
            texture2d<float, access::write> chroma [[texture(2)]],
            constant float &reference [[buffer(0)]],
            uint2 block [[thread_position_in_grid]])
        {
            if (block.x >= chroma.get_width() || block.y >= chroma.get_height()) return;
            // 10-bit codes in the top of 16-bit words, as unorm.
            const float word = 64.0 / 65535.0;
            float3 sum = 0;
            for (uint i = 0; i < 4; i++) {
                uint2 at = block * 2 + uint2(i % 2, i / 2);
                float3 e = clamp(times(p3To2020, frame.read(at).rgb) * reference, 0.0, 1.0);
                float3 signal = hlg(e);
                float y = dot(signal, float3(0.2627, 0.6780, 0.0593));
                luma.write(float4(round(64.0 + 876.0 * y) * word), at);
                sum += signal;
            }
            float3 signal = sum / 4.0;
            float y = dot(signal, float3(0.2627, 0.6780, 0.0593));
            float cb = (signal.b - y) / 1.8814;
            float cr = (signal.r - y) / 1.4746;
            chroma.write(
                float4(round(512.0 + 896.0 * cb) * word, round(512.0 + 896.0 * cr) * word, 0, 0),
                block);
        }
        """

    /// The two kernels, compiled for a device.
    struct Pipelines {
        var sdr: MTLComputePipelineState
        var hlg: MTLComputePipelineState

        init(device: MTLDevice) throws {
            do {
                let library = try device.makeLibrary(source: ClipShaders.source, options: nil)
                sdr = try device.makeComputePipelineState(
                    function: FlockRenderer.function("clipSDR", in: library))
                hlg = try device.makeComputePipelineState(
                    function: FlockRenderer.function("clipHLG", in: library))
            } catch {
                throw VisualizerError(
                    description:
                        "The clip shaders didn't compile:\n\(error.localizedDescription)")
            }
        }
    }

    static func dispatch(
        _ encoder: MTLComputeCommandEncoder, width: Int, height: Int
    ) {
        let side = 8
        encoder.dispatchThreadgroups(
            MTLSize(width: (width + side - 1) / side, height: (height + side - 1) / side, depth: 1),
            threadsPerThreadgroup: MTLSize(width: side, height: side, depth: 1))
        encoder.endEncoding()
    }
}
