import Analysis
import Foundation

/// The lead voice's side of `Director` (99u2), apart so the director's step stays short.
extension Director {
    /// Whether a section starts this step: the map's section entered, or without one each
    /// `sectionBeats` of the beat clock.
    func sectionStarts(entered: Bool, began: Bool) -> Bool {
        entered || began && clock.beats % Self.sectionBeats == 0
    }

    /// The score's picks for the section the position is in while the director plans from the
    /// map (ADR 0347); none without one, where the lead voice chooses as the table orders.
    /// The part that leads by its claim comes before the score's pick, where what it `reports` is
    /// enough to have the channel or to keep it.
    func leadPicks(_ reports: LeadVoice.Reports = LeadVoice.Reports()) -> LeadVoice.Picks {
        guard wasPlanning, let plan else { return LeadVoice.Picks() }
        var picks = plan.score.leads[plan.section]
        if bassLead.leads { (picks[.shape], picks[.place]) = (.bass, .bass) }
        for channel in LeadVoice.Channel.allCases {
            let claimed = partLeads.drivers(of: channel).first {
                reports[$0] >= (leadVoice.lead(of: channel) == $0 ? $0.keep : $0.floor)
            }
            if let claimed { picks[channel] = claimed }
        }
        return picks
    }

    /// What each driver reports to the lead voice after this step heard `features`.
    func leadReports(_ features: LiveFeatures, at position: Double? = nil) -> LeadVoice.Reports {
        var reports = LeadVoice.Reports()
        // The piano's own confidence, not the glints' weight, which Piano Notes scales; and
        // none before a note this track, when the piano has no hue to give.
        reports[.piano] = piano.struck ? piano.confidence : 0
        reports[.motif] =
            features.isTapped ? max(features.synth.motifConfidence, partLeads.motif) : 0
        reports[.acid] = acidRise.leading
        reports[.melody] = max(melody.confidence, partLeads.line)
        reports[.riff] = trackers.riff.figureConfidence
        let swept = position.flatMap { plan?.map.deep?.sweep?.isPresent(at: $0) } == true
        reports[.sweep] =
            features.isTapped
            ? partLeads.claimed(
                features.sweep.confidence, trust: SweepReading.trust, by: [.synth, .bass],
                isBorneOut: swept) : 0
        reports[.key] = colorist.key.confidence
        // The layers recolor only over a kick (`Colorist.step`), so the kick gates them.
        let presence = colorist.layers.presence
        reports[.layers] = colorist.kick * max(presence.y, presence.z, presence.w)
        // A sound neither warm nor cool says nothing of the hue.
        reports[.timbre] = colorist.ramp * abs(2 * colorist.warmth - 1)
        reports[.accents] = trackers.pattern.confidence
        reports[.bass] = features.isTapped ? bassLead.pitched : 0
        reports[.voice] = features.isTapped ? partLeads.voice : 0
        reports[.surge] =
            trackers.surging
            ? partLeads.claimed(
                trackers.pattern.fourOnTheFloorConfidence, trust: DrumTracker.kickTrust,
                by: [.drums], isBorneOut: position != nil) : 0
        return reports
    }

    /// Steps the lead voice a frame of `dt` after the drivers heard `features`, logs who
    /// leads what when it changes, and steps the shape's, the orbs' and the place's follows
    /// of their leads, which the next step reads (`LeadChannels`), by `direction`'s events, and
    /// the melody's register at the map's `position`, nil with none (`LeadRegister`).
    mutating func stepLeads(
        _ features: LiveFeatures, _ direction: Direction, _ planned: SongPlan.Step,
        _ began: Bool, _ position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        stepPartLeads(features, at: position, base, dt)
        let reports = leadReports(features, at: position)
        let starts = sectionStarts(entered: planned.entered != nil, began: began)
        if let line = leadVoice.step(
            reports, sectionStart: starts, picks: leadPicks(reports), dt: dt)
        {
            note(line)
        }
        let presence = colorist.layers.presence
        func target(_ channel: LeadVoice.Channel) -> Float? {
            guard let driver = leadVoice.lead(of: channel) else { return nil }
            guard channel == .orbs else { return leadKey(driver, features) }
            return orbsTarget(driver, features, presence: presence)
        }
        let targets = (target(.shape), target(.orbs), target(.place))
        leadChannels.step(
            voice: leadVoice, targets: targets, strength: hueLead.strength,
            busy: leadsStandDown(direction), onsetRate: intensity.onsetRate, dt: dt)
        leadChannels.register.step(
            position == nil ? nil : plan?.map.deep?.register, at: position ?? 0, key: melody.key,
            voice: leadVoice, barSeconds: Float(Self.barBeats) * clock.beatSeconds, dt: dt)
        cuts.registerLean = hueLead.strength * leadChannels.register.camera
    }

