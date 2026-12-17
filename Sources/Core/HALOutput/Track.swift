import CoreAudio
import Foundation
import Log
import Metadata
import Playback

private let logger = moduleLogger()

/// A file opened for decoding.
struct Track {
    var item: OutputItem
    let decoder: any TrackDecoder
    /// What `decoder` reads through when it reads a local copy (ADR 0431).
    let copyFirst: CopyFirstDecoder?
    /// The rate its frames are counted at: the file's, or a DSD file's DoP carrier. The device
    /// runs at it unless the output converts.
    let sampleRateHz: Double
    let channels: UInt32
    /// The order the decoder hands the channels on in.
    let channelOrder: ChannelOrder
    /// The format the file holds, for the signal path.
    let file: SignalFormat
    /// Set for a DSD file, which plays as DoP at unity (ADR 0064).
    let isDoP: Bool
    /// The start of the track, decoded while the track before it drained.
    var predecoded: Predecoded?

    /// The length decoding should reach, in frames: the decoder's, except for an MP3, where
    /// AudioToolbox estimates it from the file size, so it's the length a Xing/Info or VBRI
    /// header states, or nil when there's none and the length can't be checked.
    let checkedLengthFrames: Int64?

    /// Opens `item`'s file, every call that reads it named to `watch`, reading the local copy
    /// `copies` lists for it whenever the copy can serve (ADR 0431). A file that isn't at its
    /// path fails as missing, saying when its volume isn't mounted, whatever the decoder threw.
    static func open(
        _ item: OutputItem, latency: FileLatency?, copies: LocalCopies? = nil, watch: StepWatch
    ) throws -> Track {
        try watch.run(.opening(item.url)) {
            do {
                return try Track(item, latency: latency, copies: copies, watch: watch)
            } catch {
                throw MissingFileError(item.url) ?? error
            }
        }
    }

    private init(
        _ item: OutputItem, latency: FileLatency?, copies: LocalCopies?, watch: StepWatch
    ) throws {
        self.item = item
        if dsdFileExtensions.contains(item.url.pathExtension.lowercased()) {
            let reader = try DSDReader(url: item.url)
            decoder = WatchedDecoder(reader, url: item.url, watch: watch)
            copyFirst = nil
            sampleRateHz = reader.carrierRateHz
            channels = UInt32(reader.stream.channels)
            file = SignalFormat(
                formatID: dsdFormatID, sampleRateHz: Double(reader.stream.rateHz),
                bitsPerChannel: 1, channels: channels, isFloat: false)
            isDoP = true
            // DoP is never converted, so its channels are never mixed.
            channelOrder = ChannelOrder(defaultFor: Int(channels), isAssumed: false)
            // A file cut short is a truncation warning from the scan; the reader plays the bits
            // present.
            checkedLengthFrames = nil
            return
        }
        let decoder = try FileDecoder(url: item.url, latency: latency)
        copyFirst = copies.flatMap { CopyFirstDecoder(decoder, url: item.url, copies: $0) }
        self.decoder = WatchedDecoder(copyFirst ?? decoder, url: item.url, watch: watch)
        sampleRateHz = decoder.fileFormat.mSampleRate
        channels = decoder.fileFormat.mChannelsPerFrame
        channelOrder = decoder.channelOrder
        file = SignalFormat(decoder.fileFormat)
        isDoP = false
        if decoder.fileFormat.mFormatID == kAudioFormatMPEGLayer3 {
            do {
                checkedLengthFrames = try mp3StatedLengthFrames(at: item.url).map(Int64.init)
            } catch {
                // AudioToolbox opened it, so this only means its length can't be checked.
                logger.info(
                    "can't read the length \(item.url.path, privacy: .private(mask: .hash)) states: \(logText(error, without: item.url.path), privacy: .public)"
                )
                checkedLengthFrames = nil
            }
        } else {
            checkedLengthFrames = decoder.lengthFrames
        }
    }

    var durationSeconds: Double { Double(decoder.lengthFrames) / sampleRateHz }

    func frame(atSeconds seconds: Double) -> Int64 { clamped(Int64(seconds * sampleRateHz)) }

    /// DoP starts on a pair of frames, where the reader seeks to.
    func clamped(_ frame: Int64) -> Int64 {
        let clamped = min(max(0, frame), decoder.lengthFrames)
        return isDoP ? clamped & ~1 : clamped
    }

    func signal(into stream: RenderStream) -> TrackSignal {
        let decoded =
            isDoP
            ? SignalFormat(
                formatID: dopFormatID, sampleRateHz: sampleRateHz, bitsPerChannel: dopWordBits,
                channels: channels, isFloat: false)
            : SignalFormat(stream.writtenFormat)
        return TrackSignal(
            file: file, decoded: decoded, isConverted: stream.format.isConverted,
            channelOrderAssumed: channelOrder.isAssumed)
    }

    /// Why decoding stopped short, once it has: nil unless it's more than
    /// `endedEarlySeconds` before the stated length, which leaves room for encoders' rounding.
    /// An MP3 that doesn't state its length isn't checked.
    var endedEarly: DeviceOutputError? {
        guard let length = checkedLengthFrames else { return nil }
        let missing = Double(length - decoder.nextFrame) / sampleRateHz
        guard missing > Self.endedEarlySeconds else { return nil }
        return .endedEarly(
            atSeconds: Double(decoder.nextFrame) / sampleRateHz,
            ofSeconds: Double(length) / sampleRateHz)
    }

    static let endedEarlySeconds = 0.5
}

struct Predecoded {
    let format: AudioStreamBasicDescription
    let audio: Data
}
