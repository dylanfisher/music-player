/// How the camera moves for music this hard and calm (99v2d, ADR 0317): hard music cuts in
/// beat-locked sequences, medium music turns on its phrases and jumps only at a section's
/// start, calm music never jumps and drifts on one continuous path. The one definition of the
/// three, from the thresholds that exist: calm from `LookDirector.calmLooks`, hard from
/// `CameraCuts.cuts`, medium what is neither.
enum CameraTier: Int, Equatable {
    /// In order of how hard the camera moves.
    case calm, medium, hard

    /// How far past a threshold the music must go to leave the tier it is in, on either side
    /// of it, so a track that sits at a threshold doesn't flip between two tiers.
    static let band: Float = 0.05

    init(hardness: Float, calm: Float) {
        if calm >= LookDirector.calmLooks {
            self = .calm
        } else if CameraCuts.cuts(hardness: hardness, calm: calm) {
            self = .hard
        } else {
            self = .medium
        }
    }

    /// The tier for music this hard and calm, after this one: the music is read `band` toward
    /// this tier, so it stays unless it has gone `band` past the threshold it crossed.
    func next(hardness: Float, calm: Float) -> CameraTier {
        CameraTier(
            hardness: hardness + (self == .hard ? Self.band : -Self.band),
            calm: calm + (self == .calm ? Self.band : -Self.band))
    }

    /// Whether this tier moves the camera harder than `other`: calm, then medium, then hard.
    func isHarder(than other: CameraTier) -> Bool {
        rawValue > other.rawValue
    }
}
