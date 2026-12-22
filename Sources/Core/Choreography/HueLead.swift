import Foundation

/// The base hue through the lead voice (99u2, ADR 0271): one driver leads the hue, not the
/// key's pull, then the timbre's, then the melody's, one after another. The lead's hue (the
/// key's, the melody's note's, the piano's struck note's, the timbre's warmth's) takes the
/// base hue by the hue's owned share, the sum of the drivers' eased shares, times the panel's
/// Lead voice. The director's own hue, its wanderers (its constant turn, its wander and its
/// jumps) and the colorist's pulls act by `free`, so an owned hue stops wandering (rule 13).
///
/// The hue shown for the lead glides to the lead's over `LeadVoice.easeSeconds`, so a
/// handover, a new note or a lead that comes or goes moves the hue around the wheel and never
/// in one frame. With no lead, or at a Lead voice of 0, the hue is the old one, every pull
/// applied one after another, to the bit. Values in, values out.
struct HueLead: Equatable, Sendable {
    /// How far the director's own hue acts, its wanderers and the colorist's pulls,
    /// 1 - Lead voice × the owned share.
    private(set) var free: Float = 1
    /// The hue the director gives before any lead: the panel's, turned, wandered and jumped.
    private(set) var wandered: Float = 0
    /// The lead's hue as shown, 0 to 1 around the wheel.
    private(set) var hue: Float = 0
    /// The panel's Lead voice as the hue takes it, eased over `LeadVoice.easeSeconds`, so a
    /// move of the slider moves no hue in one frame.
    private(set) var strength: Float = 0
    private var started = false

    /// The base hue for a frame of `dt`: `wandered` as the director gives it, `color` the
    /// colorist's frame, `voice` who leads, `target` a driver's hue, nil for one without its
    /// own, `panel` the panel's Lead voice, and `reach` the share of its pull the lead takes
    /// (`LeadRegister.hueReach`).
    mutating func step(
        wandered: Float, color: Colorist.Frame, voice: LeadVoice,
        target: (LeadVoice.Driver) -> Float?, strength panel: Float,
        reach: Float = 1, dt: Float
    ) -> Float {
        self.wandered = wandered
        let ease = SongCues.share(dt, LeadVoice.easeSeconds)
        strength = started ? strength + (panel - strength) * ease : panel
        let owned = strength * voice.owned(.hue) * reach
        free = 1 - owned
        // The colorist's pulls are the director's own, so while a lead owns the hue only the
        // lead pulls it, and with none the old pulls are whole.
        var outside = color
        outside.keyPull *= free
        outside.warmthPull *= free
        let own = outside.pulled(wandered)
        let goal = voice.lead(of: .hue).flatMap(target) ?? own
        if !started {
            hue = goal
            started = true
        }
        hue = KeyHue.glide(hue, toward: goal, share: ease)
        guard owned > 0 else { return own }
        // Mixed as points on the wheel, not along the shorter way between the two hues, which
        // flips where they are opposite and would move a share of a turn in one frame.
        let (from, to) = (2 * Float.pi * own, 2 * Float.pi * hue)
        let mixed =
            atan2(
                (1 - owned) * sin(from) + owned * sin(to),
                (1 - owned) * cos(from) + owned * cos(to)) / (2 * .pi)
        return mixed - mixed.rounded(.down)
    }
}
