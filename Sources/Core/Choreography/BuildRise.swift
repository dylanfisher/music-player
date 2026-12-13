import Foundation

extension Director {
    /// The build's rise on `direction` (ADR 0325): Build Rise times the square root of how far
    /// into a build the flock is, the director's own build or the lead-in's from a drop
    /// reading, whichever is more, so it grows bar by bar toward the drop and is over half its
    /// end a third of the way in, where the build itself was under a fifth. Times one less the
    /// calm, so a long "build" on a calm track does next to nothing (rule 6), and given way to
    /// what holds the flock, so a drop's move lets it go at the hit. It eases in over a beat,
    /// so a build or a hold that jumps moves it smoothly (rule 4), and out over the lead-in's
    /// release, so the drop lets it go at the hit. Then the release, `BuildRelease`.
    mutating func stepRise(_ direction: inout Direction, base: TuningValues, dt: Float, beat: Float)
    {
        let built = max(build.value, leadIn.build.value)
        let open = 1 - min(max(heldShare(direction), 0), 1)
        rise.target = base.float(.buildRise) * built.squareRoot() * (1 - shown.calm) * open
        let beats = rise.target > rise.value ? 1 : DropLeadIn.releaseBeats
        rise.step(SongCues.share(dt, beats * beat))
        direction.rise = rise.value
        stepRelease(&direction, base: base, dt: dt, beat: beat)
    }

    /// The release on `direction`: Build Release times `BuildRelease`'s throw, none on a drop
    /// whose own burst starts no shock (a shockwave's front or a morph's form, which a throw
    /// would break), and given way to a shape or a field holding the flock. Not to a
    /// macro-event or the camera closing in: those are the drop's own move, which most drops
    /// hold the flock with from the hit, and the throw is the same event.
    private mutating func stepRelease(
        _ direction: inout Direction, base: TuningValues, dt: Float, beat: Float
    ) {
        if !direction.burstShock { release.stop() }
        let held = max(direction.look.shape.takeover, direction.field.weight)
        direction.release =
            base.float(.buildRelease) * release.step(dt: dt, beat: beat)
            * (1 - min(max(held, 0), 1))
    }
}

/// The build's release (ADR 0325): at a drop's burst, the rise the build had reached is carried
/// over the next beats as a throw outward, so the flock the build gathered is let go hard, and
/// a long build that gathered it more harder than a short one. It is the drop's own event: it
/// starts on the burst's frame, never on its own (rule 8). It comes in over the tenth of a
/// beat the rise lets go over, so the pull hands over to the throw, and eases out by
/// `beats` (rule 4).
struct BuildRelease {
    /// The beats it comes in over and the beats it lasts, ending eased.
    static let inBeats = DropLeadIn.releaseBeats
    static let beats: Float = 2

    /// The rise at the drop, and the beats since.
    private(set) var gathered: Float = 0
    private var since = Float.infinity

    /// A drop's burst, with the rise at its frame.
    mutating func start(gathered: Float) {
        self.gathered = max(gathered, 0)
        since = 0
    }

    mutating func stop() { since = .infinity }

    /// The throw after `dt` more seconds of beats `beat` seconds long: 0 to `gathered`.
    mutating func step(dt: Float, beat: Float) -> Float {
        guard since < Self.beats, beat > 0 else { return 0 }
        since += dt / beat
        if since < Self.inBeats {
            let into = since / Self.inBeats
            return gathered * into * into * (3 - 2 * into)
        }
        let out = min((since - Self.inBeats) / (Self.beats - Self.inBeats), 1)
        return gathered * (0.5 + 0.5 * cos(Float.pi * out))
    }
}
