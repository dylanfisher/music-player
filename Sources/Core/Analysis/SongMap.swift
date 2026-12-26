import Foundation
import StrictKeys

/// A whole song judged at once, so a display can plan ahead of what it hears (ADR 0249): at
/// `framesPerSecond` over the whole track, the intensity scaled between the track's quietest and
/// loudest and the level, low bands and onsets a second it came from, each on the live
/// analysis's scale; the beat; the sections; and the track's character. Each frame's values
/// are kept in 8 bits, so ten minutes take about 24 kB.
public struct SongMap: Sendable, Equatable, Codable {
    package static let framesPerSecond = 10.0
    static var frameSeconds: Double { 1 / framesPerSecond }
    /// The most frames a map holds, six hours of them, so a damaged length can't ask for more.
    static let maximumFrames = 6 * 3600 * 10
    /// The onsets a second one step of a frame's onset rate stands for, up to 25.5.
    static let onsetRateStep: Float = 0.1

    /// The values of one frame, the level, low bands and intensity from 0 to 1.
    package struct Frame: Equatable {
        package var intensity: Float
        package var level: Float
        package var low: Float
        package var onsetRate: Float
    }

    /// A sustained high-intensity window in the song map (ADR 0261).
    package struct PeakStretch: Sendable, Equatable, Codable {
        package var startSeconds: Double
        package var endSeconds: Double
        /// Maximum intensity reached inside the stretch, 0 to 1.
        var peakIntensity: Float

        enum CodingKeys: String, CodingKey, CaseIterable {
            case startSeconds, endSeconds, peakIntensity
        }

        init(startSeconds: Double, endSeconds: Double, peakIntensity: Float) {
            self.startSeconds = startSeconds
            self.endSeconds = endSeconds
            self.peakIntensity = peakIntensity
        }

        package init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            startSeconds = try container.decode(Double.self, forKey: .startSeconds)
            endSeconds = try container.decode(Double.self, forKey: .endSeconds)
            peakIntensity = try container.decode(Float.self, forKey: .peakIntensity)
            guard startSeconds.isFinite, startSeconds >= 0, endSeconds.isFinite,
                endSeconds > startSeconds, (0...1).contains(peakIntensity)
            else { throw invalidMap(decoder, "a peak stretch out of range") }
        }
    }

    package var durationSeconds: Double
    private var intensityCodes: [UInt8]
    private var levelCodes: [UInt8]
    private var lowCodes: [UInt8]
    private var onsetRateCodes: [UInt8]
    package var beats: BeatGrid?
    public internal(set) var sections: [SongSection]
    package var peakStretches: [PeakStretch]
    package var character: SongCharacter
    /// The deep map (ADR 0274); nil in a map handed on before it is made, never in a stored one.
    package var deep: DeepMap?
    /// A map of the audio decoded so far while the rest of the file is fetched (ADR 0427): it
    /// ends at `durationSeconds`, where the decode had come to, not where the track does. It
    /// has no deep map, so it is never stored, and it isn't encoded.
    package var partial = false
    /// A stored map made by an older revision of the analysis, handed on while this revision's
    /// map is made (ADR 0436). It isn't encoded.
    package var stale = false
    /// The voice, drums and bass (ADR 0279); nil until they are read, and in a map whose
    /// reader failed.
    package var layers: SoundLayers? {
        didSet {
            precondition(
                layers?.fits(durationSeconds: durationSeconds) ?? true,
                "sound layers that fit their map")
            precondition(layers == nil || !layersFailed, "layers or a failed reader, not both")
        }
    }
    /// What SoundAnalysis names over the track (ADR 0310), read with the layers; nil until
    /// they are read, in a map whose reader failed, and for a track shorter than a window.
    package var sounds: SoundNames? {
        didSet {
            precondition(
                sounds?.fits(durationSeconds: durationSeconds) ?? true,
                "sound names that fit their map")
        }
    }
    /// The reader of the layers failed on this file, so they aren't read again at this
    /// revision; a map with neither this nor `layers` hasn't had them read yet.
    package var layersFailed = false {
        didSet {
            precondition(layers == nil || !layersFailed, "layers or a failed reader, not both")
        }
    }
    /// The times of the low band's peaks that can be beats, the ones `BeatGrid.find` fits a
    /// grid to, to `peakStep` seconds: what a grid from elsewhere is checked against for its
    /// phase (ADR 0301).
    package private(set) var lowPeaks: [Double]
    /// Music Understanding's beats where they keep a steady tempo on the low peaks' beat
    /// (ADR 0301); nil where it gave none that pass, or isn't there, or hasn't been read.
    var beatSpans: BeatSpans? {
        didSet {
            precondition(
                beatSpans?.fits(durationSeconds: durationSeconds) ?? true,
                "beat spans that fit their map")
        }
    }
    /// The low peaks' step, and the code of a gap with no peak at its end, the longest the
    /// 16 bits of a step hold.
    static let peakStep = 0.01
    static let peakGap = UInt16.max

    init(
        durationSeconds: Double, frames: [Frame], beats: BeatGrid?, sections: [SongSection],
        peakStretches: [PeakStretch] = [], character: SongCharacter, deep: DeepMap? = nil,
        lowPeaks: [Double] = []
    ) {
        precondition(
            frames.count == Self.frameCount(durationSeconds: durationSeconds),
            "a map has a frame for each tenth of a second")
        self.durationSeconds = durationSeconds
        intensityCodes = frames.map { Self.code($0.intensity) }
        levelCodes = frames.map { Self.code($0.level) }
        lowCodes = frames.map { Self.code($0.low) }
        onsetRateCodes = frames.map {
            precondition($0.onsetRate.isFinite, "a frame's onset rate is a number")
            return UInt8(min(255, max(0, ($0.onsetRate / Self.onsetRateStep).rounded())))
        }
        self.beats = beats
        self.sections = sections
        self.peakStretches = peakStretches
        self.character = character
        self.deep = deep
        precondition(
            zip(lowPeaks, lowPeaks.dropFirst()).allSatisfy { $0 <= $1 }
                && lowPeaks.allSatisfy { $0 >= 0 && $0 <= durationSeconds },
            "low peaks in order inside the track")
        self.lowPeaks = Self.decodePeaks(Self.encodePeaks(lowPeaks))
        if let deep {
            precondition(
                deep.fits(durationSeconds: durationSeconds), "a deep map that fits its map")
        }
        findMixRange()
    }

    static func frameCount(durationSeconds: Double) -> Int {
        max(1, Int((durationSeconds * framesPerSecond).rounded(.up)))
    }

    package var frameCount: Int { intensityCodes.count }

    package func frame(_ index: Int) -> Frame {
        Frame(
            intensity: Self.value(intensityCodes[index]), level: Self.value(levelCodes[index]),
            low: Self.value(lowCodes[index]),
            onsetRate: Float(onsetRateCodes[index]) * Self.onsetRateStep)
    }

    /// The frame `seconds` into the track falls in, the first or last outside it. A time that
    /// isn't a number gives the first frame: this is read on the draw path, which can't fail.
    package func frame(at seconds: Double) -> Frame {
        guard !seconds.isNaN else { return frame(0) }
        return frame(Int(min(max(seconds * Self.framesPerSecond, 0), Double(frameCount - 1))))
    }

    /// The frame `seconds` into the track falls in, its level and low bands averaged over the
    /// 3 s around it as the intensity's mix averages them: what a live measure starting there
    /// starts from, so it doesn't climb from silence.
    package func heard(at seconds: Double) -> Frame {
        var heard = frame(at: seconds)
        let center = Int(min(max(seconds * Self.framesPerSecond, 0), Double(frameCount - 1)))
        let radius = SongMapBuilder.smoothingRadius
        let frames = max(center - radius, 0)...min(center + radius, frameCount - 1)
        heard.level = frames.reduce(0) { $0 + frame($1).level } / Float(frames.count)
        heard.low = frames.reduce(0) { $0 + frame($1).low } / Float(frames.count)
        return heard
    }

    /// The section `seconds` into the track falls in, by its index.
    package func section(at seconds: Double) -> Int {
        sections.lastIndex { $0.startSeconds <= seconds } ?? 0
    }

    /// The bottom and top of the intensity's mix over the whole track, between which its
    /// intensity is scaled, so a live measure can be scaled the same way from its first second.
    /// Worked out once, where the map is made or decoded, off the main thread.
    package var mixRange: (lowest: Float, highest: Float) { (mixLowest, mixHighest) }
    private var mixLowest: Float = 0
    private var mixHighest: Float = 0

    private mutating func findMixRange() {
        let frames = (0..<frameCount).map(frame)
        let level = frames.map(\.level)
        let radius = SongMapBuilder.smoothingRadius
        let mix = SongMapBuilder.mixes(
            smoothLevel: centeredMean(level, radius: radius),
            smoothLow: centeredMean(frames.map(\.low), radius: radius),
            onsetRate: frames.map(\.onsetRate))
        (mixLowest, mixHighest) = SongMapBuilder.mixRange(mix, level: level)
    }

    private static func code(_ value: Float) -> UInt8 {
        precondition(value.isFinite, "a frame's value is a number")
        return UInt8(min(255, max(0, (value * 255).rounded())))
    }

    private static func value(_ code: UInt8) -> Float { Float(code) / 255 }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case durationSeconds, intensity, level, low, onsetRate, beats, sections, peakStretches
        case character, deep, layers, layersFailed, lowPeaks, beatSpans, sounds
    }

    /// `peaks`, in order from 0, as counts of `unit` seconds from the last, 16 bits each, a
    /// count too large for them carried by `peakGap`s.
    static func encodePeaks(_ peaks: [Double], step unit: Double = peakStep) -> Data {
        var codes: [UInt16] = []
        codes.reserveCapacity(peaks.count)
        var last = 0
        for peak in peaks {
            let at = Int((peak / unit).rounded())
            var step = at - last
            while step >= Int(peakGap) {
                codes.append(peakGap)
                step -= Int(peakGap)
            }
            codes.append(UInt16(step))
            last = at
        }
        return codes.withUnsafeBufferPointer { Data(buffer: $0) }
    }

    static func decodePeaks(_ data: Data, step unit: Double = peakStep) -> [Double] {
        var peaks: [Double] = []
        var at = 0
        for index in stride(from: 0, to: data.count - 1, by: 2) {
            let code =
                UInt16(data[data.startIndex + index])
                | UInt16(data[data.startIndex + index + 1]) << 8
            at += Int(code)
            if code != peakGap { peaks.append(Double(at) * unit) }
        }
        return peaks
    }

    public init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        durationSeconds = try container.decode(Double.self, forKey: .durationSeconds)
        guard durationSeconds.isFinite, durationSeconds > 0,
            durationSeconds * Self.framesPerSecond <= Double(Self.maximumFrames)
        else { throw invalidMap(decoder, "a length out of range") }
        let frames = Self.frameCount(durationSeconds: durationSeconds)
        func codes(_ key: CodingKeys) throws -> [UInt8] {
            let data = try container.decode(Data.self, forKey: key)
            guard data.count == frames else {
                throw invalidMap(
                    decoder, "\(data.count) frames of \(key.stringValue), not \(frames)")
            }
            return [UInt8](data)
        }
        intensityCodes = try codes(.intensity)
        levelCodes = try codes(.level)
        lowCodes = try codes(.low)
        onsetRateCodes = try codes(.onsetRate)
        beats = try container.decodeIfPresent(BeatGrid.self, forKey: .beats)
        sections = try container.decode([SongSection].self, forKey: .sections)
        peakStretches = try container.decode([PeakStretch].self, forKey: .peakStretches)
        character = try container.decode(SongCharacter.self, forKey: .character)
        deep = try container.decodeIfPresent(DeepMap.self, forKey: .deep)
        if let deep, !deep.fits(durationSeconds: durationSeconds) {
            throw invalidMap(decoder, "a deep map that doesn't fit its map")
        }
        layers = try container.decodeIfPresent(SoundLayers.self, forKey: .layers)
        if let layers, !layers.fits(durationSeconds: durationSeconds) {
            throw invalidMap(decoder, "sound layers that don't fit their map")
        }
        layersFailed = try container.decodeIfPresent(Bool.self, forKey: .layersFailed) ?? false
        let peakData = try container.decode(Data.self, forKey: .lowPeaks)
        guard peakData.count % 2 == 0 else { throw invalidMap(decoder, "a half low peak") }
        lowPeaks = Self.decodePeaks(peakData)
        if let last = lowPeaks.last, last > durationSeconds + Self.peakStep {
            throw invalidMap(decoder, "low peaks past the end")
        }
        beatSpans = try container.decodeIfPresent(BeatSpans.self, forKey: .beatSpans)
        if let beatSpans, !beatSpans.fits(durationSeconds: durationSeconds) {
            throw invalidMap(decoder, "beat spans that don't fit their map")
        }
        sounds = try container.decodeIfPresent(SoundNames.self, forKey: .sounds)
        if let sounds, !sounds.fits(durationSeconds: durationSeconds) {
            throw invalidMap(decoder, "sound names that don't fit their map")
        }
        if layersFailed, layers != nil {
            throw invalidMap(decoder, "sound layers beside a failed reader")
        }
        if let beats, beats.seconds(ofBeat: beats.count - 1) > durationSeconds {
            throw invalidMap(decoder, "beats past the end")
        }
        guard let first = sections.first, first.startSeconds == 0,
            sections.last?.endSeconds == durationSeconds,
            zip(sections, sections.dropFirst()).allSatisfy({ $0.endSeconds == $1.startSeconds })
        else { throw invalidMap(decoder, "sections that don't cover the track in order") }
        guard peakStretches.allSatisfy({ $0.endSeconds <= durationSeconds }),
            zip(peakStretches, peakStretches.dropFirst()).allSatisfy({
                $0.endSeconds <= $1.startSeconds
            })
        else { throw invalidMap(decoder, "peak stretches out of order or past the end") }
        for (index, section) in sections.enumerated() {
            if let earlier = section.returnOf, earlier >= index {
                throw invalidMap(decoder, "a section returning to one after it")
            }
        }
        for ranks in [sections.compactMap(\.dropRank), sections.compactMap(\.arrivalRank)] {
            guard ranks.sorted() == (0..<ranks.count).map({ $0 + 1 }) else {
                throw invalidMap(decoder, "ranks that aren't 1 to the number of those ranked")
            }
        }
        findMixRange()
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(durationSeconds, forKey: .durationSeconds)
        try container.encode(Data(intensityCodes), forKey: .intensity)
        try container.encode(Data(levelCodes), forKey: .level)
        try container.encode(Data(lowCodes), forKey: .low)
        try container.encode(Data(onsetRateCodes), forKey: .onsetRate)
        try container.encodeIfPresent(beats, forKey: .beats)
        try container.encode(sections, forKey: .sections)
        try container.encode(peakStretches, forKey: .peakStretches)
        try container.encode(character, forKey: .character)
        try container.encodeIfPresent(deep, forKey: .deep)
        try container.encodeIfPresent(layers, forKey: .layers)
        if layersFailed { try container.encode(true, forKey: .layersFailed) }
        try container.encode(Self.encodePeaks(lowPeaks), forKey: .lowPeaks)
        try container.encodeIfPresent(beatSpans, forKey: .beatSpans)
        try container.encodeIfPresent(sounds, forKey: .sounds)
    }
}

/// The error a part of a map that decodes but makes no sense throws.
func invalidMap(_ decoder: any Decoder, _ problem: String) -> DecodingError {
    .dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: problem))
}
