import Analysis
import Foundation

/// What a track's reading sheet shows (ADR 0274): its spectrogram, its map, the live features
/// the director heard, the director's timeline run, and the owner's marks.
struct ReadingTrack {
    var id: String
    var title: String
    var spectrogram: ReadingSpectrogram
    var map: SongMap?
    /// The map's parts the Tools can't read through its `package` surface, from its JSON.
    var extras: MapExtras
    /// The live features at `featuresPerSecond`.
    var features: [LiveFeatures]
    var featuresPerSecond: Double
    var run: DirectorTimeline.Run
    /// The owner's marks on this track, in seconds.
    var marks: [Double]

    var durationSeconds: Double { spectrogram.durationSeconds }

    /// A bar, for the report's "near": four beats at the map's tempo, or at 120 BPM with none.
    var barSeconds: Double { 4 * (map?.beats?.beatSeconds ?? 0.5) }

    /// Where the map's sections start, but the first.
    var boundaries: [Double] { map?.sections.dropFirst().map(\.startSeconds) ?? [] }
}

/// The parts of a map that its JSON holds and its `package` surface doesn't: the beat grid's
/// confidence, the peak stretches, and each section's return and rest before a drop. Read
/// leniently, so a map that grows (99v0c) still reads; a key it renames reads as missing.
struct MapExtras: Decodable {
    struct Beats: Decodable {
        var confidence: Float?
    }

    struct Stretch: Decodable {
        var startSeconds: Double
        var endSeconds: Double
        var peakIntensity: Float
    }

    struct Section: Decodable {
        var returnOf: Int?
        var preDropRestSeconds: Double?
    }

    var beats: Beats?
    var peakStretches: [Stretch]?
    var sections: [Section]?

    static let none = MapExtras(beats: nil, peakStretches: nil, sections: nil)

    static func of(_ map: SongMap?) throws -> MapExtras {
        guard let map else { return .none }
        return try JSONDecoder().decode(MapExtras.self, from: JSONEncoder().encode(map))
    }
}
