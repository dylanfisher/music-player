import Choreography
import Foundation
import Metadata

/// A real file as the app hands it to the visualizer, for the runs over real tracks.
enum RealTrack {
    /// The track from the app's metadata reader.
    static func track(at url: URL) throws -> VisualizedTrack {
        let tags = try readMetadata(at: url).metadata.tags
        return VisualizedTrack(
            title: tags.title ?? url.lastPathComponent, artist: tags.artist, genre: tags.genre,
            styles: tags.mood)
    }

    /// The seed the app would give `track` at the epoch, so each track picks its own looks and
    /// a run picks the same ones every time.
    static func seed(_ track: VisualizedTrack) -> UInt32 {
        Director.seed(track, at: Date(timeIntervalSince1970: 0))
    }
}
