import AVFoundation
import CoreVideo
import Foundation
import Metal
import VideoToolbox

/// Writes drawn frames and their audio to a movie (ADR 0273), for the owner to watch: SDR as
/// H.264 on every Mac, or HDR as HEVC Main10, BT.2020, HLG, 10-bit 4:2:0. A frame goes from the
/// drawn texture to the writer's own pixel buffer through `ClipShaders` and a Metal texture
/// cache over the buffer, so it is never read back to memory. Not for real time: `append`
/// waits for the writer to take each frame. The writer interleaves the tracks and the audio
/// encoder runs behind, so it can wait on audio past the frame it is given: the clip's audio is
/// handed over whole, and fed to the writer whenever it waits.
final class ClipWriter {
    enum Format {
        case sdr, hdr

        var pixelFormat: OSType {
            self == .sdr
                ? kCVPixelFormatType_32BGRA : kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
        }

        /// The tags the writer puts on the track, and the frames carry.
        var color: (primaries: String, transfer: String, matrix: String) {
            switch self {
            case .sdr:
                (
                    AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunction_ITU_R_709_2,
                    AVVideoYCbCrMatrix_ITU_R_709_2
                )
            case .hdr:
                (
                    AVVideoColorPrimaries_ITU_R_2020, AVVideoTransferFunction_ITU_R_2100_HLG,
                    AVVideoYCbCrMatrix_ITU_R_2020
                )
            }
        }

        /// The headroom its frames are drawn at.
        var headroom: Float { self == .sdr ? 1 : ClipShaders.hlgHeadroom }
    }

    /// The frames' pixel buffer and the textures over it, held until the GPU is done.
    struct Frame {
        var buffer: CVPixelBuffer
        var textures: [CVMetalTexture]
        var index: Int
    }

    /// The bits a second each format is encoded at: a field of particles is mostly fine detail.
    static let sdrBitRate = 40_000_000
    static let hdrBitRate = 50_000_000
    static let audioBitRate = 256_000
    /// How long `append` waits for the writer to take a frame before it gives up.
    static let readySeconds = 10.0
    /// The audio fed at a time, in frames.
    static let audioChunk = 4096

    let format: Format
    let width: Int
    let height: Int
    let framesPerSecond: Int32
    private let writer: AVAssetWriter
    private let video: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let audio: AVAssetWriterInput?
    private let audioFormat: CMAudioFormatDescription?
    private let audioChannels: Int
    private let audioSamples: [Float]
    private var audioFrames = 0
    private let cache: CVMetalTextureCache
    private let pipelines: ClipShaders.Pipelines

