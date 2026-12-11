import Foundation
import StrictKeys

/// One part of a song as its map sees it (ADR 0249): where it starts and ends, what kind of
/// part it is, how intense it is, and whether it brings back an earlier part.
public struct SongSection: Sendable, Equatable, Codable {
    package enum Kind: String, Sendable, Codable, CaseIterable {
        /// The first part, quieter than what follows.
        case intro
        /// Rising across itself into a more intense part.
        case build
        /// Quieter than the parts on each side.
        case breakdown
        /// A rise into an intense part.
        case drop
        /// None of the others: a part that holds its level.
        case main
        /// The last part, quieter than the one before.
        case outro
    }

    package var startSeconds: Double
    package var endSeconds: Double
    package var kind: Kind
    /// The section's mean intensity, 0 to 1.
    package var intensity: Float
    /// How far the intensity rises into it: its first seconds over the quietest point since the
    /// music was last nearly as intense as this part; 0 when it was just before.
    package var rise: Float
    /// For a drop, its place among the track's drops by `rise`, 1 for the largest.
    package var dropRank: Int?
    /// For a section that isn't a drop but rises into a part well above the track's median
    /// intensity, as a swell of a calm track does, its place among those by `rise`, 1 for the
    /// largest. A drop is the same rise with hits and a jump, so it has no arrival rank.
    package var arrivalRank: Int?
    /// The earlier section whose band profile this one repeats, by its index.
    package var returnOf: Int?
    /// For a drop, the duration in seconds of a short quiet rest immediately before
    /// `startSeconds`, or `nil` when none precedes it.
    package var preDropRestSeconds: Double?

    enum CodingKeys: String, CodingKey, CaseIterable {
        case startSeconds, endSeconds, kind, intensity, rise, dropRank, arrivalRank, returnOf
        case preDropRestSeconds
    }

    init(
        startSeconds: Double, endSeconds: Double, kind: Kind, intensity: Float, rise: Float,
        dropRank: Int? = nil, arrivalRank: Int? = nil, returnOf: Int? = nil,
        preDropRestSeconds: Double? = nil
    ) {
        self.startSeconds = startSeconds
        self.endSeconds = endSeconds
        self.kind = kind
        self.intensity = intensity
        self.rise = rise
        self.dropRank = dropRank
        self.arrivalRank = arrivalRank
        self.returnOf = returnOf
        self.preDropRestSeconds = preDropRestSeconds
    }

    public init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        startSeconds = try container.decode(Double.self, forKey: .startSeconds)
        endSeconds = try container.decode(Double.self, forKey: .endSeconds)
        kind = try container.decode(Kind.self, forKey: .kind)
        intensity = try container.decode(Float.self, forKey: .intensity)
        rise = try container.decode(Float.self, forKey: .rise)
        dropRank = try container.decodeIfPresent(Int.self, forKey: .dropRank)
        arrivalRank = try container.decodeIfPresent(Int.self, forKey: .arrivalRank)
        returnOf = try container.decodeIfPresent(Int.self, forKey: .returnOf)
        preDropRestSeconds = try container.decodeIfPresent(Double.self, forKey: .preDropRestSeconds)
        guard startSeconds.isFinite, startSeconds >= 0, endSeconds.isFinite,
            endSeconds > startSeconds, (0...1).contains(intensity), (-1...1).contains(rise),
            (dropRank != nil) == (kind == .drop), dropRank.map({ $0 >= 1 }) ?? true,
            arrivalRank.map({ $0 >= 1 && kind != .drop }) ?? true,
            returnOf.map({ $0 >= 0 }) ?? true,
            preDropRestSeconds.map({
                $0.isFinite && $0 > 0 && $0 <= startSeconds && kind == .drop
            }) ?? true
        else { throw invalidMap(decoder, "a section out of range") }
    }
}
