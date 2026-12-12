import Analysis
import Choreography
import Foundation
import Metadata

/// The director's survey (99v-a): for each corpus track, what the director did at each moment
/// of its structure (`SurveyMoments`), and how near each of its moves (`MoveRecorder`) falls to
/// one. No GPU: the director runs over the cached features as the timeline runs it.
enum DirectorSurvey {
    /// A moment counts as answered by the moves from `leadBeats` before it to a bar after it;
    /// the window a drop's moves are listed in runs from a bar before to `afterBars` after.
    static let leadBeats = 0.5
    static let afterBars = 2.0
    /// How long after a moment the camera's distance is followed, and the share of what it was
    /// that counts as deep in.
    static let followBars = 16.0
    static let deepIn: Float = 0.6
    /// The tracks whose drops the report lists move by move: the drum and bass of the DJ mix
    /// and the dubstep and 2-step.
    static let listed = [
        "27-edrush-chubrub", "28-edrush-full-force", "06-caspa-louder", "22-burial-archangel",
    ]
    /// The tracks run side by side: the map is made again for a cache of older sources, and
    /// the Mac is shared.
    static let width = 6

    /// What the camera, the spread and the kick did around a moment: the distance over the
    /// bar before, the least over `afterBars` after and when, the seconds within `followBars`
    /// it stayed under `deepIn` of the bar before's, and its fastest change, in stops a
    /// second; the spread and kick over the bar before and the two after, and the takeover's
    /// share of the look over the two after.
    struct Camera: Equatable {
        var before: Float
        var least: Float
        var toLeast: Double
        var deepSeconds: Double
        var fastest: Float
        var spreadBefore: Float
        var spreadAfter: Float
        var takeoverAfter: Float
        var kickBefore: Float
        var kickAfter: Float
        var ratio: Float { least / max(before, 1e-6) }
    }

    /// What the director did at a moment.
    struct Answer {
        var moment: SurveyMoment
        /// The moves from a bar before to `afterBars` after.
        var around: [SurveyMove]
        /// The moves that answer it, from `leadBeats` before to a bar after, the background's
        /// left out.
        var answers: [SurveyMove]
        var camera: Camera
        var lookBefore: String
        var lookAfter: String
        /// The answer's names, sorted, which say whether two moments got the same one.
        var signature: [String] { Array(Set(answers.map(\.name))).sorted() }
    }

    /// A move and the nearest moment of the structure, in beats, signed: positive after it.
    struct Nearest {
        var move: SurveyMove
        var moment: SurveyMoment?
        var beats: Double
    }

    /// One track's survey.
    struct Track {
        var id: String
        var title: String
        var character: String
        var seconds: Double
        var beatSeconds: Double
        var barBeats: Int
        /// What the map says of itself and where its features came from.
        var mapNote: String
        var moments: [SurveyMoment]
        var moves: [SurveyMove]
        var answers: [Answer]
        var nearest: [Nearest]
        var log: [String]
        var barSeconds: Double { beatSeconds * Double(barBeats) }
    }

    /// `track`'s cached features, read only, and its map. A cache made by the sources now, the
    /// one taken if kept, brings its map; one made by others brings its features, which only the live
    /// analysis makes, and the map is made now from the copy, so a change to the map's
    /// analysis since is in it. Nothing is written: a track with no cache fails, for the
    /// timeline to make one.
    static func load(
        _ track: CorpusManifest.Track, folder: URL, hash: String, framesPerSecond: Double
    ) throws -> (CorpusRun.Loaded, note: String) {
        let file = try CorpusManifest.file(of: track, in: folder)
        let stamp = try fileStamp(file.path)
        let features = CorpusPaths.features(in: folder)
        let prefix = FeatureCache.baseName(track.id, stamp: stamp, hash: "")
        let names = try FileManager.default.contentsOfDirectory(atPath: features.path)
        let suffix = FeatureCache.featuresSuffix
        let caches = names.filter { $0.hasPrefix(prefix) && $0.hasSuffix(suffix) }
        guard let kept = caches.first(where: { $0 == prefix + hash + suffix }) ?? caches.min()
        else {
            throw CorpusError.badCache(
                "no features of \(track.id); run ./scripts/visualizer-corpus timeline \(track.id)")
        }
        let base = String(kept.dropLast(suffix.count))
        let madeBy = String(base.dropFirst(prefix.count))
        let (featuresURL, mapURL) = FeatureCache.urls(base, in: features)
        let cache = try FeatureCache.read(
            features: featuresURL, map: mapURL, hash: madeBy,
            madeNow: madeBy != hash ? try mapFile(at: file) : nil)
        guard cache.framesPerSecond == framesPerSecond else {
            throw CorpusError.badCache("\(kept) is at \(cache.framesPerSecond) frames a second")
        }
        let note =
            madeBy != hash
            ? "features cached by sources \(madeBy), map made now by \(hash)"
            : "features and map cached"
        let identity = try RealTrack.track(at: file)
        return (
            CorpusRun.Loaded(
                file: file, cache: cache, identity: identity, seed: RealTrack.seed(identity),
                featureSeconds: 0), note
        )
    }

