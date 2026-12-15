import Foundation
import Testing

@testable import Choreography

/// The tuning panel's snapshots (ADR 0377), written to a temporary folder.
@Suite struct VisualizerSnapshotsTests {
    private static func snapshots() -> VisualizerSnapshots {
        VisualizerSnapshots(
            folder: FileManager.default.temporaryDirectory.appendingPathComponent(
                "visualizer-snapshots-\(UUID().uuidString)", isDirectory: true),
            commit: "0123abc-dirty")
    }

    private static let look = LookStatus(
        look: .start, from: .start, reason: .section, change: .ease(seconds: 3), progress: 0.5,
        elapsed: 1.5, since: 1.5, arrived: nil)

    private static func snapshot(note: String = "the rings read well") -> VisualizerSnapshot {
        var tuning = TuningValues()
        tuning[.spread] = Tune.spread.range.upperBound
        var camera = SnapshotValue.fields(of: SIMD3<Float>(1, -2, .infinity), named: "eye")
        camera["cut"] = .flag(true)
        return VisualizerSnapshot(
            note: note, taken: Date(timeIntervalSince1970: 1_800_000_000), commit: "0123abc",
            track: .init(path: "/m/a.flac", artist: "A", title: "One", seconds: 61.25),
            tuning: tuning,
            frame: .init(
                look: SnapshotValue.fields(of: look, named: ""), directed: nil, camera: camera,
                reading: ["section.index": .number(2), "plan": SnapshotValue.none]))
    }

    /// The JSON reads back as it was written, every kind of value in it. Fails if a flag reads
    /// back as a number (the decoder's order), a missing value isn't null, or the time loses
    /// its offset.
    @Test func aSnapshotsJSONReadsBackAsWritten() throws {
        let written = Self.snapshot()
        let data = try written.encoded()
        #expect(try VisualizerSnapshot.decoded(data) == written)
        let text = try #require(String(data: data, encoding: .utf8))
        #expect(text.contains(#""cut" : true"#))
        #expect(text.contains(#""plan" : null"#))
        #expect(text.contains(#""default" : "#))
    }

    /// The fields are the source's names: a property's path, an enum's case with its payload
    /// under it, a vector's elements by index, a number that isn't finite as its text; the
    /// tuning lists every parameter and marks only the one moved. Fails if a name is made up
    /// or a value missed.
    @Test func theFieldsAreTheSourcesNames() {
        let look = SnapshotValue.fields(of: Self.look, named: "")
        #expect(look["look.formation"] == .text("ribbons"))
        #expect(look["look.orbs"] == .number(Double(Look.start.orbs)))
        #expect(look["change"] == .text("ease"))
        #expect(look["change.ease.seconds"] == .number(3))
        #expect(look["earlier"] == SnapshotValue.none)
        let camera = Self.snapshot().frame.camera
        #expect(camera["eye[1]"] == .number(-2))
        #expect(camera["eye[2]"] == .text("inf"))
        let tuning = Self.snapshot().tuning
        #expect(tuning.count == Tune.allCases.count)
        #expect(tuning.filter(\.moved).map(\.name) == [Tune.spread.rawValue])
    }

    /// Two snapshots taken in the same second get two folders, the second named after the
    /// first with `-2`, each with its frame and JSON, the first untouched. Fails if a save
    /// reuses a folder or writes over a file.
    @Test func aFolderIsNeverReused() throws {
        let snapshots = Self.snapshots()
        let first = try snapshots.save(Self.snapshot(note: "first"), png: Data([1]))
        let second = try snapshots.save(Self.snapshot(note: "second"), png: Data([2]))
        #expect(second.lastPathComponent == first.lastPathComponent + "-2")
        for (folder, note, byte) in [(first, "first", UInt8(1)), (second, "second", 2)] {
            let json = try Data(
                contentsOf: folder.appendingPathComponent(VisualizerSnapshots.jsonName))
            #expect(try VisualizerSnapshot.decoded(json).note == note)
            #expect(
                try Data(contentsOf: folder.appendingPathComponent(VisualizerSnapshots.pngName))
                    == Data([byte]))
        }
    }
}
