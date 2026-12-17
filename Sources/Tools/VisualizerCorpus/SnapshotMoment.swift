import Choreography
import Foundation
import ImageIO
import simd

/// What a render of one of the owner's snapshots (ADR 0377) needs to draw its moment as the
/// owner saw it (ADR 0406), read from its `snapshot.json` and the size of its `frame.png`:
/// the corpus track and the second, the cast's seed, whether the map had come, the tuning
/// with the look on screen pinned through the panel's look choices, and how the frame was
/// drawn where the snapshot recorded it, and the camera's pose at the frame kept (ADR 0408).
/// The track is matched to the manifest by its path's text; the file at that path is never
/// read.
struct SnapshotMoment: Equatable {
    var folder: URL
    var trackID: String
    var seconds: Double
    var seed: UInt32
    /// Whether the cast had been drawn from the map by the frame kept: with it the map is
    /// handed over at the first frame, without it never, as on a first play before the
    /// analysis is done.
    var mapGiven: Bool
    /// The owner's moved settings, and the look on screen pinned.
    var tuning: TuningValues
    var width: Int
    var height: Int
    /// What the snapshot recorded of how the frame was drawn, nil in one taken before it was.
    var drawn: VisualizerSnapshot.Drawn?
    /// The camera's pose at the frame kept, which the render holds the camera at.
    var pose: Pose
    /// What the director directed at the frame kept, by its names, which the render's own are
    /// compared with (ADR 0410); empty in a snapshot without them.
    var directed: SnapshotFields = [:]
    /// What the app measured of the flock and how its frames ran, under `measured.` and
    /// `pacing.`; empty in a snapshot taken before they were recorded.
    var measured: SnapshotFields = [:]

    /// The camera's pose at the frame kept, as `CameraRig.Pose` recorded it under `pose.`.
    struct Pose: Equatable {
        var orientation: simd_quatf
        var distance: Float
        var target: SIMD3<Float>
        var roll: Float
        var fieldOfView: Float
        var aim: SIMD2<Float>
        var outside: Float
        var framedDistance: Float
        var floored: Float
        var depth: Float
        /// The matrix the frame was drawn with, before the aim.
        var viewProjection: simd_float4x4

        /// The pose in `camera`, a snapshot's `frame.camera`; throws naming the first value
        /// missing.
        static func read(_ camera: SnapshotFields) throws -> Pose {
            func number(_ name: String) throws -> Float {
                guard case .number(let value) = camera["pose." + name] else {
                    throw CorpusError.badSnapshot("its camera has no pose.\(name)")
                }
                return Float(value)
            }
            func vector(_ name: String, _ count: Int) throws -> [Float] {
                try (0..<count).map { try number("\(name)[\($0)]") }
            }
            let orientation = try vector("camera.orientation.vector", 4)
            let target = try vector("camera.target", 3)
            let aim = try vector("aim", 2)
            let columns = try (0..<4).map { try vector("viewProjection.columns.\($0)", 4) }
            return Pose(
                orientation: simd_quatf(vector: SIMD4(orientation)),
                distance: try number("camera.distance"), target: SIMD3(target),
                roll: try number("camera.roll"), fieldOfView: try number("fieldOfView"),
                aim: SIMD2(aim), outside: try number("outside"),
                framedDistance: try number("framedDistance"), floored: try number("floored"),
                depth: try number("depth"),
                viewProjection: simd_float4x4(columns.map { SIMD4($0) }))
        }
    }

    static let jsonName = VisualizerSnapshots.jsonName
    static let pngName = VisualizerSnapshots.pngName

    /// The look's fields as `LookStatus` records them, and the panel's choices that pin them.
    static let pins: [(field: String, tune: Tune)] = [
        ("look.formation", .formation), ("look.palette", .palette),
        ("look.law", .brightnessLaw), ("look.camera", .cameraMove),
        ("look.arrangement", .orbArrangement),
    ]

