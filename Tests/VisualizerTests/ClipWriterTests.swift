import AVFoundation
import CoreVideo
import Foundation
import Metal
import TestSupport
import Testing

@testable import Analysis
@testable import Visualizer

/// Clips written from drawn frames, SDR and HDR, with audio (ADR 0273).
@Suite(.largeStack) struct ClipWriterTests {
    static let width = 128
    static let height = 72
    static let fps: Int32 = 30

    /// A float texture of one color.
    static func frame(_ device: MTLDevice, _ value: Float) throws -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: width, height: height, mipmapped: false)
        descriptor.usage = [.shaderRead]
        descriptor.storageMode = .shared
        let texture = try #require(device.makeTexture(descriptor: descriptor))
        let pixels = [SIMD4<Float>](
            repeating: SIMD4(value, value, value, 1), count: width * height)
        pixels.withUnsafeBytes {
            texture.replace(
                region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
                withBytes: $0.baseAddress!, bytesPerRow: width * 16)
        }
        return texture
    }

    /// Writes 15 frames of `value` and half a second of a tone; returns the movie and the first
    /// frame's pixel buffer.
    static func write(_ format: ClipWriter.Format, _ value: Float) throws -> (URL, CVPixelBuffer) {
        let device = try FlockRenderer.systemDevice()
        let queue = try #require(device.makeCommandQueue())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "clip-test-\(UUID().uuidString).mov", isDirectory: false)
        let rate = 44_100.0
        let tone = (0..<Int(rate)).flatMap { frame -> [Float] in
            let value = Float(sin(2 * .pi * 440 * Double(frame) / rate)) * 0.2
            return [value, value]
        }
        let writer = try ClipWriter(
            url: url, format: format, width: width, height: height, framesPerSecond: fps,
            device: device, audio: (Array(tone.prefix(Int(rate))), rate, 2))
        let frame = try Self.frame(device, value)
        var first: CVPixelBuffer?
        for index in 0..<15 {
            let commands = try #require(queue.makeCommandBuffer())
            let encoded = try writer.encode(frame, index: index, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
            if index == 0 { first = encoded.buffer }
            try writer.append(encoded)
        }
        try writer.finish()
        return (url, try #require(first))
    }

    static func describe(_ url: URL) async throws -> (
        video: CMFormatDescription, audio: Bool, seconds: Double
    ) {
        let asset = AVURLAsset(url: url)
        let video = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let description = try #require(try await video.load(.formatDescriptions).first)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        return (description, !audio.isEmpty, try await asset.load(.duration).seconds)
    }

    @Test func anSDRClipIsH264WithTheFramesInBT709() async throws {
        let (url, buffer) = try Self.write(.sdr, 0.2)
        defer { try? FileManager.default.removeItem(at: url) }  // a temporary file
        let movie = try await Self.describe(url)
        #expect(CMFormatDescriptionGetMediaSubType(movie.video) == kCMVideoCodecType_H264)
        #expect(movie.audio)
        #expect(abs(movie.seconds - 0.5) < 0.05)
        // Linear 0.2 through the 1.961 gamma: 112 of 255 in each channel.
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let bytes = try #require(CVPixelBufferGetBaseAddress(buffer)).assumingMemoryBound(
            to: UInt8.self)
        #expect((111...113).contains(bytes[0]) && bytes[0] == bytes[1] && bytes[1] == bytes[2])
    }

    @Test func anHDRClipIsHEVCInHLGWithTheSDRWhiteAtTheReferenceWhite() async throws {
        let (url, buffer) = try Self.write(.hdr, 1)
        defer { try? FileManager.default.removeItem(at: url) }  // a temporary file
        let movie = try await Self.describe(url)
        #expect(CMFormatDescriptionGetMediaSubType(movie.video) == kCMVideoCodecType_HEVC)
        let extensions = CMFormatDescriptionGetExtensions(movie.video) as? [String: Any]
        #expect(
            extensions?[kCVImageBufferTransferFunctionKey as String] as? String
                == kCVImageBufferTransferFunction_ITU_R_2100_HLG as String)
        #expect(
            extensions?[kCVImageBufferColorPrimariesKey as String] as? String
                == kCVImageBufferColorPrimaries_ITU_R_2020 as String)
        #expect(movie.audio)
        // The SDR white at HLG's reference white, 75% of the signal: code 721 of 1023 in video
        // range; gray, so its chroma at the middle, 512.
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let luma = try #require(CVPixelBufferGetBaseAddressOfPlane(buffer, 0)).assumingMemoryBound(
            to: UInt16.self)
        let chroma = try #require(CVPixelBufferGetBaseAddressOfPlane(buffer, 1))
            .assumingMemoryBound(to: UInt16.self)
        #expect((720...722).contains(luma[0] >> 6))
        #expect((511...513).contains(chroma[0] >> 6) && (511...513).contains(chroma[1] >> 6))
    }

    @Test func theSecondTonePassDrawsTheSameFrameAtAnotherHeadroom() throws {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 20_000)
        let sdr = try renderer.makeTarget(width: 160, height: 90)
        let hdr = try renderer.makeTarget(width: 160, height: 90)
        let loud = LiveFeatures(
            bands: SIMD16(repeating: 0.9), level: 0.9, onsets: .zero, isTapped: true)
        for step in 0..<30 {
            let commands = try #require(renderer.makeCommandBuffer())
            renderer.secondTone = step == 29 ? (hdr, ClipShaders.hlgHeadroom) : nil
            renderer.encodeFrame(into: sdr, features: loud, dt: 1 / 60, headroom: 1, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
        }
        func brightest(_ pixels: [Float]) -> Float {
            stride(from: 0, to: pixels.count, by: 4).map {
                max(pixels[$0], pixels[$0 + 1], pixels[$0 + 2])
            }
            .max() ?? 0
        }
        let low = try brightest(renderer.pixels(of: sdr))
        let high = try brightest(renderer.pixels(of: hdr))
        #expect(low > 0 && low <= 1.01)
        #expect(high > low)
    }
}
