import Choreography
import Foundation
import ImageIO

/// What a render of one of the owner's snapshots (ADR 0377) needs to draw its moment as the
/// owner saw it (ADR 0406), read from its `snapshot.json` and the size of its `frame.png`:
/// the corpus track and the second, the cast's seed, whether the map had come, the tuning
/// with the look on screen pinned through the panel's look choices, and how the frame was
/// drawn where the snapshot recorded it. The track is matched to the manifest by its path's
/// text; the file at that path is never read.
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
        for setting in snapshot.tuning where setting.moved {
            guard let tune = Tune(rawValue: setting.name) else {
                throw CorpusError.badSnapshot("a moved setting \(setting.name) no longer exists")
            }
            tuning[tune] = try TuningValues.value(setting.value, of: tune).get()
        }
        for (field, tune) in pins {
            guard case .text(let text) = look[field] else {
                throw CorpusError.badSnapshot("\(folder.lastPathComponent) has no \(field)")
            }
            tuning[tune] = try TuningValues.value(text, of: tune).get()
        }
        let (width, height) = try size(
            of: folder.appendingPathComponent(pngName, isDirectory: false))
        return SnapshotMoment(
            folder: folder, trackID: id, seconds: seconds, seed: seed, mapGiven: mapGiven,
            tuning: tuning, width: width, height: height, drawn: snapshot.frame.drawn)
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
