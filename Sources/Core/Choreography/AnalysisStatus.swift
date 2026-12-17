import Analysis

/// How far the analysis of the track playing has come (ADR 0280), for the tuning panel's
/// readouts: the map's first part, its deep map and its sound layers arrive in that order
/// (ADR 0274, ADR 0279), so the map the app has says which is done and which is being made.
/// The seconds each took aren't kept anywhere the panel reads, so the line has none.
package enum AnalysisStatus: Equatable {
    case nothingPlaying
    case mapping
    /// A partial map, of the audio to so many seconds, while the file is fetched (ADR 0427).
    case partial(Double)
    /// A map of an older revision of the analysis while this revision's is made (ADR 0436).
    case olderRevision
    case deepMapping
    case readingLayers
    /// The layers' reader failed on the file (`SongMap.layersFailed`).
    case layersFailed
    /// Done, with the reader of the layers and the parts it gave, nil and none where no
    /// reader on this Mac gives any.
    case done(SoundLayers.Reader?, [SongStrip.Part])

    /// The status of `map`, the map the app has of the track playing, if `playing`.
    package init(map: SongMap?, playing: Bool) {
        guard playing else {
            self = .nothingPlaying
            return
        }
        guard let map else {
            self = .mapping
            return
        }
        if map.stale {
            self = .olderRevision
        } else if map.layersFailed {
            self = .layersFailed
        } else if let layers = map.layers {
            let parts: [(SongStrip.Part, SoundLayers.Layer?)] = [
                (.voice, layers.voice), (.drums, layers.drums), (.bass, layers.bass),
            ]
            self = .done(
                parts.lazy.compactMap { $0.1?.reader }.first,
                parts.filter { $0.1 != nil }.map(\.0))
        } else if map.partial {
            self = .partial(map.durationSeconds)
        } else if map.deep == nil {
            self = .deepMapping
        } else {
            self = .readingLayers
        }
    }

    /// The panel's line.
    package var text: String {
        let what =
            switch self {
            case .nothingPlaying: "–, nothing playing"
            case .mapping: "map being made"
            case .partial(let seconds):
                String(format: "map to %.0f s so far, the file being fetched", seconds)
            case .olderRevision: "map of an older analysis, this one's being made"
            case .deepMapping: "map done, deep map being made, layers next"
            case .readingLayers: "map and deep map done, layers being read"
            case .layersFailed: "map and deep map done, the layers' reader failed"
            case .done(nil, _): "done, no layer reader on this Mac"
            case .done(let reader?, let parts):
                "done, layers from \(reader.name): "
                    + parts.map(\.rawValue).joined(separator: ", ")
            }
        return "analysis " + what
    }
}
