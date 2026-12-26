import Analysis

/// The bass as a part that may lead (ADR 0635, plan entry 36): while it is the one with the most
/// claim (`PartClaims`) it is the budget's lead answer, so its notes keep their whole size and the
/// others leave it room by as much as it claims, never to nothing; and once it plays notes with a pitch
/// it takes the form's shape and place through `LeadVoice`, never the hue. A bass with no pitch to
/// read moves its mass alone. It hands over eased. Under Bass Lead, at 0 of which nothing changes,
/// and none with no map to tell. Values in, values out.
struct BassLead: Equatable {
    /// The semitones a bass is written over where it sounds, which keeps its lowest notes on
    /// `LiveFeatures.noteKeys`, as `PitchMap` reads every other lead's.
    static let written: Float = 12
    /// The share of a bar's 16ths sure of a pitch over which a bass has notes to follow.
    static let pitchedShare: ClosedRange<Float> = 0.05...0.25

    /// Whether the bass has the lead now.
    private(set) var leads = false
    /// How far it leads, 0 to Bass Lead, eased.
    private(set) var leading: Float = 0
    /// How far the others leave it room: how far it leads by how much it claims, eased.
    private(set) var room: Float = 0
    /// How far it leads with notes to follow, what it reports to the lead voice, eased.
    private(set) var pitched: Float = 0
    private var lever: Float = 0

    /// The share its own notes keep where the budget gives them `share`.
    func kept(_ share: Float) -> Float { 1 + min(lever, 1) * (share - 1) }

    /// Steps `dt` while the bass `leads` or not, its claim `claim` and the share of the bar's
    /// 16ths it is sure of a pitch in `sure`, under `lever`.
    mutating func step(leads: Bool, claim: Float, sure: Float, lever: Float, dt: Float) {
        guard lever > 0 else {
            self = BassLead()
            return
        }
        self.lever = lever
        self.leads = leads
        let ease = SongCues.share(dt, LeadVoice.easeSeconds)
        let whole = leads ? lever : 0
        leading += (whole - leading) * ease
        room += (whole * claim - room) * ease
        pitched += (whole * TrackCharacter.smooth(sure, Self.pitchedShare) - pitched) * ease
    }
}

extension Director {
    /// Steps the bass's lead (`BassLead`) and the other parts' (`PartLeads`) at the map's `position`,
    /// nil with none, and notes a lead that changes. Out of line, so `step`'s frame stays small.
    @inline(never) mutating func stepPartLeads(
        _ features: LiveFeatures, at position: Double?, _ base: TuningValues, _ dt: Float
    ) {
        let claims = position == nil || isIdle ? nil : plan?.partClaims
        let bar = position.flatMap { claims?.bar(at: $0) }
        let part = bar.flatMap { claims?.leads[$0] }
        var (claim, sure): (Float, Float) = (0, 0)
        if let claims, let bar {
            claim = claims.claims[bar][PartClaims.Part.bass.rawValue]
            sure = claims.sure[bar]
        }
        let (bassLed, led) = (bassLead.leads, partLeads.part)
        bassLead.step(
            leads: part == .bass, claim: claim, sure: sure, lever: base.float(.bassLead), dt: dt)
        let hue = leadVoice.lead(of: .hue)
        partLeads.step(
            part, pitchHz: features.isTapped ? features.vocal.open.pitchHz : 0,
            isSure: melody.confidence >= Melody.clear,
            plays: features.isTapped && features.synth.motifConfidence >= Melody.clear,
            hasHue: hue.map { partLeads.drivers(of: .hue).contains($0) } == true,
            lever: base.float(.partLeads), dt: dt)
        if partLeads.part != led {
            note("\(part.map { "\($0)" } ?? "no part") leads")
        } else if partLeads.lever == 0, bassLead.leads != bassLed {
            note(bassLead.leads ? "bass leads" : "bass gives up the lead")
        }
    }
}
