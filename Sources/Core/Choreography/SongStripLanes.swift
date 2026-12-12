import Analysis

/// The song strip's lanes (ADR 0280): the voice, the drums and the bass under the strip, on its
/// time axis, from the map's sound layers (ADR 0279). They read the map the app has, not the
/// director's plan, since the layers come after the deep map and say what the analyzers heard
/// whether or not the director answers them. A lane tells a layer no reader gave (absent) from
/// one the reader read and heard nothing in (silent); a map whose layers aren't read yet, or
/// whose reader failed, has no lanes and a message instead.
extension SongStrip {
    package enum Part: String, CaseIterable, Sendable {
        case voice, drums, bass
    }

    /// One part's lane.
    package struct Lane: Equatable {
        package var part: Part
        /// What the reader read, nil where no reader on this Mac gives the part.
        package var reading: Reading?
    }

    package struct Reading: Equatable {
        package var reader: SoundLayers.Reader
        /// The reader's strength, 0 to 1, every `curveStep` from x = 0.
        package var strength: [Float]
        /// Where the reader calls the part present, from x to x.
        package var present: [Stretch]
        /// The part's changes from `LayerEvents`, which the director answers.
        package var ticks: [Tick]
    }

    package struct Stretch: Equatable {
        package var from: Double
        package var to: Double
    }

    package struct Tick: Equatable {
        package var x: Double
        package var kind: LayerEvents.Kind
        /// The part coming in or back, not leaving or dropping out.
        package var arrives: Bool
    }

    static let noLayersMap = "Sound layers: waiting for the song map."
    static let layersWaiting = "Sound layers: still being read."
    static let layersFailed = "Sound layers: the reader failed on this file."

    /// The lanes of `map`'s layers in `width`, voice, drums and bass, or none with why.
    package static func lanes(of map: SongMap?, width: Double) -> (
        lanes: [Lane], message: String?
    ) {
        guard let map else { return ([], noLayersMap) }
        if map.layersFailed { return ([], layersFailed) }
        guard let layers = map.layers else { return ([], layersWaiting) }
        let duration = map.durationSeconds
        guard duration.isFinite, duration > 0 else { return ([], noLength) }
        func x(_ seconds: Double) -> Double {
            Self.x(at: seconds, duration: duration, width: width)
        }
        let events = LayerEvents(map: map).events
        let lanes = Part.allCases.map { part in
            Lane(
                part: part,
                reading: layer(part, of: layers).map { layer in
                    Reading(
                        reader: layer.reader,
                        strength: width > 0
                            ? (0...Int(width / curveStep)).map { step in
                                layer.strength(at: Double(step) * curveStep / width * duration)
                            } : [],
                        present: layer.present.map {
                            Stretch(from: x($0.startSeconds), to: x($0.endSeconds))
                        },
                        ticks: events.compactMap { event in
                            guard let arrives = Self.arrives(event.kind, in: part) else {
                                return nil
                            }
                            return Tick(x: x(event.seconds), kind: event.kind, arrives: arrives)
                        })
                })
        }
        return (lanes, nil)
    }

    private static func layer(_ part: Part, of layers: SoundLayers) -> SoundLayers.Layer? {
        switch part {
        case .voice: layers.voice
        case .drums: layers.drums
        case .bass: layers.bass
        }
    }

    /// Whether `kind` is `part` arriving, leaving, or nil for another part's event.
    private static func arrives(_ kind: LayerEvents.Kind, in part: Part) -> Bool? {
        switch (kind, part) {
        case (.voiceEnters, .voice), (.drumsBack, .drums), (.bassBack, .bass): true
        case (.voiceLeaves, .voice), (.drumsOut, .drums), (.bassOut, .bass): false
        default: nil
        }
    }
}

extension SoundLayers.Reader {
    /// The reader's name, as the panel's analysis line says it.
    package var name: String {
        switch self {
        case .musicUnderstanding: "Music Understanding"
        case .soundAnalysis: "SoundAnalysis"
        }
    }

    /// The reader's name in two letters, at a lane's edge.
    package var tag: String {
        switch self {
        case .musicUnderstanding: "MU"
        case .soundAnalysis: "SA"
        }
    }
}
