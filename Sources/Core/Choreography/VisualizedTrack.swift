/// The track playing, as the visualizer hears of it (ADR 0247): enough to start the director's
/// sense of the song over and to log it, and the genre and styles for the track's character
/// (ADR 0248). The App tier fills it from the now-playing model, since a feature imports no
/// other; the styles are the index's MOOD, where YATE writes a Discogs release's styles.
public struct VisualizedTrack: Equatable, Sendable {
    public var title: String
    public var artist: String?
    public var genre: String?
    public var styles: String?
    /// The file, which the app maps for the director (ADR 0249); nil for a stream.
    public var path: String?

    public init(
        title: String, artist: String?, genre: String?, styles: String? = nil,
        path: String? = nil
    ) {
        self.title = title
        self.artist = artist
        self.genre = genre
        self.styles = styles
        self.path = path
    }

    /// "Artist — Title (genre; styles)", with whichever the tags have.
    package var description: String {
        let tags = [genre, styles].compactMap { $0 }
        return [artist, title].compactMap { $0 }.joined(separator: " — ")
            + (tags.isEmpty ? "" : " (\(tags.joined(separator: "; ")))")
    }
}
