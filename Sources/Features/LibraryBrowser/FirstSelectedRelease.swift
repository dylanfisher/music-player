extension LibraryBrowser {
    /// What Open on Discogs says when the first selected track has no release id.
    static let noReleaseIDText = "The selected track has no Discogs release ID"

    /// Open on Discogs: hands `open` the first selected track's Discogs release id and its
    /// master id, nil when it has none. Its menu item is on for any selection, since the ids
    /// are read here, not at each validation; a track with no release id beeps and says so in
    /// the status bar.
    public func openSelectedRelease(_ open: (_ release: Int, _ master: Int?) -> Void) {
        let failure = "couldn't read the selected track's Discogs IDs"
        let release: Int?
        let master: Int?
        do {
            guard let track = try firstSelectedTrackID() else { return }
            release = try index.discogsReleaseID(ofTrack: track)
            master = try index.discogsMasterID(ofTrack: track)
        } catch {
            reportCommand(failure, error)
            return
        }
        guard let release else {
            beep()
            return show(failure: Self.noReleaseIDText)
        }
        open(release, master)
    }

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
