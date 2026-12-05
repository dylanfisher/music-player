/// The page Open on Discogs opens for a track or album: its master's, or its release's. A
/// release without a master opens its own either way.
public enum DiscogsPage: String, SettingChoice {
    case master, release

    public var title: String {
        switch self {
        case .master: "Master"
        case .release: "Release"
        }
    }
}

/// The title of every command and button that opens a Discogs page, and of the setting that
/// chooses which.
public let openOnDiscogsTitle = "Open on Discogs"
