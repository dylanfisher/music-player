import simd

/// Brings a composition's place in where it leaves the body cut off by the frame's edge with next
/// to nothing else in the picture (ADR 0523). The place is drawn before the body is there, for a
/// ball of the flock's reach, and holds until the look changes, while the densest part of an uneven
/// body may lie further out still. So the last count says where that part is on the frame, how much
/// of the flock is off the frame and how much of the frame is lit, and the longer they stay so, the
/// more the place gives: one slow move, which ends where the body is in the picture and still well
/// off the center. A body whole in the frame, however small and far out, and a frame with something
/// in the rest of it keep their place. It answers no hit.
struct PlaceEase {
    /// How far off the frame's center, in frame halves either way, the densest part may stay, and
    /// how much further out it must be for the time to count.
    static let rest: Float = 0.4
    static let past: Float = 0.08
    /// The share of the frame's cells lit under which the rest is empty, and over which it isn't.
    static let lit: ClosedRange<Float> = 0.2...0.35
    /// The share of the flock off the frame at which the body starts to count as cut off, and at which
    /// it does wholly.
    static let cut: ClosedRange<Float> = 0.01...0.05
    /// The seconds the frame has stayed so over which the place starts to give.
    static let waits: ClosedRange<Float> = 2...9
    /// How long the place takes to come in, the fastest it moves, in frame halves a second, and how
    /// long it takes to gather that speed.
    static let seconds: Float = 3
    static let fastest: Float = 0.06
    static let gathers: Float = 1.5
    /// The furthest it moves the place, in frame halves.
    static let most: Float = 0.6

    /// What the place is moved by, in frame halves.
    private(set) var shift = SIMD2<Float>.zero
    private var speed = SIMD2<Float>.zero
    private var held: Float = 0

    /// Steps the shift for the densest part at `dense` on a frame `lit` of whose cells are lit, with
    /// `outside` of the flock off it; no `dense`, where nothing was counted, lets it come to rest.
    mutating func step(dense: SIMD2<Float>?, lit: Float, outside: Float, dt: Float) {
        guard dt > 0 else { return }
        let dense = dense ?? .zero
        let over =
            dense - simd_clamp(dense, SIMD2(repeating: -Self.rest), SIMD2(repeating: Self.rest))
        let needs =
            (1 - TrackCharacter.smooth(lit, Self.lit)) * TrackCharacter.smooth(outside, Self.cut)
        let isCut = simd_length(over) > Self.past && needs > 0
        held = min(max(held + (isCut ? dt : -dt), 0), Self.waits.upperBound)
        var wanted = -over * needs * TrackCharacter.smooth(held, Self.waits) / Self.seconds
        wanted *= min(1, Self.fastest / max(simd_length(wanted), 1e-6))
        if simd_length(shift) > Self.most, simd_dot(shift, wanted) > 0 { wanted = .zero }
        speed += (wanted - speed) * SongCues.share(dt, Self.gathers)
        shift += speed * dt
    }
}
