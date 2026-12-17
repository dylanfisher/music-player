import Foundation

/// How long the map of one track took (ADR 0418), for the log and the tuning panel, so a slow
/// map shows where its time went: reading the file or analysing it. Every time is in seconds;
/// `firstPartialSeconds`, `firstSeconds`, `wholeSeconds` and `doneSeconds` count from the ask, the rest are the time
/// spent inside one step. A step not taken, or not reached yet, is nil.
package struct SongMapTimings: Sendable, Equatable {
    /// The file's size.
    var fileBytes: Int
    /// The map came whole from the store, so nothing was read.
    var cached = false
    /// Fetching the file from its network volume into a scratch copy (ADR 0419).
    var fetchSeconds: Double?
    /// Inside the decoder's reads: the file's bytes coming in and AudioToolbox decoding them.
    var readSeconds: Double?
    /// Inside the map's analysis of what was read, before the first part is made.
    var analysisSeconds: Double?
    /// From the ask to the first partial map, of the audio decoded while the file is fetched
    /// (ADR 0427).
    var firstPartialSeconds: Double?
    /// From the ask to the map's first part.
    var firstSeconds: Double?
    /// From the ask to the map with its deep map, which is stored then.
    var wholeSeconds: Double?
    /// Inside Music Understanding's read of the file.
    var instrumentsSeconds: Double?
    /// Inside SoundAnalysis's read of the file.
    var soundsSeconds: Double?
    /// From the ask to the map with its sound layers, the end.
    var doneSeconds: Double?

    init(fileBytes: Int) {
        self.fileBytes = fileBytes
    }

    /// One line of the times, as the log and the panel show them.
    package var line: String {
        let size = String(format: "%.1f MB", Double(fileBytes) / 1_000_000)
        if cached, fetchSeconds == nil, instrumentsSeconds == nil, soundsSeconds == nil {
            return "\(size), from the store"
        }
        let parts: [(String, Double?)] = [
            ("fetch", fetchSeconds), ("reads", readSeconds), ("analysis", analysisSeconds),
            ("first partial at", firstPartialSeconds), ("first part at", firstSeconds),
            ("whole at", wholeSeconds),
            (SoundLayers.Reader.musicUnderstanding.name, instrumentsSeconds),
            (SoundLayers.Reader.soundAnalysis.name, soundsSeconds), ("done at", doneSeconds),
        ]
        return
            ([size + (cached ? ", map from the store" : "")]
            + parts.compactMap { name, seconds in
                seconds.map { "\(name) " + String(format: "%.1f s", $0) }
            }).joined(separator: ", ")
    }
}

/// Seconds on a steady clock, which the map's times are taken on.
let steadySeconds: @Sendable () -> Double = { ProcessInfo.processInfo.systemUptime }
