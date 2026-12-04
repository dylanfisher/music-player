/// What the Media Keys section and the launch's question say of turning off the macOS service
/// that opens Apple Music from the Play key (ADR 0229).
public enum PlayKeySetting {
    public static let title = "Stop the Play Key from Opening Apple Music"
    public static let summary =
        "With nothing playing, the Play key opens Apple Music. This turns off the macOS service"
        + " that opens it, from the next time you log in."
}
