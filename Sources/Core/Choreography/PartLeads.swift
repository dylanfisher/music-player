import Analysis
import simd

/// Every part's lead by its claim (ADR 0635, plan entry 36 C), where the bass has `BassLead`. The
/// part that claims the most (`PartClaims`) is the budget's lead answer, whatever the loudness, and has
/// the hue, the shape and the place through `LeadVoice` wherever its own tracker is sure enough to be
/// followed: a voice by its own pitch, a synth by its motif, or on the hue by its acid line. A
/// filter's sweep under a synth or a bass that leads, and a kick that comes in under drums that do, may
/// have the orbs. What else would pull the hue yields to a part that has it (rule 12), and an instrument
/// that comes in fades as anything new does. Under Part Leads, at 0 of which nothing changes.
/// Values in, values out.
struct PartLeads: Equatable {
    /// How long a voice, a line or a synth's motif counts as heard after its last note, so that a rest in a phrase
    /// hands nothing over, and the seconds it comes in over.
    static let restSeconds: Float = 2
    static let pitchSeconds: Float = 0.3

    /// The part that leads, nil with none.
    private(set) var part: PartClaims.Part?
    /// How far each part leads, 0 to Part Leads, eased.
    private(set) var leading = [Float](repeating: 0, count: PartClaims.Part.count)
    /// The voice's key last heard, nil before the first.
    private(set) var voiceKey: Float?
    /// How far the voice, the line and the motif report themselves: how far each leads and is heard.
    var voice: Float { self[.voice] * voiced }
    var line: Float { self[.line] * lined }
    var motif: Float { self[.synth] * played }
    private var voiced: Float = 0
    private var lined: Float = 0
    private var played: Float = 0
    /// How far a part has the hue by its claim, 0 to Part Leads, eased.
    private(set) var hue: Float = 0
    /// Part Leads, as the last step read it.
    private(set) var lever: Float = 0

    subscript(part: PartClaims.Part) -> Float { leading[part.rawValue] }

    /// Steps `dt` while `part` leads, with the voice's `pitchHz`, 0 with none, whether the melody
    /// `isSure` and the motif `plays`, and whether a part `hasHue` by its claim, under `lever`.
    mutating func step(
        _ part: PartClaims.Part?, pitchHz: Float, isSure: Bool, plays: Bool, hasHue: Bool,
        lever: Float, dt: Float
    ) {
        guard lever > 0 else {
            self = PartLeads()
            return
        }
        (self.part, self.lever) = (part, lever)
        let ease = SongCues.share(dt, LeadVoice.easeSeconds)
        for index in leading.indices {
            leading[index] += ((index == part?.rawValue ? lever : 0) - leading[index]) * ease
        }
        hue += ((hasHue ? lever : 0) - hue) * ease
        if pitchHz > 0 { voiceKey = PitchMap.key(ofFrequency: pitchHz) }
        func hear(_ heard: inout Float, _ sounds: Bool) {
            heard +=
                ((sounds ? 1 : 0) - heard)
                * SongCues.share(dt, sounds ? Self.pitchSeconds : Self.restSeconds)
        }
        hear(&voiced, pitchHz > 0)
        hear(&lined, isSure)
        hear(&played, plays)
    }

    /// The budget's answer for the part that leads: none for the drums, of which the strongest leads,
    /// nor the piano, which has no answer of its own there.
    var answer: AnswerBudget.Answer? {
        switch part {
        case .voice: .voice
        case .line: .line
        case .synth: .acid
        case .bass, .piano, .drums, nil: nil
        }
    }

    /// The drivers of the lead voice the part that leads may have a channel by, the first that is
    /// sure of itself.
    func drivers(of channel: LeadVoice.Channel) -> [LeadVoice.Driver] {
        switch (part, channel) {
        case (.voice, .hue), (.voice, .shape), (.voice, .place): [.voice]
        case (.line, .hue), (.line, .shape), (.line, .place): [.melody]
        case (.piano, .hue), (.piano, .shape), (.piano, .place): [.piano]
        case (.synth, .hue): [.acid, .motif]
        case (.synth, .shape), (.synth, .place): [.motif]
        case (.synth, .orbs), (.bass, .orbs): [.sweep]
        case (.drums, .orbs): [.surge]
        default: []
        }
    }

    /// A live reading's confidence as a claim: capped at `trust` it could never lead, so where the
    /// parts it belongs to lead and the map bears it out, it counts as a share of the cap.
    func claimed(_ confidence: Float, trust: Float, by parts: [PartClaims.Part], isBorneOut: Bool)
        -> Float
    {
        guard lever > 0 else { return confidence }
        let led = isBorneOut ? parts.map { self[$0] }.max() ?? 0 : 0
        return confidence * (1 + led * (1 / trust - 1))
    }
}
