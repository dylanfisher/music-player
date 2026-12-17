import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import Choreography
@testable import VisualizerCorpus

/// A snapshot's moment read for a render as the owner saw it (ADR 0406), from a written
/// `snapshot.json` fixture and a PNG the test makes, in a temporary folder.
struct SnapshotMomentTests {
    static let manifest = CorpusManifest(
        sourceRoot: "/m/library",
        tracks: [
            .init(
                id: "90-one", source: "A/One.flac", why: "a fixture", character: .mixed,
                windows: [])
        ])

    /// A folder holding the fixture's JSON, with `edit` applied to its text, and a 64 by 36
    /// PNG.
    static func folder(_ edit: (String) -> String = { $0 }) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "snapshot-moment-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let fixture = CorpusPaths.fixtures.appendingPathComponent(
            "snapshot/snapshot.json", isDirectory: false)
        try edit(String(contentsOf: fixture, encoding: .utf8)).write(
            to: folder.appendingPathComponent(SnapshotMoment.jsonName, isDirectory: false),
            atomically: true, encoding: .utf8)
        let context = try #require(
            CGContext(
                data: nil, width: 64, height: 36, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.displayP3)!,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let destination = try #require(
            CGImageDestinationCreateWithURL(
                folder.appendingPathComponent(SnapshotMoment.pngName, isDirectory: false)
                    as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, try #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(destination))
        return folder
    }

    /// The track by the manifest, the second, the cast's seed, the map withheld for a cast
    /// drawn from the sound, the owner's moved setting, the five look choices pinned, the
    /// PNG's size, no drawn values in a snapshot without them, and the camera's pose (ADR
    /// 0408). Mutations: the map given whatever the cast's source fails; the camera move not
    /// pinned fails; the pose's distance read from its framed distance fails.
    @Test func aSnapshotsMomentIsReadFromItsJSONAndFrame() throws {
        let folder = try Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let moment = try #require(try SnapshotMoment.read(folder, manifest: Self.manifest))
        #expect(moment.trackID == "90-one")
        #expect(moment.seconds == 61.25)
        #expect(moment.seed == 3_018_490_282)
        #expect(!moment.mapGiven)
        #expect(moment.tuning[.spread] == 0.5)
        #expect(moment.tuning.choice(.formation, as: Formation.self) == .torusKnot)
        #expect(moment.tuning.choice(.palette, as: Palette.self) == .triad)
        #expect(moment.tuning.choice(.brightnessLaw, as: BrightnessLaw.self) == .power)
        #expect(moment.tuning.choice(.cameraMove, as: CameraMove.self) == .orbit)
        #expect(moment.tuning.choice(.orbArrangement, as: OrbArrangement.self) == .ring)
        // Not moved: the fixture's other value isn't taken.
        #expect(moment.tuning[.timestep] == Tune.timestep.defaultValue)
        #expect(moment.width == 64 && moment.height == 36)
        #expect(moment.drawn == nil)
        #expect(moment.pose.distance == 1.2428715 && moment.pose.framedDistance == 0.39882874)
        #expect(moment.pose.fieldOfView == 1.0932575 && moment.pose.outside == 0.5)
        #expect(
            moment.pose.orientation.vector
                == SIMD4(0.04221589, -0.26948908, 0.010495881, -0.96202046))
        #expect(moment.pose.aim == SIMD2(-0.08252735, -0.010480478))
        #expect(moment.pose.viewProjection.columns.3[2] == 1.1486148)
        #expect(moment.particles(given: nil, tier: 4_000_000) == 4_000_000)
        #expect(moment.particles(given: 500_000, tier: 4_000_000) == 500_000)
    }

    /// A setting whose default has changed since the snapshot is taken at the value the owner
    /// saw: A cast for each track, on by default then and off now, replays on. Fails if only
    /// a moved setting is taken (`setting.moved` alone in `SnapshotMoment.read`).
    @Test func aSettingWhoseDefaultChangedKeepsItsRecordedValue() throws {
        let folder = try Self.folder {
            $0.replacingOccurrences(
                of: #""value" : "measured""#,
                with: #""value" : "measured" }, { "default" : "on", "moved" : false, "#
                    + #""name" : "trackCast", "value" : "on""#)
        }
        defer { try? FileManager.default.removeItem(at: folder) }
        let moment = try #require(try SnapshotMoment.read(folder, manifest: Self.manifest))
        #expect(moment.tuning.isOn(.trackCast))
        #expect(moment.tuning[.timestep] == Tune.timestep.defaultValue)
    }

    /// A cast from the deep map gives the map from the first frame, and a snapshot that
    /// recorded its frame's count draws that count. Fails if the recorded count is ignored.
    @Test func aMappedCastGivesTheMapAndARecordedCountIsDrawn() throws {
        let folder = try Self.folder {
            $0.replacingOccurrences(of: #""sound""#, with: #""deepMap""#)
                .replacingOccurrences(
                    of: #""directed" : null,"#,
                    with: #""directed" : null, "drawn" : {"particles" : 2000000, "width" : 64, "#
                        + #""height" : 36, "headroom" : 2, "splatThinning" : 2},"#)
        }
        defer { try? FileManager.default.removeItem(at: folder) }
        let moment = try #require(try SnapshotMoment.read(folder, manifest: Self.manifest))
        #expect(moment.mapGiven)
        #expect(moment.drawn?.splatThinning == 2)
        #expect(moment.particles(given: nil, tier: 4_000_000) == 2_000_000)
    }

    /// The director's values and what the app measured are read by their names, the measures
    /// under `measured.` and `pacing.` (ADR 0410), and set beside a render's, two numbers
    /// differing past a tenth of the larger of their sizes and 1, a word by its text, and a
    /// value only one side has. Fails if the measures lose their prefix, or the tolerance is
    /// absolute for large values or relative for small ones.
    @Test func theDirectedValuesAreSetBesideTheRenders() throws {
        let folder = try Self.folder {
            $0.replacingOccurrences(
                of: #""directed" : null,"#,
                with: #""directed" : {"field.kind" : "cloud", "field.weight" : 0.78, "#
                    + #""ambience.cloudSeconds" : 444}, "measured" : {"occupancy" : 0.4, "#
                    + #""occupancyLight" : 1.5, "scatter" : 0, "floor" : {"reach" : 0.75}, "#
                    + #""flockSeconds" : 1480, "trackSeconds" : 38.5}, "pacing" : {"step" : 0.01, "#
                    + #""nominal" : 0.008, "frames" : 300, "dropped" : 4},"#)
        }
        defer { try? FileManager.default.removeItem(at: folder) }
        let moment = try #require(try SnapshotMoment.read(folder, manifest: Self.manifest))
        #expect(moment.directed["field.weight"] == .number(0.78))
        #expect(moment.measured["measured.floor.reach"] == .number(0.75))
        #expect(moment.measured["measured.contrast"] == SnapshotValue.none)
        #expect(moment.measured["pacing.dropped"] == .number(4))
        #expect(moment.measured["pacing.worstSeconds"] == SnapshotValue.none)
        let rows = DirectedDifference.rows(
            snapshot: moment.directed,
            render: [
                "field.kind": .text("haze"), "field.weight": .number(0.7),
                "ambience.cloudSeconds": .number(404), "spread": .number(0),
            ])
        #expect(
            rows.map(\.name) == ["ambience.cloudSeconds", "field.kind", "field.weight", "spread"])
        #expect(rows.map(\.differs) == [false, true, false, true])
        #expect(DirectedDifference.differ(.number(0.5), .number(0.61)))
        #expect(!DirectedDifference.differ(.number(0.5), .number(0.59)))
        #expect(DirectedDifference.differ(.number(444), .number(399)))
        #expect(rows[1].line == "field.kind\tcloud\thaze\t*")
        #expect(rows[3].line == "spread\t-\t0.0\t*")
    }

    /// `VISUALIZER_CORPUS_TUNE`'s pairs go over the snapshot's tuning, and a pair the panel
    /// doesn't take fails. Fails if a pair is dropped.
    @Test func aRenderTunesTheSettingsItIsGiven() throws {
        let folder = try Self.folder { $0 }
        defer { try? FileManager.default.removeItem(at: folder) }
        let moment = try #require(try SnapshotMoment.read(folder, manifest: Self.manifest))
        let tuned = try moment.tuned("fineStructure=0.25,denseGrain=0.5")
        #expect(tuned.tuning[.fineStructure] == 0.25)
        #expect(tuned.tuning[.denseGrain] == 0.5)
        #expect(tuned.tuning[.formation] == moment.tuning[.formation])
        #expect(throws: CorpusError.self) { try moment.tuned("teapot=1") }
        #expect(throws: TuningProblem.self) { try moment.tuned("fineStructure=2") }
    }

    /// A snapshot of a track the corpus doesn't hold is skipped, not failed; one whose look
    /// names no choice the panel has fails, and so does one without its camera's pose.
    @Test func aTrackOutsideTheCorpusIsSkipped() throws {
        let outside = try Self.folder {
            $0.replacingOccurrences(of: "/m/library/A/One.flac", with: "/m/library/B/Two.flac")
        }
        defer { try? FileManager.default.removeItem(at: outside) }
        #expect(try SnapshotMoment.read(outside, manifest: Self.manifest) == nil)
        let unknown = try Self.folder {
            $0.replacingOccurrences(of: #""torusKnot""#, with: #""teapot""#)
        }
        defer { try? FileManager.default.removeItem(at: unknown) }
        #expect(throws: TuningProblem.self) {
            try SnapshotMoment.read(unknown, manifest: Self.manifest)
        }
        let unposed = try Self.folder {
            $0.replacingOccurrences(of: #""pose.camera.roll""#, with: #""pose.camera.spin""#)
        }
        defer { try? FileManager.default.removeItem(at: unposed) }
        #expect(throws: CorpusError.self) {
            try SnapshotMoment.read(unposed, manifest: Self.manifest)
        }
    }
}
