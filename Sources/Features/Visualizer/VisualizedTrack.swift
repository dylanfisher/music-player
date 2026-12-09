/// The track playing, as the visualizer hears of it (ADR 0247): enough to start the director's
/// sense of the song over and to log it, and the genre for 99h's track character. The App tier
/// fills it from the now-playing model, since a feature imports no other.
public struct VisualizedTrack: Equatable, Sendable {
    public var title: String
    public var artist: String?
    public var genre: String?

    public init(title: String, artist: String?, genre: String?) {
        self.title = title
        self.artist = artist
        self.genre = genre
    }

    /// "Artist — Title (genre)", with whichever the tags have.
    var description: String {
        [artist, title].compactMap { $0 }.joined(separator: " — ")
            + (genre.map { " (\($0))" } ?? "")
    }
}