    /// The moment of the snapshot in `folder`, or nil when its track isn't in `manifest`.
    static func read(_ folder: URL, manifest: CorpusManifest) throws -> SnapshotMoment? {
        let json = folder.appendingPathComponent(jsonName, isDirectory: false)
        let snapshot = try VisualizerSnapshot.decoded(Data(contentsOf: json))
        guard let track = snapshot.track, let path = track.path else {
            throw CorpusError.badSnapshot("\(folder.lastPathComponent) has no track file")
        }
        let root =
            manifest.sourceRoot.hasSuffix("/") ? manifest.sourceRoot : manifest.sourceRoot + "/"
        guard let id = manifest.tracks.first(where: { root + $0.source == path })?.id else {
            return nil
        }
        guard let seconds = track.seconds else {
            throw CorpusError.badSnapshot("\(folder.lastPathComponent) has no time into the track")
        }
        guard let look = snapshot.frame.look, let reading = snapshot.frame.reading else {
            throw CorpusError.badSnapshot(
                "\(folder.lastPathComponent) was taken with the director off")
        }
        guard case .number(let seed) = reading["cast.seed"], let seed = UInt32(exactly: seed)
        else { throw CorpusError.badSnapshot("\(folder.lastPathComponent) has no cast seed") }
        guard case .text(let source) = reading["cast.source"] else {
            throw CorpusError.badSnapshot("\(folder.lastPathComponent) has no cast source")
        }
        let mapGiven: Bool
        switch source {
        case "map", "deepMap": mapGiven = true
        case "guess", "sound": mapGiven = false
        default:
            throw CorpusError.badSnapshot("\(folder.lastPathComponent)'s cast source \(source)")
        }
        var tuning = TuningValues()
        for setting in snapshot.tuning {
            guard let tune = Tune(rawValue: setting.name) else {
                if setting.moved {
                    throw CorpusError.badSnapshot(
                        "a moved setting \(setting.name) no longer exists")
                }
                continue
            }
            // A setting the owner moved, or one whose default has changed since: either way the
            // value is what the owner saw (A cast for each track started on, then off).
            let today = TuningValues.text(tune.defaultValue, of: tune)
            guard setting.moved || setting.defaultValue != today else { continue }
            tuning[tune] = try TuningValues.value(setting.value, of: tune).get()
        }
        for (field, tune) in pins {
            guard case .text(let text) = look[field] else {
                throw CorpusError.badSnapshot("\(folder.lastPathComponent) has no \(field)")
            }
            tuning[tune] = try TuningValues.value(text, of: tune).get()
        }
        let pose: Pose
        do { pose = try Pose.read(snapshot.frame.camera) } catch CorpusError.badSnapshot(let why) {
            throw CorpusError.badSnapshot("\(folder.lastPathComponent): \(why)")
        }
        let (width, height) = try size(
            of: folder.appendingPathComponent(pngName, isDirectory: false))
        return SnapshotMoment(
            folder: folder, trackID: id, seconds: seconds, seed: seed, mapGiven: mapGiven,
            tuning: tuning, width: width, height: height, drawn: snapshot.frame.drawn,
            pose: pose, directed: snapshot.frame.directed ?? [:],
            measured: measuredFields(snapshot.frame.measured, snapshot.frame.pacing))
    }

    /// `measured` and `pacing` by name, under `measured.` and `pacing.`, either missing
    /// leaving its names out.
    static func measuredFields(
        _ measured: VisualizerSnapshot.Measured?, _ pacing: VisualizerSnapshot.Pacing?
    ) -> SnapshotFields {
        var fields: SnapshotFields = [:]
        for (name, value) in measured?.fields ?? [:] { fields["measured." + name] = value }
        if let pacing {
            fields.merge(SnapshotValue.fields(of: pacing, named: "pacing")) { first, _ in first }
        }
        return fields
    }

    /// The moment with `pairs`, `name=value` pairs split by commas as
    /// `VISUALIZER_CORPUS_TUNE` gives them, over its tuning, so a lever is rendered at a value
    /// of its own; throws naming a pair whose name or value the panel doesn't take.
    func tuned(_ pairs: String) throws -> SnapshotMoment {
        var moment = self
        moment.tuning = try Self.tuned(tuning, pairs)
        return moment
    }

    /// `tuning` with `pairs` over it, as `tuned(_:)` takes them; a full run's lever too.
    static func tuned(_ tuning: TuningValues, _ pairs: String) throws -> TuningValues {
        var tuning = tuning
        for pair in pairs.split(separator: ",") {
            let parts = pair.split(separator: "=", omittingEmptySubsequences: false)
            guard parts.count == 2, let tune = Tune(rawValue: String(parts[0])) else {
                throw CorpusError.badSnapshot("VISUALIZER_CORPUS_TUNE's \(pair) names no setting")
            }
            tuning[tune] = try TuningValues.value(String(parts[1]), of: tune).get()
        }
        return tuning
    }

    /// The particles to draw: `given`, or the snapshot's own count, or the tier's, `tier`.
    func particles(given: Int?, tier: Int) -> Int {
        given ?? drawn?.particles ?? tuning.particles(tier: tier)
    }

    /// The pixel size of the PNG at `url`, read from its header.
    static func size(of url: URL) throws -> (Int, Int) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil)
                as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { throw CorpusError.unreadable(url.path) }
        return (width, height)
    }
}
