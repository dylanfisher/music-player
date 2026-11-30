extension LibraryBrowser {
    /// The Discogs release the first selected track is tagged with, for Show Discography, in the
    /// track menu and as a command; nil for none, or when nothing is selected.
    public func firstSelectedRelease() throws -> Int? {
        try firstSelectedTrackID().flatMap { try index.discogsReleaseID(ofTrack: $0) }
    }

    /// The release the Show Discography command takes: `firstSelectedRelease`, else, with no row
    /// selected while a pane selection (a genre, artist or album) narrows the list, the release
    /// of the first track the table shows (ADR 0225). Never the unfiltered library's first.
    public func releaseOfSelection() throws -> Int? {
        if let release = try firstSelectedRelease() { return release }
        guard !showsTimeline, !model.filter.selections.isEmpty, let first = model.trackIDs.first
        else { return nil }
        return try index.discogsReleaseID(ofTrack: first)
    }
}