    /// The orbs' value `driver` gives now, 0 to 1, which their paths' radius goes toward:
    /// the layers' share stacked up, the accent the drums' pattern expects at this sixteenth
    /// (the cycle's mean at a half), whole for a surge, and for a driver with a key, how high
    /// the key sits on `PitchMap`'s diagonal; nil with none heard.
    func orbsTarget(
        _ driver: LeadVoice.Driver, _ features: LiveFeatures, presence: SIMD4<Float>
    ) -> Float? {
        switch driver {
        case .layers: presence.sum() / 4
        case .accents: min(max(trackers.pattern.accent / 2, 0), 1)
        case .surge: 1
        case .piano, .motif, .acid, .melody, .riff, .sweep, .key, .timbre, .bass, .voice:
            leadKey(driver, features).map { (PitchMap.side(of: $0) + 1) / 2 }
        }
    }

    /// The key `driver` gives now, a MIDI number: the piano's strongest note struck last, the
    /// synth's motif's, the melody's, the melody's at the riff's last change, the sweep's
    /// resonance, the bass's note as it is written; nil for a driver with no pitch or none heard.
    func leadKey(_ driver: LeadVoice.Driver, _ features: LiveFeatures) -> Float? {
        guard features.isTapped else { return nil }
        let key: Float? =
            switch driver {
            case .piano: piano.struck ? piano.key : nil
            case .motif: PitchMap.key(ofMotifFrequency: features.synth.motifFrequency)
            case .melody: melody.key
            case .riff: riffSteps.key
            case .sweep:
                features.sweep.resonanceHz > 0
                    ? PitchMap.key(ofFrequency: features.sweep.resonanceHz) : nil
            case .bass:
                features.sweep.bassHz > 0
                    ? BassLead.written + PitchMap.key(ofFrequency: features.sweep.bassHz) : nil
            case .voice: partLeads.voiceKey
            case .acid, .key, .layers, .accents, .surge, .timbre: nil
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
    /// frame, at the panel's Lead voice in `base`; slower in a slow build (`QuietBuild`).
    mutating func leadHue(
        _ direction: Direction, _ features: LiveFeatures, base: TuningValues, dt: Float
    ) -> Float {
        let color = direction.color
        // Under a scheme every pitch turns it the same way, less far.
        func pitched(_ hue: Float) -> Float {
            direction.scheme == nil
                ? hue
                : KeyHue.glide(
                    hue, toward: schemePlace.led(hue), share: base.float(.colorSchemes))
        }
        let (pianoHue, melodyHue) = (pitched(piano.hue), pitched(melody.hue))
        let keyHue = keyHue(color, base: base)
        let voiceHue = partLeads.voiceKey.map { pitched(PitchMap.hue(ofKey: $0)) }
        // Asked only while a synth's claim has the hue by its motif.
        let motifHue =
            leadVoice.lead(of: .hue) == .motif
            ? leadKey(.motif, features).map { pitched(PitchMap.hue(ofKey: $0)) } : nil
        let riffHue = riffSteps.key.map { pitched(PitchMap.hue(ofKey: $0)) }
        let led = hueLead.step(
            wandered: direction.baseHue, color: color, voice: leadVoice,
            target: { driver in
                switch driver {
                case .piano: pianoHue
                case .acid: color.hue(warmth: acidRise.open)
                case .melody: melodyHue
                case .riff: riffHue
                case .key: keyHue
                case .timbre: color.hue(warmth: color.warmth)
                case .voice: voiceHue
                case .motif: motifHue
                case .layers, .sweep, .accents, .surge, .bass: nil
                }
            }, strength: base.float(.leadVoice), reach: leadChannels.register.hueReach, dt: dt)
        return answerBudget.quiet.followed(led, dt: dt)
    }
}
