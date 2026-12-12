import Analysis
import Foundation

/// What a track's reading sheet shows (ADR 0274): its spectrogram, its map, the live features
/// the director heard, the director's timeline run, and the owner's marks.
struct ReadingTrack {
    var id: String
    var title: String
    var spectrogram: ReadingSpectrogram
    var map: SongMap?
    /// The live features at `featuresPerSecond`.
    var features: [LiveFeatures]
    var featuresPerSecond: Double
    var run: DirectorTimeline.Run
    /// The trackers' readings a hop (ADR 0261), as `TrackerRun` maps the file.
    var trackers: [TrackerHop]
    /// The owner's marks on this track, in seconds.
    var marks: [Double]
    /// `SoundAnalysis`'s labels a second, from the last understanding run (99v0c3).
    var sounds: SoundScores? = nil
    /// Music Understanding's results, from the last run on macOS 27 (99v0c2).
    var music: MusicReading? = nil

    var durationSeconds: Double { spectrogram.durationSeconds }

    /// A bar, for the report's "near": four beats at the map's tempo, or at 120 BPM with none.
    var barSeconds: Double { 4 * (map?.beats?.beatSeconds ?? 0.5) }

    /// Where the map's sections start, but the first.
    var boundaries: [Double] { map?.sections.dropFirst().map(\.startSeconds) ?? [] }
}
