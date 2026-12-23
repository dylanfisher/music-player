import Analysis

/// What kind of music a track is, for what there is to understand in it (99v0d, ADR 0311): a
/// mix of a few kinds, each with a weight, or the general reading where nothing says enough.
/// Read from four sources, each with a confidence: the tags (`GenreFamily`), what SoundAnalysis
/// names over the file (`SongMap.sounds`), the deep map's bars, and the character the map
/// measured. Only the names tell a rock song from an ambient track: on the corpus both have no
/// bars and read `noPulse` throughout. One table, `Kind.row`, so a new way of reading is a row.
/// Values in, values out: the same map and tags give the same reading.
package struct TrackReading: Equatable, Sendable {
    package enum Kind: String, CaseIterable, Codable, Sendable {
        case dance, breaksAndBass, ambient, songs, classical, jazzAndLive, soloInstrument

        /// The kind's row: the parts it names, what counts as an event in it, the values
        /// that matter, and whether its drops lead, prepared longer and hit harder.
        var row: Row {
            switch self {
            case .dance:
                Row(
                    parts: [.build, .drop, .breakdown], events: [.layerIn, .layerOut, .drop],
                    values: [.grid, .longPhrases], dropLed: false)
            case .breaksAndBass:
                Row(
                    parts: [.drop, .rest], events: [.drop, .wobble], values: [.halfTime],
                    dropLed: true)
            case .ambient:
                Row(
                    parts: [.drift, .swell], events: [.rareEvent], values: [.texture, .harmony],
                    dropLed: false)
            case .songs:
                Row(
                    parts: [.verse, .refrain, .bridge, .solo], events: [.voiceIn, .solo],
                    values: [.repetition, .voice], dropLed: false)
            case .classical:
                Row(
                    parts: [.phrase], events: [.familyIn, .pause],
                    values: [.dynamics, .breathingTempo], dropLed: false)
            case .jazzAndLive:
                Row(
                    parts: [.head, .solo], events: [.soloist, .applause], values: [.swing],
                    dropLed: false)
            case .soloInstrument:
                Row(parts: [.phrase], events: [.note], values: [.register], dropLed: false)
            }
        }

        /// The kind `family` names.
        init(_ family: GenreFamily) {
            switch family {
            case .ambient, .downtempo: self = .ambient
            case .house, .techno, .hardTechno, .trance: self = .dance
            case .drumAndBass, .dubstep: self = .breaksAndBass
            case .rock, .metal, .pop: self = .songs
            case .jazz: self = .jazzAndLive
            case .classical: self = .classical
            }
        }
    }

    /// A row of the table. The score (99v0e) reads the parts, events and values.
    struct Row: Equatable {
        var parts: [Part]
        var events: [Event]
        var values: [Value]
        var dropLed: Bool
    }

    /// The parts a kind names, beside `SongSection.Kind`'s, which the map finds.
    enum Part {
        case build, drop, breakdown, rest, drift, swell, verse, refrain, bridge, solo, phrase, head
    }
    /// What counts as an event: a layer, the voice or a family of instruments coming in.
    enum Event {
        case layerIn, layerOut, drop, wobble, rareEvent, voiceIn, solo, familyIn, pause
        case soloist, applause, note
    }
    /// The values that matter: `longPhrases` are of 16 and 32 bars, `halfTime` against the
    /// tempo.
    enum Value {
        case grid, longPhrases, halfTime, texture, harmony, repetition, voice, dynamics
        case breathingTempo, swing, register
    }

    package enum Source: String, CaseIterable, Sendable {
        case tags, sounds, deepMap, character
    }

    /// Each kind read and its weight, the weights summing to 1; empty for the general reading.
    package let mix: [Kind: Float]
    /// The largest share any kind had of the sources' evidence, before the mix was
    /// normalized: 0 for the general reading.
    package let confidence: Float
    /// The sources it was read from, each's confidence.
    package let sources: [Source: Float]

    /// How far the tags are trusted: a tag may be wrong, so the sound outvotes it.
    static let tagConfidence: Float = 0.5
    /// How far the names are trusted, and the character.
    static let soundConfidence: Float = 0.8
    static let characterConfidence: Float = 0.3
    /// The share of the evidence a kind needs to be in the mix.
    static let leastShare: Float = 0.2
    /// The share of the mix of drop-led kinds from which the track's drops lead.
    static let dropLedShare: Float = 0.5

    /// The reading of `map`, a track whose tags named `families`.
    package init(map: SongMap, families: [GenreFamily]) {
        var evidence: [(Source, Float, [Kind: Float])] = []
        if !families.isEmpty {
            let share = 1 / Float(families.count)
            evidence.append(
                (
                    .tags, Self.tagConfidence,
                    families.reduce(into: [:]) { $0[Kind($1), default: 0] += share }
                ))
        }
        if let sounds = map.sounds {
            evidence.append((.sounds, Self.soundConfidence, Self.read(sounds)))
        }
        if let bars = map.beat.mainBars, bars.meterConfidence >= SongPlan.Phrases.leastMeter {
            let breaks = max(bars.halfTimeFeel, bars.doubledByMids)
            evidence.append(
                (.deepMap, bars.meterConfidence, [.breaksAndBass: breaks, .dance: 1 - breaks]))
        }
        let character = map.character
        evidence.append(
            (
                .character, Self.characterConfidence,
                [.ambient: character.calm * (1 - character.pace)]
            ))
        let total = evidence.reduce(0) { $0 + $1.1 }
        var shares: [Kind: Float] = [:]
        for (_, confidence, kinds) in evidence {
            for (kind, weight) in kinds { shares[kind, default: 0] += confidence * weight / total }
        }
        let kept = shares.filter { $0.value >= Self.leastShare }
        let sum = kept.values.reduce(0, +)
        mix = kept.mapValues { $0 / sum }
        confidence = kept.values.max() ?? 0
        sources = Dictionary(uniqueKeysWithValues: evidence.map { ($0.0, $0.1) })
    }

    /// What the names say of each kind, 0 to 1, from the shares of the track's seconds each
    /// group of labels is heard in. Nothing in them tells breaks from other drums.
    static func read(_ sounds: SoundNames) -> [Kind: Float] {
        let voice = sounds.heardShare(SoundLabels.voice)
        let drums = sounds.heardShare(SoundLabels.drums)
        let strings = sounds.heardShare(SoundLabels.strings)
        let piano = sounds.heardShare(SoundLabels.piano)
        let band = sounds.heardShare(SoundLabels.jazzBand)
        let guitar = sounds.heardShare(SoundLabels.electricGuitar)
        let synth = sounds.heardShare(SoundLabels.synthesizer)
        let crowd = sounds.heardShare(SoundLabels.crowd)
        return [
            .songs: voice * max(drums, guitar),
            .classical: strings * (1 - drums),
            .soloInstrument: piano * (1 - drums) * (1 - voice) * (1 - strings),
            .jazzAndLive: max(band, crowd),
            .dance: synth * drums * (1 - voice),
            .ambient:
                (1 - drums) * (1 - voice) * (1 - piano) * (1 - strings) * (1 - band) * (1 - crowd),
        ]
    }

    /// The general reading's name.
    package static let general = "general"

    /// The kind with the largest weight, nil for the general reading; the table's order
    /// breaks a tie.
    package var top: Kind? {
        Kind.allCases.filter { mix[$0] != nil }.max { mix[$0]! < mix[$1]! }
    }

    /// Whether the kinds whose drops lead hold `dropLedShare` of the mix.
    var dropLed: Bool {
        mix.filter(\.key.row.dropLed).values.reduce(0, +) >= Self.dropLedShare
    }

    /// "dance 0.62, songs 0.38 (0.41; tags, sounds, deep map)", or "general (…)", for the log.
    package var summary: String {
        let kinds =
            mix.isEmpty
            ? Self.general
            : Kind.allCases.compactMap { kind in
                mix[kind].map { "\(kind.rawValue) \(String(format: "%.2f", $0))" }
            }.joined(separator: ", ")
        let from = Source.allCases.filter { sources[$0] != nil }.map(\.rawValue)
        return "\(kinds) (\(String(format: "%.2f", confidence)); \(from.joined(separator: ", ")))"
    }
}
