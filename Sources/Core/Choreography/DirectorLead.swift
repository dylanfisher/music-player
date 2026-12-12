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
        // The piano's own confidence, not the glints' weight, which Piano Notes scales; and
        // none before a note this track, when the piano has no hue to give.
        reports[.piano] = piano.struck ? piano.confidence : 0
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

    /// Steps the lead voice a frame of `dt` after the drivers heard `features`, logs who
    /// leads what when it changes, and steps the shape's, the orbs' and the place's follows
    /// of their leads, which the next step reads (`LeadChannels`), by `direction`'s events.
    mutating func stepLeads(
        _ features: LiveFeatures, _ direction: Direction, entered: Bool, began: Bool, dt: Float
    ) {
        let reports = leadReports(features)
        let starts = sectionStarts(entered: entered, began: began)
        if let line = leadVoice.step(reports, sectionStart: starts, dt: dt) { note(line) }
        let presence = colorist.layers.presence
        func target(_ channel: LeadVoice.Channel) -> Float? {
            leadVoice.lead(of: channel).flatMap { driver in
                driver == .layers ? presence.sum() / 4 : leadKey(driver, features)
            }
        }
        let targets = (target(.shape), target(.orbs), target(.place))
        leadChannels.step(
            voice: leadVoice, targets: targets, strength: hueLead.strength,
            busy: leadsStandDown(direction), onsetRate: intensity.onsetRate, dt: dt)
    }

    /// The key `driver` gives now, a MIDI number: the piano's strongest note struck last, the
    /// synth's motif's, the melody's; nil for a driver with no pitch or none heard.
    func leadKey(_ driver: LeadVoice.Driver, _ features: LiveFeatures) -> Float? {
        guard features.isTapped else { return nil }
        let key: Float? =
            switch driver {
            case .piano: piano.struck ? piano.key : nil
            case .motif: PitchMap.key(ofMotifFrequency: features.synth.motifFrequency)
            case .melody: melody.key
            case .key, .layers, .timbre: nil
            }
        // A key off the keyboard the analysis hears, or not a number, is no note: a follow
        // that took one would hold it for good.
        guard let key, key.isFinite else { return nil }
        let keys = LiveFeatures.noteKeys
        return Float(keys.lowerBound)...Float(keys.upperBound) ~= key ? key : nil
    }

    /// The pitch class cymatics shows (rule 12), 0 for C to 11 for B: the shape's lead's
    /// note, nil with no lead of the shape or no note heard. The octave isn't used: the twelve
    /// modes are indexed by the class alone.
    func shapeNote(_ features: LiveFeatures) -> Int? {
        guard let lead = leadVoice.lead(of: .shape), let key = leadKey(lead, features) else {
            return nil
        }
        return PitchMap.pitchClass(of: key)
    }

    /// Whether the director's own event holds the picture, so the leads' pulls stand down: a
    /// takeover or a macro-event, a drop's move closing in or framing its morph, or a burst's
    /// scatter, over `direction`'s burst seconds.
    func leadsStandDown(_ direction: Direction) -> Bool {
        takenOver || dropMoves.morphLeft > 0 || dropMoves.closing > 0.001
            || sinceBurst < direction.orchestrated.burstSeconds
    }

    /// The base hue through the lead voice, from `direction`'s wandered hue and colorist's
    /// frame, at the panel's Lead voice in `base`.
    mutating func leadHue(_ direction: Direction, base: TuningValues, dt: Float) -> Float {
        let color = direction.color
        let (pianoHue, melodyHue, keyHue) = (piano.hue, melody.hue, keyHue(color, base: base))
        return hueLead.step(
            wandered: direction.baseHue, color: color, voice: leadVoice,
            target: { driver in
                switch driver {
                case .piano: pianoHue
                case .melody: melodyHue
                case .key: keyHue
                case .timbre: Colorist.hue(warmth: color.warmth)
                case .layers, .motif: nil
                }
            }, strength: base.float(.leadVoice), dt: dt)
    }
}
