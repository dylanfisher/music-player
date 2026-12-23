import Foundation

@testable import Analysis
@testable import Choreography

/// Generated music whose kit is away for some bars and comes back on bar `enters`, at any tempo,
/// with its map: the drums' courses, and a section that starts on the kit's bar or none.
struct DrumEntranceMusic {
    static let enters = 32
    static let bars = 44

    var bpm: Double
    var away: Int
    var onSection: Bool
    var hardness: Float = 0.79
    var drops: Float = 0.79

    var beat: Double { 60 / bpm }
    var bar: Double { 4 * beat }
    /// The second the kit comes in.
    var at: Double { Double(Self.enters) * bar }

    func plays(_ bar: Int) -> Bool { !(Self.enters - away..<Self.enters).contains(bar) }

    var map: SongMap {
        let duration = Double(Self.bars) * bar
        let x: Float = 0.42
        var parts = [SongPlanTests.Part(start: 0, kind: .main, intensity: 0.4)]
        if onSection { parts.append(.init(start: at, kind: .main, intensity: x)) }
        let sections = parts.indices.map {
            SongSection(
                startSeconds: parts[$0].start,
                endSeconds: $0 + 1 < parts.count ? parts[$0 + 1].start : duration,
                kind: .main, intensity: parts[$0].intensity, rise: 0.1, dropRank: nil,
                arrivalRank: nil)
        }
        let frame = SongMap.Frame(
            intensity: x, level: 0.6 + 0.35 * x, low: 0.3 + 0.55 * x, onsetRate: 12 * x)
        var map = SongMap(
            durationSeconds: duration,
            frames: Array(
                repeating: frame, count: SongMap.frameCount(durationSeconds: duration)),
            beats: BeatGrid(
                firstSeconds: 0, beatSeconds: beat, count: Int(duration / beat), confidence: 0.8),
            sections: sections,
            character: SongCharacter(calm: 0.1, hardness: hardness, drops: drops, pace: 0.83))
        map.deep = DirectorPhraseTests.deep(
            grid: map.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: sections)
        map.deep?.kick = course(4)
        map.deep?.hats = course(8)
        return map
    }

    /// The course of a drum that strikes `hits` times in each bar the kit plays.
    private func course(_ hits: Int) -> Course? {
        let times = (0..<Self.bars).filter(plays).flatMap { index in
            (0..<hits).map { (Double(index) + Double($0) / Double(hits)) * bar }
        }
        let duration = Double(Self.bars) * bar
        let rates = CourseCollector.hitsABar(
            times, barSeconds: bar, count: SoundLayers.secondCount(durationSeconds: duration))
        return Course(
            values: rates.map { $0 / DrumReading.fullHits },
            heard: rates.map { $0 >= CourseCollector.leastHits },
            heldSeconds: CourseCollector.heldSeconds, durationSeconds: duration)
    }

    /// The live features at `seconds`: a kick a beat and a snare on two and four while the kit
    /// plays, over a held bass and mids.
    func features(_ seconds: Double) -> LiveFeatures {
        let now = Int((seconds / beat + 1e-6).rounded(.down))
        let since = seconds - Double(now) * beat
        let isIn = plays(now / 4)
        let pulse = isIn ? Float(exp(-max(since, 0) / 0.08)) : 0
        let struck = isIn && since < 1 / 60 - 1e-6
        var bands = SIMD16<Float>(repeating: 0.45 + 0.1 * pulse)
        for band in Orbs.lowBands { bands[band] = (isIn ? 0.5 : 0.35) + 0.3 * pulse }
        var features = LiveFeatures(
            bands: bands, level: (isIn ? 0.75 : 0.65) + 0.05 * pulse,
            onsets: SIMD3(pulse, now % 2 == 1 ? pulse : 0, pulse), isTapped: true)
        let snare = struck && now % 2 == 1
        features.drums = DrumReading(
            kick: struck ? 0.8 : 0, snare: snare ? 0.8 : 0, hat: struck ? 0.6 : 0,
            kickConfidence: struck ? 0.4 : 0, snareConfidence: snare ? 0.5 : 0,
            hatConfidence: struck ? 0.5 : 0)
        return features
    }

    struct Frame {
        /// Beats from the kit's entrance.
        var beats: Double
        var direction: Direction
        /// The changes of look so far, the length of the last and its reason.
        var changes: Int
        var lookSeconds: Float
        var mingles: Bool
        var kickShare: Float
    }

    /// The director through this music from 40 beats before the kit to 16 after, its own step
    /// from the track's start.
    func direct(lever: Double, seed: UInt32 = 3, base: TuningValues = TuningValues()) -> [Frame] {
        var base = base
        base[.entranceAnswer] = lever
        var director = Director()
        director.startTrack(nil, seed: seed)
        director.useMap(map)
        let last = Int((at + 16 * beat) * 60)
        return (0..<last).compactMap { index in
            let seconds = Double(index) / 60
            let direction = director.step(
                features: features(seconds), occupancy: nil, dt: 1 / 60, base: base,
                position: seconds)
            let beats = (seconds - at) / beat
            guard beats >= -40 else { return nil }
            return Frame(
                beats: beats, direction: direction, changes: director.looks.changes,
                lookSeconds: director.looks.seconds, mingles: director.looks.mingles,
                kickShare: director.answerBudget.share(.kick))
        }
    }
}
