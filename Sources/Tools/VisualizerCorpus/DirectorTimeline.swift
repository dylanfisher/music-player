import Analysis
import Choreography
import Foundation

/// The timeline depth of a corpus run (ADR 0273): the director alone over a whole track, from
/// its features and its map, frame by frame as the view would step it, with no GPU. The map is
/// handed over at the first frame, as the app maps a file before it plays.
enum DirectorTimeline {
    /// The stretch the quietest and loudest moments are the middle of, and the opening they
    /// skip while the intensity settles.
    static let stretchSeconds = 8.0
    static let settleSeconds = 10.0

    /// What a run gives.
    struct Run {
        var seconds: Double
        var framesPerSecond: Double
        var seed: UInt32
        var causes: [Cause]
        var moments: [FlaggedMoment]
        var recorder: TimelineRecorder
        /// The director's own log, its lines in order.
        var log: [String]
        /// The director's plan at the end, its score as laid from the map; nil with no map.
        var plan: SongPlan?
    }

    /// The director, seeded with `seed`, over `features`, which gives frame `n`'s features
    /// (from 1) or nil past the end, with `map`, at `framesPerSecond`, with the panel's `base`.
    /// `windows` join the moments; `observe` sees each frame's time, direction and trace.
    static func run(
        track: VisualizedTrack, seed: UInt32, map: SongMap?, framesPerSecond: Double,
        base: TuningValues = TuningValues(), windows: [CorpusManifest.Window] = [],
        observe: (Double, Direction, DirectorTrace) -> Void = { _, _, _ in },
        features: (Int) throws -> LiveFeatures?
    ) rethrows -> Run {
        var director = Director(seed: seed)
        director.startTrack(track, seed: seed)
        var shaping = AudioShaping()
        var causes = CauseRecorder(framesPerSecond: framesPerSecond)
        var recorder = TimelineRecorder(framesPerSecond: framesPerSecond)
        // The camera as the director's values pose it, with no floor: that needs the GPU.
        var rig = CameraRig()
        var log = director.log.lines
        var written = director.log.written
        var frame = 0
        var seconds = 0.0
        while true {
            frame += 1
            guard let live = try features(frame) else { break }
            seconds = Double(frame) / framesPerSecond
            if let map, frame == 1 { director.useMap(map) }
            let heard = shaping.features(
                live: live, mode: .live, smoothingSeconds: base[.audioSmoothing],
                dt: 1 / framesPerSecond)
            let direction = director.step(
                features: heard, occupancy: nil, dt: Float(1 / framesPerSecond), base: base,
                position: map == nil ? nil : seconds)
            let trace = director.trace(direction)
            observe(seconds, direction, trace)
            let pose = rig.step(
                CameraRig.Inputs(
                    dt: Float(1 / framesPerSecond),
                    DirectedTuning(base: base, direction: direction),
                    orbits: base.isOn(.cameraOrbit), look: direction.look,
                    organic: direction.shapeOrganic, ambience: direction.ambience,
                    direction: direction, move: direction.camera))
            let started = recorder.record(
                seconds: seconds, direction: direction, trace: trace, camera: CameraReading(pose))
            causes.record(
                seconds: seconds, features: heard, direction: direction, trace: trace,
                lookStarted: started)
            if director.log.written != written {
                log += director.log.lines(after: written) ?? ["(log lines lost)"]
                written = director.log.written
            }
        }
        causes.finish(at: seconds)
        recorder.finish(at: seconds)
        return Run(
            seconds: seconds, framesPerSecond: framesPerSecond, seed: seed, causes: causes.causes,
            moments: moments(recorder, map: map, windows: windows), recorder: recorder, log: log,
            plan: director.plan)
    }

    /// Each look's start, each shape's showing, each burst, the quietest and loudest
    /// stretches' middles and the windows' starts, in time order.
    static func moments(
        _ recorder: TimelineRecorder, map: SongMap?, windows: [CorpusManifest.Window]
    ) -> [FlaggedMoment] {
        let points = recorder.points
        func at(_ seconds: Double) -> TimelineRecorder.Point? {
            points.last { $0.seconds <= seconds } ?? points.first
        }
        func moment(_ seconds: Double, _ kind: FlaggedMoment.Kind, _ label: String) -> FlaggedMoment
        {
            let point = at(seconds)
            let section = map?.sections.last { $0.startSeconds <= seconds }
            return FlaggedMoment(
                seconds: seconds, kind: kind, label: label, look: point?.look ?? "-",
                section: section?.kind.rawValue ?? "-", leads: leads(point))
        }
        var moments = recorder.looks.map { moment($0.seconds, .look, $0.label) }
        moments += recorder.showings.map {
            moment(
                $0.start, .shape,
                String(format: "%@ held %.1f s", $0.formation.rawValue, $0.held)
                    + ($0.counted ? "" : " (under 8 beats)"))
        }
        moments += recorder.bursts.map { moment($0.seconds, .burst, $0.reason) }
        if let (quiet, loud) = stretches(points) {
            moments.append(moment(quiet, .quiet, "quietest \(Int(stretchSeconds)) s"))
            moments.append(moment(loud, .loud, "loudest \(Int(stretchSeconds)) s"))
        }
        moments += windows.map { moment($0.startSeconds, .window, $0.why) }
        return moments.sorted { $0.seconds < $1.seconds }
    }

    /// Who the lead voice says leads each channel the eye follows (rule 12, 99u2).
    static func leads(_ point: TimelineRecorder.Point?) -> String {
        point?.leads ?? "-"
    }

    /// The middles of the quietest and loudest `stretchSeconds` of intensity after
    /// `settleSeconds`; nil for a track too short to have one.
    static func stretches(_ points: [TimelineRecorder.Point]) -> (Double, Double)? {
        let settled = points.filter { $0.seconds >= settleSeconds }
        let width = Int(stretchSeconds * TimelineRecorder.seriesPerSecond)
        guard settled.count >= width else { return nil }
        var sum = settled.prefix(width).reduce(Float(0)) { $0 + $1.intensity }
        var quiet = (sum, 0)
        var loud = (sum, 0)
        for start in 1...(settled.count - width) {
            sum += settled[start + width - 1].intensity - settled[start - 1].intensity
            if sum < quiet.0 { quiet = (sum, start) }
            if sum > loud.0 { loud = (sum, start) }
        }
        return (settled[quiet.1 + width / 2].seconds, settled[loud.1 + width / 2].seconds)
    }
}
