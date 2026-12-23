import Foundation

@testable import Analysis
@testable import Fixtures

/// What the mapper reads of generated music, for the deep map's and the grids' tests.
/// AnalysisTests keeps the same two beside its song map tests: a test target can't import
/// another's.
extension SongAudio {
    /// The map of the samples, as the mapper makes it from a file.
    var map: SongMap {
        let builder = SongMapBuilder(rateHz: Self.rateHz)
        samples.withUnsafeBufferPointer { builder.add($0) }
        return builder.finish(durationSeconds: seconds)
    }

    /// The beats a stretch at a time, whether or not one grid fits the whole.
    var stretches: [BeatTracker.Stretch] {
        let builder = SongMapBuilder(rateHz: Self.rateHz)
        samples.withUnsafeBufferPointer { builder.add($0) }
        return builder.stretches(on: nil, durationSeconds: seconds).stretches
    }

    /// The beat of the samples, as the mapper finds it: the felt grid, the tempo's grid and
    /// how sure the mids are that the tempo is the double.
    var beats: BeatGrid.Found {
        let builder = SongMapBuilder(rateHz: Self.rateHz)
        samples.withUnsafeBufferPointer { builder.add($0) }
        return builder.beats()
    }
}
