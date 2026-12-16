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
