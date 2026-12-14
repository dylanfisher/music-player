import Analysis

extension LeadVoice {
    /// The score's pick of a driver for each channel in a section (rule 12, ADR 0347), nil for
    /// none, where the lead voice chooses by its table's order as without a map. A pick goes
    /// first in the order: it leads where it is over its floor, at the section's start or
    /// once it comes over it in the section, and holds over its keep as any lead does. A step
    /// reads it without allocating.
    package struct Picks: Equatable, Sendable {
        /// Each channel's driver by its raw value, -1 for none.
        private var drivers = SIMD4<Int8>(repeating: -1)

        package init() {}

        subscript(channel: Channel) -> Driver? {
            get {
                drivers[channel.rawValue] < 0
                    ? nil : Driver(rawValue: Int(drivers[channel.rawValue]))
            }
            set { drivers[channel.rawValue] = Int8(newValue?.rawValue ?? -1) }
        }

        /// "hue key · shape melody · orbs none · place melody", for the log and the sheet.
        package var description: String {
            Channel.allCases.map { "\($0.label) \(self[$0]?.label ?? LeadVoice.ownLabel)" }
                .joined(separator: " · ")
        }
    }
}

/// Who the score asks to lead each channel in each section (99v0e, ADR 0347): from what the
/// map hears in the section (the piano, the voice and the synthesizer SoundAnalysis names, the
/// drums it names or the layers time, the deep map's key), what the track's kinds value
/// (`TrackReading.Row.values`) and the section's role. A section that brings an earlier one's
/// look back brings its leads back too. Where two drivers are heard about as well, the
/// section's own stream draws one, so two tracks alike may differ.
extension Score {
    /// What the map hears over a stretch, each 0 to 1.
    struct Heard: Equatable {
        var piano: Float = 0
        var voice: Float = 0
        var synth: Float = 0
        var drums: Float = 0
        /// How sure the deep map is of the key at the stretch's middle.
        var key: Float = 0
    }

    /// The evidence a driver needs to be picked.
    static let leastHeard: Float = 0.3
    /// How far under the most heard a driver may be and still be drawn with it.
    static let nearHeard: Float = 0.1
    /// What a kind's value, at its whole share of the reading, or the section's role adds.
    static let valueWeight: Float = 0.25
    static let roleWeight: Float = 0.25
    /// The timbre's weight on the hue, which every sound has, under `leastHeard`: the warmth is
    /// picked only where the kinds value the texture or the section is calm.
    static let timbreHeard: Float = 0.15
    /// The salt of a section's lead stream, apart from its look stream (ADR 0312), so a draw
    /// here moves no look.
    static let leadSalt: UInt32 = 0x0347_1EAD

    /// What `map` hears from `start` to `end`.
    static func heard(_ map: SongMap, from start: Double, to end: Double) -> Heard {
        let span = start..<max(end, start + 1)
        func present(_ layer: SoundLayers.Layer?) -> Float {
            guard let layer else { return 0 }
            let inside = layer.present.reduce(0.0) { sum, stretch in
                sum
                    + max(
                        0,
                        min(stretch.endSeconds, span.upperBound)
                            - max(stretch.startSeconds, span.lowerBound))
            }
            return Float(inside / (span.upperBound - span.lowerBound))
        }
        let sounds = map.sounds
        func named(_ labels: [String]) -> Float { sounds?.heardShare(labels, in: span) ?? 0 }
        let middle = (span.lowerBound + span.upperBound) / 2
        return Heard(
            piano: named(SoundLabels.piano),
            voice: max(named(SoundLabels.voice), present(map.layers?.voice)),
            synth: named(SoundLabels.synthesizer),
            drums: max(named(SoundLabels.drums), present(map.layers?.drums)),
            key: map.deep?.keys.first { $0.startSeconds <= middle && middle < $0.endSeconds }?
                .confidence ?? 0)
    }

    /// Each driver's weight on `channel` in a section that hears `heard`, of the role `role`,
    /// in a track read as `reading`: the evidence for it, plus what the kinds value and the
    /// role asks of it. Only the drivers the map can hear: the riff, the sweep and the surge
    /// are heard live alone.
    static func weights(
        _ channel: LeadVoice.Channel, heard: Heard, role: Role, reading: TrackReading
    ) -> [(LeadVoice.Driver, Float)] {
        func valued(_ value: TrackReading.Value) -> Float {
            valueWeight
                * reading.mix.filter { $0.key.row.values.contains(value) }.values.reduce(0, +)
        }
        let calm = [.breakdown, .rest, .drift].contains(role.part)
        let solo = role.part == .solo ? roleWeight : 0
        let weights: [(LeadVoice.Driver, Float)] =
            switch channel {
            case .hue:
                [
                    (.piano, heard.piano), (.melody, heard.voice + valued(.voice)),
                    (.key, heard.key + valued(.harmony) + (calm ? roleWeight : 0)),
                    (.timbre, timbreHeard + valued(.texture) + (calm ? roleWeight : 0)),
                ]
            case .shape:
                [
                    (.piano, heard.piano), (.motif, heard.synth),
                    (.melody, heard.voice + valued(.voice) + solo),
                ]
            case .place:
                [
                    (.piano, heard.piano + valued(.register)), (.motif, heard.synth),
                    (.melody, heard.voice + valued(.voice) + valued(.register) + solo),
                ]
            case .orbs:
                // A calm section leaves the orbs the director's own.
                calm
                    ? []
                    : [
                        (.layers, heard.drums + (role.arc == .peak ? roleWeight : 0)),
                        (.accents, heard.drums + valued(.grid)),
                    ]
            }
        return weights.filter { $0.0.leads(channel) }
    }

    /// The picks of `map`'s sections, whose roles are `roles`, roots `roots` and streams
    /// `streams`, read as `reading`.
    static func leads(
        of map: SongMap, roles: [Role], roots: [Int?], streams: [UInt32], reading: TrackReading
    ) -> [LeadVoice.Picks] {
        var picks: [LeadVoice.Picks] = []
        for (index, section) in map.sections.enumerated() {
            if let root = roots[index] {
                picks.append(picks[root])
                continue
            }
            let heard = heard(map, from: section.startSeconds, to: section.endSeconds)
            var random = SeededRandom(seed: streams[index] ^ leadSalt)
            var pick = LeadVoice.Picks()
            for channel in LeadVoice.Channel.allCases {
                let weights = weights(
                    channel, heard: heard, role: roles[index], reading: reading
                ).filter { $0.1 >= leastHeard }
                guard let most = weights.map(\.1).max() else { continue }
                let near = weights.filter { $0.1 >= most - nearHeard }.map(\.0)
                pick[channel] = near.count == 1 ? near[0] : random.pick(from: near, avoiding: nil)
            }
            picks.append(pick)
        }
        return picks
    }
}

extension Score {
    /// "rising, verse; leads hue key · shape melody · orbs none · place melody", section
    /// `index`'s role and picks for the log.
    func describe(_ index: Int) -> String {
        roles[index].description + "; leads " + leads[index].description
    }
}