    /// The survey of `track`, loaded.
    static func survey(
        _ track: CorpusManifest.Track, loaded: CorpusRun.Loaded, note: String,
        framesPerSecond: Double = CorpusRun.framesPerSecond
    ) -> Track {
        let cache = loaded.cache
        var recorder = MoveRecorder(framesPerSecond: framesPerSecond)
        let run = DirectorTimeline.run(
            track: loaded.identity, seed: loaded.seed, map: cache.map,
            framesPerSecond: framesPerSecond,
            observe: { recorder.record(seconds: $0, direction: $1, trace: $2) },
            features: { frame in frame <= cache.features.count ? cache.features[frame - 1] : nil })
        return analyse(
            id: track.id,
            title: [loaded.identity.artist, loaded.identity.title].compactMap { $0 }.joined(
                separator: " — "),
            character: track.character.rawValue, map: cache.map, note: note, recorder: recorder,
            seconds: run.seconds, log: run.log)
    }

    /// The answers and nearest moments of a run `recorder` recorded over `map`.
    static func analyse(
        id: String, title: String, character: String, map: SongMap, note: String,
        recorder: MoveRecorder, seconds: Double, log: [String]
    ) -> Track {
        let beat = SurveyMoments.beatSeconds(map)
        let bar = beat * Double(SurveyMoments.barBeats(map))
        let moments = SurveyMoments.of(map)
        let moves = recorder.moves
        let answers = moments.map {
            answer($0, moves: moves, recorder: recorder, beat: beat, bar: bar)
        }
        let nearest = moves.map { move in
            let moment = moments.min {
                abs($0.seconds - move.seconds) < abs($1.seconds - move.seconds)
            }
            return Nearest(
                move: move, moment: moment,
                beats: moment.map { (move.seconds - $0.seconds) / beat } ?? .infinity)
        }
        var mapNote = note
        if let bars = map.deep?.bars {
            mapNote += String(
                format:
                    "; bars of %d at %.1f BPM (the director's grid %@), meter %.2f, downbeat %.2f, phrases of %d",
                bars.beatsPerBar, bars.grid.bpm,
                map.beats.map { String(format: "%.1f", $0.bpm) } ?? "none, its live clock",
                bars.meterConfidence, bars.downbeatConfidence, bars.phraseBars)
        } else {
            mapNote += map.deep == nil ? "; no deep map" : "; no bars"
        }
        return Track(
            id: id, title: title, character: character, seconds: seconds, beatSeconds: beat,
            barBeats: SurveyMoments.barBeats(map), mapNote: mapNote, moments: moments,
            moves: moves, answers: answers, nearest: nearest, log: log)
    }

    static func answer(
        _ moment: SurveyMoment, moves: [SurveyMove], recorder: MoveRecorder, beat: Double,
        bar: Double
    ) -> Answer {
        let t = moment.seconds
        let around = moves.filter { $0.seconds >= t - bar && $0.seconds <= t + afterBars * bar }
        let answers = around.filter {
            $0.seconds >= t - leadBeats * beat && $0.seconds <= t + bar
                && !SurveyMove.background.contains($0.name)
        }
        return Answer(
            moment: moment, around: around, answers: answers,
            camera: camera(at: t, recorder: recorder, bar: bar),
            lookBefore: recorder.look(at: t - beat).map(MoveRecorder.label) ?? "-",
            lookAfter: recorder.look(at: t + afterBars * bar).map(MoveRecorder.label) ?? "-")
    }

    /// What the camera, spread and kick did around `t` (`Camera`).
    static func camera(at t: Double, recorder: MoveRecorder, bar: Double) -> Camera {
        let fps = recorder.framesPerSecond
        let frames = recorder.frames
        func index(_ seconds: Double) -> Int {
            min(max(Int(seconds * fps) - 1, 0), max(frames.count - 1, 0))
        }
        func mean(_ range: ClosedRange<Int>, _ value: (MoveRecorder.Frame) -> Float) -> Float {
            frames.isEmpty ? 0 : frames[range].reduce(0) { $0 + value($1) } / Float(range.count)
        }
        guard !frames.isEmpty else {
            return Camera(
                before: 0, least: 0, toLeast: 0, deepSeconds: 0, fastest: 0, spreadBefore: 0,
                spreadAfter: 0, takeoverAfter: 0, kickBefore: 0, kickAfter: 0)
        }
        let before = index(t - bar)...index(t)
        let after = index(t)...index(t + afterBars * bar)
        let followed = index(t)...index(t + followBars * bar)
        let distanceBefore = mean(before, \.distance)
        let least = after.min { frames[$0].distance < frames[$1].distance } ?? index(t)
        var fastest: Float = 0
        for frame in after.dropFirst() {
            let stops = abs(log2(frames[frame].distance / max(frames[frame - 1].distance, 1e-6)))
            fastest = max(fastest, stops * Float(fps))
        }
        let deep = followed.filter { frames[$0].distance < deepIn * distanceBefore }.count
        return Camera(
            before: distanceBefore, least: frames[least].distance,
            toLeast: Double(least + 1) / fps - t, deepSeconds: Double(deep) / fps,
            fastest: fastest, spreadBefore: mean(before, \.spread),
            spreadAfter: mean(after, \.spread), takeoverAfter: mean(after, \.takeover),
            kickBefore: mean(before, \.kick),
            kickAfter: mean(after, \.kick))
    }
}
