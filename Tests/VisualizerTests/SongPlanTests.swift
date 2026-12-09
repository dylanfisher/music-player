import Foundation
import Testing

@testable import Analysis
@testable import Visualizer

/// The director planning from a song's map (ADR 0249), on hand-built maps and the generated
/// stand-ins, with the played position given each frame.
@Suite struct SongPlanTests {
    static let fps = DirectorTests.fps
    static let beat = 60.0 / 138

    /// One part of a hand-built map.
    struct Part {
        var start: Double
        var kind: SongSection.Kind
        var intensity: Float
        var dropRank: Int?
        var arrivalRank: Int?
    }

    /// A map of `duration` seconds in `parts`, each frame at its part's intensity, with a
    /// grid at 138 BPM from 0 when `grid`, and the character `calm`.
    static func map(
        duration: Double, _ parts: [Part], grid: Bool = true, calm: Float = 0.1
    ) -> SongMap {
        let count = SongMap.frameCount(durationSeconds: duration)
        let frames = (0..<count).map { index in
            let seconds = Double(index) / SongMap.framesPerSecond
            let part = parts.last { $0.start <= seconds }!
            let x = part.intensity
            return SongMap.Frame(
                intensity: x, level: 0.6 + 0.35 * x, low: 0.3 + 0.55 * x, onsetRate: 12 * x)
        }
        let sections = parts.indices.map { index in
            SongSection(
                startSeconds: parts[index].start,
                endSeconds: index + 1 < parts.count ? parts[index + 1].start : duration,
                kind: parts[index].kind, intensity: parts[index].intensity, rise: 0.5,
                dropRank: parts[index].dropRank, arrivalRank: parts[index].arrivalRank)
        }
        let beats =
            grid
            ? BeatGrid(
                firstSeconds: 0, beatSeconds: beat, count: Int(duration / beat), confidence: 0.8)
            : nil
        let hasDrops = parts.contains { $0.dropRank != nil }
        return SongMap(
            durationSeconds: duration, frames: frames, beats: beats, sections: sections,
            character: SongCharacter(
                calm: calm, hardness: 1 - calm, drops: hasDrops ? 1 : 0, pace: 0.7))
    }

    /// Hard techno that stops its kick from 60 s to 80 s, and its map: a breakdown, then the
    /// largest drop at 80 s.
    static let dropMap = map(
        duration: 120,
        [
            Part(start: 0, kind: .main, intensity: 0.9),
            Part(start: 60, kind: .breakdown, intensity: 0.15),
            Part(start: 80, kind: .drop, intensity: 0.95, dropRank: 1),
        ])
    static func lull(_ seconds: Double) -> LiveFeatures {
        DirectorTests.hardWithLull(seconds, lull: 20)
    }

    struct Run {
        var frames: [DirectorTests.Frame] = []
        var looks: [Look] = []
        var preparation: [Float] = []
        var locked: [Bool] = []
        var director: Director
    }

    /// The director over `source` for `seconds`, handed `map` at `mapAt`, playing at
    /// `position` of each time.
    static func run(
        seconds: Double, map: SongMap?, mapAt: Double = 0, base: TuningValues = TuningValues(),
        track: VisualizedTrack? = nil, position: (Double) -> Double = { $0 },
        source: (Double) -> LiveFeatures
    ) -> Run {
        var director = Director()
        director.startTrack(track, seed: 1)
        var shaping = AudioShaping()
        var run = Run(director: director)
        var beats = director.clock.beats
        for index in 0..<Int(seconds * fps) {
            let time = Double(index) / fps
            if let map, index == Int(mapAt * fps) { director.useMap(map) }
            let features = shaping.features(
                live: source(time), mode: .live, smoothingSeconds: base[.audioSmoothing],
                dt: 1 / fps)
            let direction = director.step(
                features: features, occupancy: nil, dt: Float(1 / fps), base: base,
                position: position(time))
            let now = director.clock.beats
            run.frames.append(
                DirectorTests.Frame(
                    time: time, direction: direction, beats: now, beatBegan: now != beats,
                    phraseBeats: director.phraseBeats))
            run.looks.append(director.looks.look)
            run.preparation.append(director.preparation)
            run.locked.append(director.clock.isLocked)
            beats = now
        }
        run.director = director
        return run
    }

    static func bursts(_ run: Run) -> [Double] {
        run.frames.filter { $0.direction.burst > 0 }.map(\.time)
    }

    @Test func aPlannedDropBurstsOnceOnItsFirstBeatPreparedAndThenLooksDifferent() throws {
        let run = Self.run(seconds: 110, map: Self.dropMap, source: Self.lull)
        let bursts = Self.bursts(run)
        try #require(bursts.count == 1, "\(bursts)")
        #expect(abs(bursts[0] - 80) <= 1 / Self.fps, "\(bursts)")
        let at = Int(bursts[0] * Self.fps)
        // The 8 beats before it gather, dim and slow the flock, rising to it.
        let lead = 8 * Self.beat
        #expect(run.preparation[at - Int(lead * Self.fps) - 30] == 0)
        #expect(run.preparation[at - 2] > 0.6, "\(run.preparation[at - 2])")
        #expect(run.looks[at + Int(Self.fps)].formation != run.looks[at - 1].formation)
        #expect(run.director.log.lines.contains { $0.contains("drop #1 in 8 beats") })
        #expect(run.director.log.lines.contains { $0.contains("map: 138 BPM, 3 sections, 1 drop") })
    }