    /// A movie at `url`, replacing any there, of `width` by `height` frames at
    /// `framesPerSecond`, with `audio`, the clip's interleaved float samples at its rate in one
    /// or two channels, when given.
    init(
        url: URL, format: Format, width: Int, height: Int, framesPerSecond: Int32,
        device: MTLDevice, audio clipAudio: (samples: [Float], rateHz: Double, channels: Int)?
    ) throws {
        (self.format, self.width, self.height, self.framesPerSecond) =
            (format, width, height, framesPerSecond)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let color = format.color
        var compression: [String: Any] = [
            AVVideoAverageBitRateKey: format == .sdr ? Self.sdrBitRate : Self.hdrBitRate
        ]
        compression[AVVideoProfileLevelKey] =
            format == .sdr
            ? AVVideoProfileLevelH264HighAutoLevel : kVTProfileLevel_HEVC_Main10_AutoLevel as String
        video = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: format == .sdr ? AVVideoCodecType.h264 : AVVideoCodecType.hevc,
                AVVideoWidthKey: width, AVVideoHeightKey: height,
                AVVideoColorPropertiesKey: [
                    AVVideoColorPrimariesKey: color.primaries,
                    AVVideoTransferFunctionKey: color.transfer,
                    AVVideoYCbCrMatrixKey: color.matrix,
                ],
                AVVideoCompressionPropertiesKey: compression,
            ])
        video.expectsMediaDataInRealTime = false
        adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: video,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: format.pixelFormat,
                kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
                kCVPixelBufferMetalCompatibilityKey as String: true,
            ])
        guard writer.canAdd(video) else {
            throw VisualizerError(description: "The movie writer can't take \(format) video.")
        }
        writer.add(video)
        audioChannels = clipAudio?.channels ?? 1
        audioSamples = clipAudio?.samples ?? []
        if let clipAudio {
            let (audioRateHz, audioChannels) = (clipAudio.rateHz, clipAudio.channels)
            guard (1...2).contains(audioChannels) else {
                throw VisualizerError(description: "A clip takes one or two channels of audio.")
            }
            var description = AudioStreamBasicDescription(
                mSampleRate: audioRateHz, mFormatID: kAudioFormatLinearPCM,
                mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
                mBytesPerPacket: UInt32(4 * audioChannels), mFramesPerPacket: 1,
                mBytesPerFrame: UInt32(4 * audioChannels), mChannelsPerFrame: UInt32(audioChannels),
                mBitsPerChannel: 32, mReserved: 0)
            var made: CMAudioFormatDescription?
            let status = CMAudioFormatDescriptionCreate(
                allocator: nil, asbd: &description, layoutSize: 0, layout: nil, magicCookieSize: 0,
                magicCookie: nil, extensions: nil, formatDescriptionOut: &made)
            guard status == noErr, let made else {
                throw VisualizerError(description: "The clip's audio format failed: \(status).")
            }
            audioFormat = made
            let input = AVAssetWriterInput(
                mediaType: .audio,
                outputSettings: [
                    AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000,
                    AVNumberOfChannelsKey: audioChannels, AVEncoderBitRateKey: Self.audioBitRate,
                ], sourceFormatHint: made)
            input.expectsMediaDataInRealTime = false
            guard writer.canAdd(input) else {
                throw VisualizerError(description: "The movie writer can't take the audio.")
            }
            writer.add(input)
            audio = input
        } else {
            audio = nil
            audioFormat = nil
        }
        var cache: CVMetalTextureCache?
        guard CVMetalTextureCacheCreate(nil, nil, device, nil, &cache) == kCVReturnSuccess,
            let cache
        else { throw VisualizerError(description: "The clip's texture cache failed.") }
        self.cache = cache
        pipelines = try ClipShaders.Pipelines(device: device)
        guard writer.startWriting() else {
            throw VisualizerError(
                description: "The movie writer didn't start: \(String(describing: writer.error)).")
        }
        writer.startSession(atSourceTime: .zero)
    }

    /// Encodes the conversion of `frame`, drawn at `format.headroom` and this clip's size, as
    /// frame `index` on `commands`; `append` it once `commands` is done.
    func encode(_ frame: MTLTexture, index: Int, on commands: MTLCommandBuffer) throws -> Frame {
        guard let pool = adaptor.pixelBufferPool else {
            throw VisualizerError(description: "The movie writer has no pixel buffers.")
        }
        var made: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess,
            let buffer = made
        else { throw VisualizerError(description: "The movie writer's pool is empty.") }
        let color = format.color
        CVBufferSetAttachment(
            buffer, kCVImageBufferColorPrimariesKey, color.primaries as CFString, .shouldPropagate)
        CVBufferSetAttachment(
            buffer, kCVImageBufferTransferFunctionKey, color.transfer as CFString, .shouldPropagate)
        CVBufferSetAttachment(
            buffer, kCVImageBufferYCbCrMatrixKey, color.matrix as CFString, .shouldPropagate)
        guard let encoder = commands.makeComputeCommandEncoder() else {
            throw VisualizerError(description: "The GPU wouldn't encode a clip's frame.")
        }
        encoder.setTexture(frame, index: 0)
        switch format {
        case .sdr:
            let out = try texture(buffer, plane: 0, .bgra8Unorm, width, height)
            encoder.setComputePipelineState(pipelines.sdr)
            encoder.setTexture(CVMetalTextureGetTexture(out), index: 1)
            ClipShaders.dispatch(encoder, width: width, height: height)
            return Frame(buffer: buffer, textures: [out], index: index)
        case .hdr:
            let luma = try texture(buffer, plane: 0, .r16Unorm, width, height)
            let chroma = try texture(buffer, plane: 1, .rg16Unorm, width / 2, height / 2)
            var reference = ClipShaders.hlgReferenceLight
            encoder.setComputePipelineState(pipelines.hlg)
            encoder.setTexture(CVMetalTextureGetTexture(luma), index: 1)
            encoder.setTexture(CVMetalTextureGetTexture(chroma), index: 2)
            encoder.setBytes(&reference, length: MemoryLayout<Float>.size, index: 0)
            ClipShaders.dispatch(encoder, width: width / 2, height: height / 2)
            return Frame(buffer: buffer, textures: [luma, chroma], index: index)
        }
    }

    private func texture(
        _ buffer: CVPixelBuffer, plane: Int, _ pixelFormat: MTLPixelFormat, _ width: Int,
        _ height: Int
    ) throws -> CVMetalTexture {
        var made: CVMetalTexture?
        let status = CVMetalTextureCacheCreateTextureFromImage(
            nil, cache, buffer, nil, pixelFormat, width, height, plane, &made)
        guard status == kCVReturnSuccess, let made else {
            throw VisualizerError(description: "A clip frame's texture failed: \(status).")
        }
        return made
    }

    /// Appends a frame `encode` gave once its command buffer is done.
    func append(_ frame: Frame) throws {
        try waitUntilReady(video)
        let time = CMTime(value: Int64(frame.index), timescale: framesPerSecond)
        guard adaptor.append(frame.buffer, withPresentationTime: time) else {
            throw VisualizerError(
                description: "A clip frame wasn't written: \(String(describing: writer.error)).")
        }
    }

    /// Feeds the writer the next chunk of the clip's audio if it takes one now; false when
    /// there is none left or it waits.
    private func feedAudio() throws -> Bool {
        guard let audio, let audioFormat, audio.isReadyForMoreMediaData else { return false }
        let total = audioSamples.count / audioChannels
        guard audioFrames < total else { return false }
        let frames = min(Self.audioChunk, total - audioFrames)
        let bytes = frames * audioChannels * MemoryLayout<Float>.size
        var block: CMBlockBuffer?
        var status = CMBlockBufferCreateWithMemoryBlock(
            allocator: nil, memoryBlock: nil, blockLength: bytes, blockAllocator: nil,
            customBlockSource: nil, offsetToData: 0, dataLength: bytes,
            flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
        guard status == noErr, let block else {
            throw VisualizerError(description: "A clip's audio block failed: \(status).")
        }
        status = audioSamples.withUnsafeBytes {
            CMBlockBufferReplaceDataBytes(
                with: $0.baseAddress! + audioFrames * audioChannels * MemoryLayout<Float>.size,
                blockBuffer: block, offsetIntoDestination: 0, dataLength: bytes)
        }
        var sample: CMSampleBuffer?
        let rate = CMAudioFormatDescriptionGetStreamBasicDescription(audioFormat)!.pointee
            .mSampleRate
        status = CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: nil, dataBuffer: block, formatDescription: audioFormat,
            sampleCount: frames,
            presentationTimeStamp: CMTime(value: Int64(audioFrames), timescale: CMTimeScale(rate)),
            packetDescriptions: nil, sampleBufferOut: &sample)
        guard status == noErr, let sample else {
            throw VisualizerError(description: "A clip's audio buffer failed: \(status).")
        }
        guard audio.append(sample) else {
            throw VisualizerError(
                description: "A clip's audio wasn't written: \(String(describing: writer.error)).")
        }
        audioFrames += frames
        // The writer holds video back for audio past it, so the audio says it has ended as soon
        // as it has, or the clip's last half second would wait for audio that never comes.
        if audioFrames == total { audio.markAsFinished() }
        return true
    }

    /// Waits until `input` takes more, feeding the writer audio meanwhile.
    private func waitUntilReady(_ input: AVAssetWriterInput) throws {
        let until = Date().addingTimeInterval(Self.readySeconds)
        while !input.isReadyForMoreMediaData {
            if try feedAudio() { continue }
            guard writer.status == .writing, Date() < until else {
                throw VisualizerError(
                    description:
                        "The \(format) movie writer stopped taking \(input.mediaType.rawValue): "
                        + "\(String(describing: writer.error)).")
            }
            Thread.sleep(forTimeInterval: 0.001)
        }
    }

    /// Finishes the movie, waiting for the writer.
    func finish() throws {
        video.markAsFinished()
        if let audio {
            while audioFrames < audioSamples.count / audioChannels {
                if try !feedAudio() { try waitUntilReady(audio) }
            }
            if audioSamples.isEmpty { audio.markAsFinished() }
        }
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        guard writer.status == .completed else {
            throw VisualizerError(
                description: "The movie wasn't finished: \(String(describing: writer.error)).")
        }
    }
}
