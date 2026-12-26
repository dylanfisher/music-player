import Analysis
import Foundation

/// Loud music never stays dark (ADR 0621). What dims the picture, a small body far off, a look's
/// lines over a dimmed body, a dark hue, a thin flock, each has its reason and none knows of the
/// others, so together they left a loud part nearly black for 5 to 35 s. This reads the light the
/// last frames drew, and where the part is loud and the picture has stayed dark for longer than a
/// hit's darkness lasts, it raises the light slowly until enough shows. It only ever raises, answers
/// no hit, and lets go in the rest before a drop. Under Intensity to light; at 0 there is none of it.
struct LoudLight {
    /// The mean light of a frame under which it is dark, and over which there is light to spare.
    static let dark: Float = 0.016
    static let ample: Float = 0.032
    /// How long the picture stays dark before the light rises: longer than a strobe's or a hit's.
    static let patience: Float = 0.7
    /// The stops a second it rises and falls by at a stop or more under or over, less when nearer,
    /// so it settles and doesn't pump; and the most it gives.
    static let rise: Float = 1.3
    static let fall: Float = 3
    static let most: Float = 1.4
    /// The level and the part's energy over which music counts as loud.
    static let levels: ClosedRange<Float> = 0.45...0.7
    static let energies: ClosedRange<Float> = 0.35...0.55
    /// How long the light and the level are averaged over.
    static let seconds: Float = 0.4

    /// The mean light of the last frame counted, nil for none (`Director.saw`).
    var seen: Float?
    /// The stops the light is raised by.
    private(set) var stops: Float = 0
    private var light: Float?
    private var level: Float = 0
    private var darkFor: Float = 0

    /// Steps by `dt` on music at `level` in a part of `energy`, 0 to 1 each; `rests` while the
    /// picture is meant to go down.
    mutating func step(level heard: Float, energy: Float, rests: Bool, lever: Float, dt: Float) {
        guard lever > 0, let seen, seen.isFinite else {
            self = LoudLight(seen: seen)
            return
        }
        guard dt > 0 else { return }
        let share = 1 - exp(-dt / Self.seconds)
        light = light.map { $0 + (seen - $0) * share } ?? seen
        level += (heard - level) * share
        let loud =
            rests
            ? 0
            : TrackCharacter.smooth(level, Self.levels)
                * TrackCharacter.smooth(energy, Self.energies)
        let shown = light ?? seen
        darkFor = shown < Self.dark ? darkFor + dt : 0
        let most = Self.most * loud * min(lever, 1)
        if stops > most {
            stops = max(stops - Self.fall * dt, most)
        } else if shown > Self.ample {
            stops = max(stops - Self.fall * min(log2(shown / Self.ample), 1) * dt, 0)
        } else if darkFor > Self.patience {
            let under = log2(Self.dark / max(shown, 1e-5))
            stops = min(stops + Self.rise * min(under + 0.2, 1) * dt, most)
        }
    }

    init(seen: Float? = nil) { self.seen = seen }
}

extension Director {
    /// Raises a loud part's light where the picture has stayed dark, after all that dims it. Out of
    /// line, so `step`'s frame stays small.
    @inline(never) mutating func stepLoudLight(
        _ direction: inout Direction, _ live: LiveFeatures, at position: Double?,
        _ base: TuningValues, _ dt: Float
    ) {
        loudLight.step(
            level: live.isTapped ? live.level : 0,
            energy: PartReading(plan: plan, position: position, live: intensity.value).energy,
            rests: isIdle || runUp.hush > 0 || build.value >= CameraCuts.preparing,
            lever: base.float(.intensityLight), dt: dt)
        if loudLight.stops > 0 { direction.light *= exp2(loudLight.stops) }
    }
}
