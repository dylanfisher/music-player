import Foundation

extension Direction {
    /// Lets the body out by `thrown`, 0 to 1, as deep as `reach`, beside the release there is:
    /// the larger is the release and decides the reach. As the other comes near it the reach
    /// deepens toward the deeper of the two, so one release passing another never jumps it. A
    /// whole body's release that is the larger is as it is alone.
    mutating func letOut(_ thrown: Float, reach: Float = 1) {
        let (most, least) = (max(thrown, release), min(thrown, release))
        guard most > 0 else { return }
        let own = thrown > release ? reach : releaseReach
        let near = max(least, 0) / most
        let share = near * near * (3 - 2 * near)
        releaseReach = own + (max(reach, releaseReach) - own) * share
        release = most
    }
}

extension Director {
    /// The build's rise on `direction` (ADR 0325): Build Rise times the square root of how far
    /// into a build the flock is, the director's own build, the lead-in's from a drop
    /// reading or the drums' about to come in (`DrumEntrance`), whichever is more, so it
    /// grows bar by bar toward the drop and is over half its
    /// end a third of the way in, where the build itself was under a fifth. Times one less the
    /// calm, so a long "build" on a calm track does next to nothing (rule 6), and given way to
    /// what holds the flock, so a drop's move lets it go at the hit. It eases in over a beat,
    /// so a build or a hold that jumps moves it smoothly (rule 4), and out over the lead-in's
    /// release, so the drop lets it go at the hit. A field takeover holds only
    /// `1 - underField` of it (ADR 0358): the haze is the whole frame for phrases, and a build
    /// under it showed nothing. `wound` is the same rise given way to all but the field, which
    /// winds the haze's own motion up (`Ambience`) and is what the drop throws. Then the
    /// release, `BuildRelease`.
    mutating func stepRise(_ direction: inout Direction, base: TuningValues, dt: Float, beat: Float)
    {
        let gathered = entranceAnswer.kit.lead.value * DrumEntrance.leadBuild
        // On a comeback's beat the build it drew the body in by is let go, as at a drop.
        let built = max(
            entranceAnswer.kit.letsGo ? 0 : build.value, leadIn.build.value,
            gathered * base.float(.entranceAnswer))
        let rising = base.float(.buildRise) * built.squareRoot() * (1 - shown.calm)
        let held = heldShare(direction, field: 1 - Self.underField)
        rise.target = rising * (1 - min(max(held, 0), 1))
        wound.target = rising * (1 - min(max(heldShare(direction, field: 0), 0), 1))
        func ease(_ eased: inout Eased) {
            let beats = eased.target > eased.value ? 1 : DropLeadIn.releaseBeats
            eased.step(SongCues.share(dt, beats * beat))
        }
        ease(&rise)
        ease(&wound)
        direction.rise = rise.value
        release.hold(rise: wound.value, dt: dt, beat: beat)
        stepRelease(&direction, base: base, dt: dt, beat: beat)
    }

    /// The share of the build's rise a field takeover lets through (ADR 0358), a share of
    /// Build Rise, which drives it.
    static let underField: Float = 0.3

    /// The release on `direction`: Build Release times `BuildRelease`'s throw, none on a drop
    /// whose own burst starts no shock (a shockwave's front or a morph's form, which a throw
    /// would break), and given way to a shape holding the flock. Not to a field takeover,
    /// whose haze the throw lets go outward for its beats (ADR 0358), nor to a macro-event or
    /// the camera closing in: those are the drop's own move, which most drops hold the flock
    /// with from the hit, and the throw is the same event.
    private mutating func stepRelease(
        _ direction: inout Direction, base: TuningValues, dt: Float, beat: Float
    ) {
        if !direction.burstShock { release.stop() }
        direction.release =
            base.float(.buildRelease) * release.step(dt: dt, beat: beat)
            * (1 - min(max(direction.look.shape.takeover, 0), 1))
    }
}

/// The build's release (ADR 0325): at a drop's burst, the rise the build had reached is carried
/// over the next beats as a throw outward, so the flock the build gathered is let go hard, and
/// a long build that gathered it more harder than a short one. It is the drop's own event: it
/// starts on the burst's frame, never on its own (rule 8). It comes in over the tenth of a
/// beat the rise lets go over, so the pull hands over to the throw, and eases out by
/// `beats` (rule 4). The rise it throws is the build's peak, held through a stop of up to
/// `holdBeats` before the drop: a stop zeroes the build, and the rise with it, a beat or two
/// before the hit, which left a drop after a stop nothing to throw.
struct BuildRelease {
    /// The beats it comes in over and the beats it lasts, ending eased.
    static let inBeats = DropLeadIn.releaseBeats
    static let beats: Float = 2

    /// How long the build's peak is held after the rise falls from it, in beats, about a bar,
    /// and the beats it then eases down to the rise over.
    static let holdBeats: Float = 4
    static let letGoBeats: Float = 1

    /// The rise at the drop, and the beats since.
    private(set) var gathered: Float = 0
    private var since = Float.infinity
    /// The build's peak as held: the rise's most, held `holdBeats` after the rise falls from
    /// it, then eased down to the rise.
    private(set) var held: Float = 0
    private var peak: Float = 0
    private var sincePeak: Float = 0

    /// Follows the rise for a frame `dt` seconds long, in beats `beat` seconds long. While a
    /// throw runs it holds nothing, so the rise letting go after the drop is not thrown again.
    mutating func hold(rise: Float, dt: Float, beat: Float) {
        guard since >= Self.beats, rise < peak else {
            let rise = since < Self.beats ? 0 : rise
            (peak, held, sincePeak) = (rise, rise, 0)
            return
        }
        if beat > 0 { sincePeak += dt / beat }
        let out = min(max((sincePeak - Self.holdBeats) / Self.letGoBeats, 0), 1)
        held = peak + (rise - peak) * out * out * (3 - 2 * out)
        // Let go, the peak follows the rise down.
        if out >= 1 { peak = rise }
    }

    /// A drop's burst, with the rise at its frame: it throws that or the held peak, whichever
    /// is more, and the peak is spent.
    mutating func start(gathered: Float) {
        self.gathered = max(gathered, held, 0)
        since = 0
        (peak, held, sincePeak) = (0, 0, 0)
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
