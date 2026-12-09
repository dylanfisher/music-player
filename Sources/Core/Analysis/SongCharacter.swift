import Foundation
import StrictKeys

/// What kind of music a whole track is, each measure 0 to 1, from its map (ADR 0249): known
/// from the first second of playing, where the live measures take tens of seconds.
package struct SongCharacter: Sendable, Equatable, Codable {
    /// Few hits, no steady beat, a low level and little bass, as the visualizer's `Calm` scores
    /// a moment; here over the whole track, counting only hard onsets, since an ambient texture
    /// flickers with soft ones, and leaning on them and the beat more than on the level, since
    /// a loud drone is still calm.
    package var calm: Float
    /// Heavy low bands and dense hits in its intense parts, on a steady beat.
    package var hardness: Float
    /// How large its largest drop is.
    package var drops: Float
    /// How fast it goes: the tempo, and the hits a second.
    package var pace: Float

    /// The hits a second at which the music isn't calm at all, and `Calm`'s level and low bands
    /// that go from calm to not (ADR 0247).
    static let busyHits: Float = 3
    package static let quietLevel: ClosedRange<Float> = 0.55...0.8
    package static let quietLow: ClosedRange<Float> = 0.35...0.7
    /// The low bands and hits a second of the intense parts that go from soft to hard.
    static let hardLow: ClosedRange<Float> = 0.45...0.75
    static let hardHits: ClosedRange<Float> = 1...4
    /// The largest drop's rise that goes from none to one that matters most.
    static let dropRise: ClosedRange<Float> = 0.15...0.5
    /// The tempos and hits a second that go from slow to fast.
    static let paceBPM: ClosedRange<Float> = 70...180
    static let paceHits: ClosedRange<Float> = 0.25...5
    /// The intensity over which a frame is one of the intense parts.
    static let intenseFrom: Float = 0.5

    enum CodingKeys: String, CodingKey, CaseIterable {
        case calm, hardness, drops, pace
    }

    package init(calm: Float, hardness: Float, drops: Float, pace: Float) {
        self.calm = calm
        self.hardness = hardness
        self.drops = drops
        self.pace = pace
    }

    package init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        calm = try container.decode(Float.self, forKey: .calm)
        hardness = try container.decode(Float.self, forKey: .hardness)
        drops = try container.decode(Float.self, forKey: .drops)
        pace = try container.decode(Float.self, forKey: .pace)
        guard [calm, hardness, drops, pace].allSatisfy({ (0...1).contains($0) }) else {
            throw invalidMap(decoder, "a character measure out of range")
        }
    }

    /// The character of a track from its frames' level, low bands' mean, hits a second and
    /// intensity, its beat, its sections and its `calm`. Silent frames say nothing and are left
    /// out.
    init(
        level: [Float], low: [Float], hitRate: [Float], intensity: [Float], beats: BeatGrid?,
        sections: [SongSection], calm: Float
    ) {
        let heard = Self.heard(level)
        let locked: Float = beats.map { $0.confidence } ?? 0
        self.calm = calm
        let intense = heard.filter { intensity[$0] >= Self.intenseFrom }
        let loud = intense.isEmpty ? heard : intense
        hardness =
            0.3 * Self.smooth(Self.mean(low, loud), Self.hardLow)
            + 0.5 * Self.smooth(Self.mean(hitRate, loud), Self.hardHits) + 0.2 * locked
        drops = Self.smooth(
            sections.filter { $0.kind == .drop }.map(\.rise).max() ?? 0, Self.dropRise)
        let tempo = beats.map { Self.smooth(Float($0.bpm), Self.paceBPM) } ?? 0
        let rate = Self.mean(hitRate, heard)
        pace = 0.5 * locked * tempo + (1 - 0.5 * locked) * Self.smooth(rate, Self.paceHits)
    }

    /// The `calm` of a track from its frames' level, low bands' mean and hits a second, and its
    /// beat, which the sections need before the rest of the character.
    static func calm(level: [Float], low: [Float], hitRate: [Float], beats: BeatGrid?) -> Float {
        let heard = heard(level)
        let locked: Float = beats.map { $0.confidence } ?? 0
        let sparse = 1 - min(mean(hitRate, heard) / busyHits, 1)
        return 0.4 * sparse + 0.35 * (1 - locked)
            + 0.1 * (1 - smooth(mean(level, heard), quietLevel))
            + 0.15 * (1 - smooth(mean(low, heard), quietLow))
    }

    private static func heard(_ level: [Float]) -> [Int] {
        level.indices.filter { level[$0] >= IntensityMix.silentLevel }
    }

    private static func mean(_ values: [Float], _ frames: [Int]) -> Float {
        frames.isEmpty ? 0 : frames.reduce(0) { $0 + values[$1] } / Float(frames.count)
    }

    /// 0 at the range's bottom, 1 at its top, smooth between.
    static func smooth(_ x: Float, _ range: ClosedRange<Float>) -> Float {
        let t = min(max((x - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
        return t * t * (3 - 2 * t)
    }
}
