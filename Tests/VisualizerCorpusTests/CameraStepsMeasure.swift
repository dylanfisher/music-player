import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import VisualizerCorpus

/// The camera's path frame by frame over the corpus, for the camera's two-step (item 15),
/// opt-in by `VISUALIZER_CAMERA_STEPS`: corpus ids, comma-separated. Each track's cached
/// features through the director at the cache's rate, as `FollowsMusicMeasure` runs them, and
/// the pose through a rig of its own as `DirectorTimeline` steps one (no floor: that needs the
/// GPU), the form's body followed as the renderer follows it, to
/// `.build/visualizer-corpus/camera-steps/<id>.tsv`: the eye and its way, the field of view,
/// the body's aim, the move layer and its tween, the pose without the move layer (a second
/// rig with none), and the look's change. `VISUALIZER_CORPUS_TUNE` sets levers. No GPU; the
/// copies are read only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_CAMERA_STEPS"] != nil),
    .largeStack)
struct CameraStepsMeasure {
    @Test func measure() throws {
        guard let asked = ProcessInfo.processInfo.environment["VISUALIZER_CAMERA_STEPS"] else {
            return
        }
        let manifest = try CorpusManifest.load()
        let ids = asked.split(separator: ",").map(String.init)
        let base = try SnapshotMoment.tuned(
            TuningValues(), ProcessInfo.processInfo.environment["VISUALIZER_CORPUS_TUNE"] ?? "")
        let folder = CorpusPaths.results.appendingPathComponent("camera-steps")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let tracks = try manifest.tracks(ids)
        // On threads of 8 MB, as a debug build's director needs (ADR 0288).
        _ = try CorpusRun.eachTrack(tracks) { track in
            let text = try Self.run(track.id, manifest: manifest, base: base)
            try text.write(
                to: folder.appendingPathComponent("\(track.id).tsv"), atomically: true,
                encoding: .utf8)
            print("\(track.id) done")
        }
    }

    static let header =
        "s\tbeats\tbpm\tex\tey\tez\tqx\tqy\tqz\tqw\tfov\taimx\taimy\tcut\tangle\televation"
        + "\tdistance\tpush\ttier\ttween\ttweenSeconds\ttweenElapsed\tsequence\tpath\tstutter"
        + "\tbx\tby\tbz\tbdist\tlooks\treason\tprogress\tlookSeconds\tmingles\tformation"
        + "\tcamera\tframed\tdrop\n"

    static func run(_ id: String, manifest: CorpusManifest, base: TuningValues) throws -> String {
        let track = try manifest.tracks([id])[0]
        let loaded = try CorpusRun.load(
            track, folder: CorpusPaths.folder, hash: try FeatureCache.sourceHash())
        let features = loaded.cache.features
        var director = Director(seed: loaded.seed)
        director.startTrack(loaded.identity, seed: loaded.seed)
        var shaping = AudioShaping()
        let rate = loaded.cache.framesPerSecond
        var (rig, bare) = (CameraRig(), CameraRig())
        var body = FormBody.Follow()
        var text = header
        let dt = Float(1 / rate)
        for frame in 1...features.count {
            let seconds = Double(frame) / rate
            if frame == 1 { director.useMap(loaded.cache.map) }
            let heard = shaping.features(
                live: features[frame - 1], mode: .live, smoothingSeconds: base[.audioSmoothing],
                dt: 1 / rate)
            let direction = director.step(
                features: heard, occupancy: nil, dt: dt, base: base, position: seconds)
            let tuning = DirectedTuning(base: base, direction: direction)
            var inputs = CameraRig.Inputs(
                dt: dt, tuning, orbits: base.isOn(.cameraOrbit), look: direction.look,
                organic: direction.shapeOrganic, ambience: direction.ambience,
                direction: direction, move: direction.camera)
            inputs.body = body.step(toward: direction.body, dt: dt)
            let pose = rig.step(inputs)
            inputs.move = CameraCuts.Frame()
            let without = bare.step(inputs)
            let cuts = director.cuts
            let looks = director.looks
            let eye = pose.camera.eye
            let way = pose.camera.orientation.vector
            let plain = without.camera.back
            let clock = director.clock
            let values: [String] = [
                String(format: "%.4f", seconds), "\(clock.beats)",
                String(format: "%.2f", 60 / clock.beatSeconds),
                String(format: "%.7f", eye.x), String(format: "%.7f", eye.y),
                String(format: "%.7f", eye.z), String(format: "%.8f", way.x),
                String(format: "%.8f", way.y), String(format: "%.8f", way.z),
                String(format: "%.8f", way.w), String(format: "%.5f", pose.fieldOfView),
                String(format: "%.5f", pose.aim.x), String(format: "%.5f", pose.aim.y),
                pose.cut ? "1" : "0", String(format: "%.5f", direction.camera.angle),
                String(format: "%.5f", direction.camera.elevation),
                String(format: "%.5f", direction.camera.distance),
                String(format: "%.4f", direction.camera.push),
                cuts.tier.map { "\($0)" } ?? "-",
                cuts.tween == nil ? "0" : "1",
                String(format: "%.3f", cuts.tween?.duration ?? 0),
                String(format: "%.3f", cuts.tween?.elapsed ?? 0),
                cuts.activeSequence.map { $0.pattern.rawValue } ?? "-",
                cuts.path == nil ? "0" : "1", cuts.stutter == nil ? "0" : "1",
                String(format: "%.8f", plain.x), String(format: "%.8f", plain.y),
                String(format: "%.8f", plain.z), String(format: "%.5f", without.camera.distance),
                "\(looks.changes)", looks.lastReason.rawValue,
                String(format: "%.4f", looks.progress), String(format: "%.3f", looks.easeTime),
                looks.mingles ? "1" : "0", looks.look.formation.rawValue,
                "\(looks.look.camera)", String(format: "%.4f", pose.framedDistance),
                String(format: "%.4f", director.dropMoves.closing),
            ]
            text += values.joined(separator: "\t") + "\n"
        }
        return text
    }
}
