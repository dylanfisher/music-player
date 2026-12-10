import CoreGraphics
import Foundation
import Metal
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// The sheets run over generated music, small: a still, a critic's still and a strip for each
/// flagged moment, and its own director's causes (ADR 0273).
struct CorpusSheetsTests {
    @Test func theSheetHasAStillAndAStripForEachMoment() throws {
        let fps = 60.0
        let seconds = 5.0
        let features = (1...Int(seconds * fps)).map { DirectorTests.hard(Double($0) / fps) }
        let map = SongMap(
            durationSeconds: seconds,
            frames: Array(
                repeating: SongMap.Frame(intensity: 0.9, level: 0.9, low: 0.8, onsetRate: 10),
                count: SongMap.frameCount(durationSeconds: seconds)),
            beats: nil,
            sections: [
                SongSection(
                    startSeconds: 0, endSeconds: seconds, kind: .main, intensity: 0.9, rise: 0.5,
                    dropRank: nil, arrivalRank: nil)
            ],
            character: SongCharacter(calm: 0, hardness: 1, drops: 0, pace: 0.7))
        let track = VisualizedTrack(title: "generated", artist: nil, genre: "Techno")
        let loaded = CorpusRun.Loaded(
            file: URL(fileURLWithPath: "/dev/null", isDirectory: false),
            cache: FeatureCache(features: features, map: map, framesPerSecond: fps),
            identity: track, seed: 7, featureSeconds: 0)
        func moment(_ at: Double, _ kind: FlaggedMoment.Kind) -> FlaggedMoment {
            FlaggedMoment(
                seconds: at, kind: kind, label: kind.rawValue, look: "-", section: "main",
                leads: "hue:look")
        }
        // The look and the shape share a still; the loud moment has its own.
        let moments = [moment(0.5, .look), moment(0.5, .shape), moment(2.5, .loud)]
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "corpus-sheets-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }  // a temporary folder
        let result = try CorpusSheets.run(
            loaded, moments: moments, title: "generated", folder: folder, particles: 20_000,
            framesPerSecond: fps, width: 160, height: 90)
        #expect(result.stills == 2)
        func files(_ sub: String) throws -> [String] {
            try FileManager.default.contentsOfDirectory(
                atPath: folder.appendingPathComponent(sub, isDirectory: true).path
            ).filter { $0.hasSuffix(".png") }.sorted()
        }
        #expect(try files("stills").count == 2)
        #expect(try files("critics").count == 2)
        #expect(try files("strips").count == 2)
        #expect(try files("").contains("sheet-1.png"))
        let index = try String(
            contentsOf: folder.appendingPathComponent("stills.tsv", isDirectory: false),
            encoding: .utf8)
        #expect(index.contains("look; shape shape"))
        let causes = try CauseLog.parse(
            String(
                contentsOf: folder.appendingPathComponent("render-causes.tsv", isDirectory: false),
                encoding: .utf8))
        #expect(causes.contains { $0.kind == .hit })
        #expect(result.row["sheets lit share"] != nil)
        #expect(result.row["sheets colorfulness"] != nil)

        // The judge's controls from these stills, standing in for a baseline's first run and
        // its repeat; with no second seed's run, a same pair and a planted one a still.
        let results = folder.appendingPathComponent("results", isDirectory: true)
        for run in ["generated/sheets", "noise-sheets/again/generated/sheets"] {
            let into = results.appendingPathComponent(run, isDirectory: true)
            try FileManager.default.createDirectory(
                at: into, withIntermediateDirectories: true)
            try FileManager.default.copyItem(
                at: folder.appendingPathComponent("critics", isDirectory: true),
                to: into.appendingPathComponent("critics", isDirectory: true))
        }
        #expect(try CorpusControls.write(results: results, ids: ["generated"]) == 4)
        let pairs = try String(
            contentsOf: results.appendingPathComponent("controls/pairs.tsv", isDirectory: false),
            encoding: .utf8
        ).split(separator: "\n").dropFirst().map { $0.split(separator: "\t").map(String.init) }
        #expect(pairs.map(\.[0]).sorted() == ["defect", "defect", "same", "same"])
        for pair in pairs where pair[0] == "defect" {
            let (first, planted) = try (CorpusControls.read(pair[1]), CorpusControls.read(pair[2]))
            #expect(Self.meanGray(planted) > Self.meanGray(first) + 2)
        }
    }

    /// An image's mean brightness, 0–255, drawn into a gray context.
    static func meanGray(_ image: CGImage) -> Double {
        var bytes = [UInt8](repeating: 0, count: image.width * image.height)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height,
                bitsPerComponent: 8, bytesPerRow: image.width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        return Double(bytes.reduce(0) { $0 + Int($1) }) / Double(bytes.count)
    }
}