    /// The same music live bursts at the kick's return; a calm map with no drops vouches for
    /// none.
    @Test func aCalmMapBurstsNothing() {
        #expect(Self.bursts(Self.run(seconds: 110, map: nil, source: Self.lull)).count == 1)
        let calm = Self.map(
            duration: 120,
            [
                Part(start: 0, kind: .main, intensity: 0.6),
                Part(start: 60, kind: .main, intensity: 0.3),
                Part(start: 80, kind: .main, intensity: 0.7),
            ], grid: false, calm: 0.85)
        let run = Self.run(seconds: 110, map: calm, source: Self.lull)
        #expect(Self.bursts(run).isEmpty, "\(Self.bursts(run))")
    }

    static let arrivalMap = map(
        duration: 120,
        [
            Part(start: 0, kind: .main, intensity: 0.5),
            Part(start: 60, kind: .breakdown, intensity: 0.1),
            Part(start: 80, kind: .main, intensity: 0.9, arrivalRank: 1),
        ], grid: false, calm: 0.8)

    @Test func anArrivalSwellsAndDoesntBurst() {
        var none = TuningValues()
        none[.arrivalSwell] = 0
        let swelled = Self.run(seconds: 85, map: Self.arrivalMap, source: DirectorTests.ambient)
        let flat = Self.run(
            seconds: 85, map: Self.arrivalMap, base: none, source: DirectorTests.ambient)
        #expect(Self.bursts(swelled).isEmpty)
        let swells = swelled.frames.filter { $0.direction.event == .swell }.map(\.time)
        #expect(swells.count == 1 && abs(swells[0] - 80) <= 1 / Self.fps, "\(swells)")
        // Its section starts in another look.
        #expect(
            swelled.looks[Int(81 * Self.fps)].formation
                != swelled.looks[Int(79.9 * Self.fps)].formation)
        let after = Int(82 * Self.fps)
        #expect(swelled.frames[after].direction.light > 1.3 * flat.frames[after].direction.light)
        #expect(
            swelled.frames[after].direction.topSpeed > flat.frames[after].direction.topSpeed)
    }

    /// A map handed over 30 s in moves no directed value faster than the director's own limit.
    @Test func aMapArrivingMidSongMovesNothingInAFrame() {
        let run = Self.run(seconds: 36, map: Self.dropMap, mapAt: 30, source: DirectorTests.hard)
        let window = Array(run.frames[Int(29 * Self.fps)...])
        let dt = Float(1 / Self.fps)
        for tune in Tune.allCases where window[0].direction.value(of: tune) != nil {
            let steepest = DirectorTests.steepest(tune, window)
            #expect(
                max(steepest.outside, steepest.within) <= DirectorTests.smoothest * dt,
                "\(tune.rawValue) stepped \(max(steepest.outside, steepest.within) / dt) spans a second"
            )
        }
        // A bar's downbeat flashes the light, map or none.
        for (last, frame) in zip(window, window.dropFirst()) where frame.direction.event != .bar {
            #expect(
                abs(log2(frame.direction.light / last.direction.light)) < 0.05,
                "the light jumped at \(frame.time), \(String(describing: frame.direction.event))")
        }
    }

    /// Played to 85 s, sought back to 70 s and played through the drop again: one burst each
    /// time it is reached.
    @Test func seekingBackPastADropFiresItAgainOnce() {
        func played(_ time: Double) -> Double { time < 85 ? time : time - 15 }
        let run = Self.run(
            seconds: 100, map: Self.dropMap, position: played, source: { Self.lull(played($0)) })
        let bursts = Self.bursts(run)
        #expect(bursts.count == 2, "\(bursts)")
        #expect(bursts.last.map { abs($0 - 95) <= 1 / Self.fps } == true, "\(bursts)")
    }

    @Test func withTheSwitchOffTheDirectorIsTheLiveOne() {
        var off = TuningValues()
        off[.planFromMap] = 0
        let live = Self.run(seconds: 100, map: nil, base: off, source: Self.lull)
        let mapped = Self.run(seconds: 100, map: Self.dropMap, base: off, source: Self.lull)
        #expect(live.frames.map(\.direction) == mapped.frames.map(\.direction))
    }

    /// With a grid the beat is locked from its first beat, and each beat begins on its frame;
    /// live, the kick takes seconds to lock.
    @Test func aGridLocksTheBeatFromTheFirstBeat() {
        let run = Self.run(seconds: 10, map: Self.dropMap, source: DirectorTests.hard)
        let live = Self.run(seconds: 10, map: nil, source: DirectorTests.hard)
        #expect(run.locked.allSatisfy { $0 })
        #expect(!live.locked[Int(Self.fps)])
        let began = run.frames.filter(\.beatBegan).map(\.time)
        #expect(began.count >= Int(10 / Self.beat), "\(began.count) beats")
        for (index, time) in began.enumerated() {
            #expect(
                abs(time - Double(index) * Self.beat) <= 1 / Self.fps, "beat \(index) at \(time)")
        }
    }

    /// A genre known for its drops gets a larger burst for the same drop.
    @Test func aDropGenreBurstsHarder() {
        let plain = Self.run(seconds: 85, map: Self.dropMap, source: Self.lull)
        let dubstep = Self.run(
            seconds: 85, map: Self.dropMap,
            track: VisualizedTrack(title: "t", artist: nil, genre: "Dubstep"), source: Self.lull)
        let sizes = [plain, dubstep].map { $0.frames.map(\.direction.burst).max() ?? 0 }
        #expect(sizes[0] > 0 && sizes[1] > sizes[0] * 1.2, "\(sizes)")
    }
}
