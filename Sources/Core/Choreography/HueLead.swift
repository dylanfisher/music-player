/// The base hue through the lead voice (99u2, ADR 0271): one driver leads the hue, not the
/// key's pull, then the timbre's, then the melody's, one after another. The lead's hue (the
/// key's, the melody's note's, the piano's struck note's, the timbre's warmth's) takes the
/// base hue by the hue's owned share, the sum of the drivers' eased shares, times the panel's
/// Lead voice. A driver with no hue of its own, the element layers, holds the hue where it
/// is, its accents recoloring on top. The director's wanderers of the hue (its constant turn,
/// its wander and its jumps) act by `free`, so an owned hue stops wandering (rule 13).
///
/// The hue shown for the lead glides to the lead's over `LeadVoice.easeSeconds`, so a
/// handover, a new note or a lead that comes or goes moves the hue around the wheel and never
/// in one frame. At a Lead voice of 0 the hue is the old one, every pull applied one after
/// another, to the bit. Values in, values out.
struct HueLead: Equatable, Sendable {
    /// How far the director's wanderers of the hue act, 1 - Lead voice × the owned share.
    private(set) var free: Float = 1
    /// The hue the director gives before any lead: the panel's, turned, wandered and jumped.
    private(set) var wandered: Float = 0
    /// The lead's hue as shown, 0 to 1 around the wheel.
    private(set) var hue: Float = 0
    private var started = false

    /// The base hue for a frame of `dt`: `wandered` as the director gives it, `color` the
    /// colorist's frame, `voice` who leads, `target` a driver's hue, nil for one without its
    /// own, and `strength` the panel's Lead voice.
    mutating func step(
        wandered: Float, color: Colorist.Frame, voice: LeadVoice,
        target: (LeadVoice.Driver) -> Float?, strength: Float, dt: Float
    ) -> Float {
        self.wandered = wandered
        // The colorist's pulls go through the lead's share, so a Lead voice of 1 leaves none
        // outside it.
        var outside = color
        outside.keyPull *= 1 - strength
        outside.warmthPull *= 1 - strength
        let own = outside.pulled(wandered)
        let owned = strength * voice.owned(.hue)
        free = 1 - owned
        let goal = voice.lead(of: .hue).flatMap(target) ?? own
        if !started {
            hue = goal
            started = true
        }
        hue = KeyHue.glide(hue, toward: goal, share: SongCues.share(dt, LeadVoice.easeSeconds))
        guard owned > 0 else { return own }
        return KeyHue.glide(own, toward: hue, share: owned)
    }
}
