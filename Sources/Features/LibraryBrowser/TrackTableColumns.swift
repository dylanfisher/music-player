import Settings

/// The track table's columns as the browser passes them on: to the app to save, and to the
/// timeline to show.
extension LibraryBrowser {
    /// Reports the track table's changed columns, which the timeline shows too until it has
    /// its own.
    func trackTableLayoutChanged(_ layout: TrackTableLayout) {
        tableLayoutChanged(layout)
        timeline.follow(layout)
    }

    /// Shows the timeline's own columns, saved after the user changed them there; until then
    /// it shows the track table's.
    public func showTimelineColumns(_ layout: TimelineLayout) { timeline.showOwn(layout) }
}
