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
                reading: ["section.index": .number(2), "plan": SnapshotValue.none],
                measured: measured,
                pacing: .init(
                    step: 1.0 / 60, nominal: 1.0 / 120, averageSeconds: 0.0125,
                    worstSeconds: 1.0 / 30, frames: 240, dropped: 3),
                conditions: conditions))
    }

    private static var conditions: VisualizerSnapshot.Conditions {
        var conditions = VisualizerSnapshot.Conditions(
            framesPerSecond: 120, cpuMilliseconds: 2.5, drawableWaitMilliseconds: 0.25,
            gpuMilliseconds: nil, gpuOwnMilliseconds: nil, inFlight: 2, thinningChanges: 2,
            thinningSeconds: 14, steerKernel: "field", readyKernels: 9, accents: true,
            mapSeconds: 30, particlesSet: false, thermalState: "nominal", lowPower: false,
            loadAverage: [3.5, 2, 1.25], debugBuild: true)
        conditions.paused = false
        conditions.screenChanges = 4
        return conditions
    }

    private static let measured = VisualizerSnapshot.Measured(
        occupancy: 0.4, lit: 0.9, contrast: nil, reach: 0.8, fog: 0.6, occupancyLight: 1.5,
        scatter: 0.25, floor: ["reach": .number(0.75), "heldBack": .number(0)],
        flockSeconds: 1480, trackSeconds: 38.5)

    /// What the app measured (ADR 0410) by name: each count, one not taken as none, and the
    /// floor's under `floor.`. Fails if the floor's names lose their prefix or a count is
    /// left out.
    @Test func theMeasuredValuesAreNamedAsTheRendersAre() {
        let fields = Self.measured.fields
        #expect(fields["occupancy"] == .number(0.4))
        #expect(fields["contrast"] == SnapshotValue.none)
        #expect(fields["floor.reach"] == .number(0.75))
        #expect(fields["reach"] == .number(0.8))
        #expect(fields["flockSeconds"] == .number(1480))
        #expect(fields["trackSeconds"] == .number(38.5))
        #expect(fields.count == 11)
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
