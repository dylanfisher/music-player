import Analysis
import Foundation

/// The lead voice's side of `Director` (99u2), apart so the director's step stays short.
extension Director {
    /// Whether a section starts this step: the map's section entered, or without one each
    /// `sectionBeats` of the beat clock.
    func sectionStarts(entered: Bool, began: Bool) -> Bool {
        entered || began && clock.beats % Self.sectionBeats == 0
    }

    /// What each driver reports to the lead voice after this step heard `features`.
    func leadReports(_ features: LiveFeatures) -> LeadVoice.Reports {
        var reports = LeadVoice.Reports()
        reports[.piano] = piano.weight
        reports[.motif] = features.isTapped ? features.synth.motifConfidence : 0
        reports[.melody] = melody.confidence
        reports[.key] = colorist.key.confidence
        // The layers recolor only over a kick (`Colorist.step`), so the kick gates them.
        let presence = colorist.layers.presence
        reports[.layers] = colorist.kick * max(presence.y, presence.z, presence.w)
        // A sound neither warm nor cool says nothing of the hue.
        reports[.timbre] = colorist.ramp * abs(2 * colorist.warmth - 1)
        return reports
    }

    /// Steps the lead voice a frame of `dt` after the drivers heard `features`, and logs who
    /// leads what when it changes. It reads and logs only: no value of the step reads it.
    mutating func stepLeads(_ features: LiveFeatures, entered: Bool, began: Bool, dt: Float) {
        let reports = leadReports(features)
        let starts = sectionStarts(entered: entered, began: began)
        if let line = leadVoice.step(reports, sectionStart: starts, dt: dt) { note(line) }
    }
}
