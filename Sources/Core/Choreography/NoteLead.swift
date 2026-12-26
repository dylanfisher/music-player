import Analysis

/// How far one struck instrument is all the music has, 0 to 1 (ADR 0593). The owner, on a solo
/// piano: "it's not clear how a piano note in a solo piano performance is impacting the
/// visualization". What the music has little else of leads: as the drums, the voice and the bass
/// go and the piano is alone, its notes' answers grow toward the main thing seen, and what the
/// drum tracker hears in its hammers is answered less, down to not at all. It eases over
/// `seconds`. Values in, values out.
struct NoteLead {
    /// The piano's own confidence, or the reading's share of a solo instrument, from which it
    /// may lead and at which it does.
    static let sure: ClosedRange<Float> = 0.25...0.6
    /// The strength of another layer from which the piano leads less, and at which not at all.
    static let others: ClosedRange<Float> = 0.08...0.35
    /// The track's hardness likewise: the map may miss the drums of hard music.
    static let hard: ClosedRange<Float> = 0.12...0.4
    static let seconds: Float = 1.5
    /// What is left of a drum's answer under which there is none.
    static let leastDrums: Float = 0.05

    private(set) var share: Float = 0
    /// What it leaves to the answers that aren't a piano's: the drums', and the chance of a
    /// macro-event or a staged impact, which move the whole body.
    var left: Float { 1 - share }

    /// How far a piano this sure, `piano`, is alone beside the strongest of the other layers,
    /// `beside`, in a track of `hardness`.
    static func alone(piano: Float, beside: Float, hardness: Float) -> Float {
        TrackCharacter.smooth(piano, sure) * (1 - TrackCharacter.smooth(beside, others))
            * (1 - TrackCharacter.smooth(hardness, hard))
    }

    mutating func step(toward target: Float, dt: Float) {
        guard dt > 0 else { return }
        share += (target - share) * SongCues.share(dt, Self.seconds)
        if target == 0, share < 1e-3 { share = 0 }
    }

    /// `drums` as they are answered: a piano's hammers read as toms, claps and snares.
    func heard(_ drums: DrumReading) -> DrumReading {
        guard share > 0 else { return drums }
        guard left > Self.leastDrums else { return .none }
        var heard = drums
        heard.kick *= left
        heard.snare *= left
        heard.hat *= left
        heard.tom *= left
        heard.clap *= left
        heard.kickConfidence *= left
        heard.snareConfidence *= left
        heard.hatConfidence *= left
        return heard
    }
}

extension Director {
    /// `live` as the director answers it at the map's `position`, nil with none: the drums less
    /// the more a piano alone leads (`NoteLead`).
    @inline(never) mutating func soloed(
        _ live: LiveFeatures, at position: Double?, dt: Float
    ) -> LiveFeatures {
        var beside: Float = 0
        if let position, let layers = plan?.map.layers {
            for layer in [layers.drums, layers.voice, layers.bass] {
                beside = max(beside, layer?.strength(at: position) ?? 0)
            }
        }
        let solo = plan?.reading.mix[.soloInstrument] ?? 0
        piano.lead.step(
            toward: NoteLead.alone(
                piano: max(piano.confidence, solo), beside: beside,
                hardness: character.traits.hardness), dt: dt)
        guard piano.lead.share > 0 else { return live }
        var heard = live
        heard.drums = piano.lead.heard(live.drums)
        return heard
    }

    /// Takes from `direction` what the grid's pulse and the low onsets gave the drums' answers
    /// while a piano leads alone: its notes are answered by the piano's own.
    func quietDrums(_ direction: inout Direction) {
        let left = piano.lead.left
        guard left < 1 else { return }
        direction.kickWave *= left
        direction.snareTwist *= left
        direction.shock *= left
    }
}
