import Foundation
import Testing

@testable import Analysis

private let bpm = 128.0
private func bar(_ index: Int) -> Double { SongAudio.seconds(ofBar: index, bpm: bpm) }

/// A track with a quiet intro, a first drop, a breakdown, a build and a larger second drop,
/// and a quieter outro, 16 bars each but the build's 8.
private func sectionsTrack() -> SongAudio {
    var audio = SongAudio(seconds: bar(88))
    audio.groove(bars: 0..<16, bpm: bpm, kick: 0, hat: 0.05)
    audio.pad(from: 0, to: bar(16), gain: 0.03)
    audio.groove(bars: 16..<32, bpm: bpm, kick: 0.35, hat: 0.08)
    audio.tone(50, from: bar(16), to: bar(32), gain: 0.1)
    audio.pad(from: bar(32), to: bar(56), gain: 0.06)
    audio.noise(from: bar(48), to: bar(56), startGain: 0.005, endGain: 0.12)
    let beat = 60 / bpm
    for (bars, perBeat) in [(48..<52, 1), (52..<54, 2), (54..<56, 4)] {
        for step in (bars.lowerBound * 4 * perBeat)..<(bars.upperBound * 4 * perBeat) {
            audio.snare(at: Double(step) * beat / Double(perBeat), gain: 0.15)
        }
    }
    audio.groove(bars: 56..<72, bpm: bpm, kick: 0.9, hat: 0.15)
    audio.tone(50, from: bar(56), to: bar(72), gain: 0.3)
    audio.pad(from: bar(56), to: bar(72), gain: 0.06)
    audio.groove(bars: 72..<88, bpm: bpm, kick: 0.15, hat: 0.08)
    return audio
}

@Test func aTrackWithKnownSectionsMapsThem() {
    let map = sectionsTrack().map
    let expected: [(Double, SongSection.Kind)] = [
        (0, .intro), (bar(16), .drop), (bar(32), .breakdown), (bar(48), .build),
        (bar(56), .drop), (bar(72), .outro),
    ]
    #expect(map.sections.map(\.kind) == expected.map(\.1), "\(describe(map))")
    for (section, (start, _)) in zip(map.sections, expected) {
        #expect(abs(section.startSeconds - start) <= 60 / bpm, "\(describe(map))")
    }
    #expect(map.sections[4].dropRank == 1 && map.sections[1].dropRank == 2, "\(describe(map))")
}

/// Kicks at `bpm` from `start` for a minute give that tempo, and a grid whose beats land on
/// the kicks.
@Test(arguments: [100.0, 128, 140, 174])
func aClickTrainGivesItsTempoAndGrid(bpm: Double) throws {
    let start = 0.3
    var audio = SongAudio(seconds: 62)
    let beat = 60 / bpm
    let kicks = Array(stride(from: start, to: 61, by: beat))
    for kick in kicks { audio.kick(at: kick, gain: 0.5) }
    let map = audio.map
    let grid = try #require(map.beats, "\(describe(map))")
    #expect(abs(grid.bpm - bpm) < 0.1, "\(describe(map))")
    #expect(grid.confidence > 0.9, "\(describe(map))")
    #expect(grid.count >= kicks.count - 2, "\(describe(map))")
    for index in [0, grid.count / 2, grid.count - 1] {
        let seconds = grid.seconds(ofBeat: index)
        let nearest = kicks.min { abs($0 - seconds) < abs($1 - seconds) }!
        #expect(abs(nearest - seconds) < 0.015, "beat \(index) at \(seconds): \(describe(map))")
    }
}

/// Two minutes of noise swelling and fading every 20 seconds keep no beat, have no drop and
/// are calm.
@Test func beatlessSwellsGiveNoGridAndACalmCharacter() {
    var audio = SongAudio(seconds: 120)
    for start in stride(from: 0.0, to: 120, by: 20) {
        audio.noise(from: start, to: start + 10, startGain: 0.01, endGain: 0.08)
        audio.noise(from: start + 10, to: start + 20, startGain: 0.08, endGain: 0.01)
    }
    let map = audio.map
    #expect(map.beats == nil, "\(describe(map))")
    #expect(!map.sections.contains { $0.kind == .drop }, "\(describe(map))")
    #expect(map.character.calm >= 0.7, "\(describe(map))")
    #expect(map.character.hardness < 0.3 && map.character.drops == 0, "\(describe(map))")
}

/// A part that comes back after another is found as a return of the first.
@Test func aRepeatedSectionIsAReturn() {
    var audio = SongAudio(seconds: bar(48))
    audio.groove(bars: 0..<16, bpm: bpm, kick: 0.5, hat: 0.1)
    audio.tone(50, from: 0, to: bar(16), gain: 0.15)
    audio.pad(from: bar(16), to: bar(32), gain: 0.08)
    let beat = 60 / bpm
    for index in stride(from: 16 * 4 + 1, to: 32 * 4, by: 2) {
        audio.snare(at: Double(index) * beat, gain: 0.1)
    }
    audio.groove(bars: 32..<48, bpm: bpm, kick: 0.5, hat: 0.1)
    audio.tone(50, from: bar(32), to: bar(48), gain: 0.15)
    let map = audio.map
    #expect(map.sections.count == 3, "\(describe(map))")
    #expect(map.sections.last?.returnOf == 0, "\(describe(map))")
    #expect(map.sections[1].returnOf == nil, "\(describe(map))")
}

/// A map holds a frame a tenth of a second, and the kick track reads harder than calm.
@Test func aMapHasAFrameATenthOfASecond() {
    let audio = sectionsTrack()
    let map = audio.map
    #expect(map.frameCount == Int((audio.seconds * 10).rounded(.up)))
    #expect(map.frame(at: bar(60)).intensity > 0.9)
    #expect(map.frame(at: bar(40)).intensity < 0.2)
    #expect(map.section(at: bar(60)) == 4)
    #expect(map.character.hardness > map.character.calm, "\(describe(map))")
}

/// Ten minutes of one noisy pad whose level wanders by a quarter over half a minute is
/// one part, not a new one wherever the wander peaks.
@Test func aFlatPadWithSlowWanderIsFewSections() {
    var audio = SongAudio(seconds: 600)
    for second in 0..<600 {
        let wander =
            1 + 0.25 * sin(Double(second) / 4) + 0.2 * sin(Double(second) / 5.3) + 0.15
            * sin(Double(second) / 2.9)
        let start = Double(second)
        audio.noise(
            from: start, to: start + 1, startGain: 0.05 * wander, endGain: 0.05 * wander)
    }
    let map = audio.map
    #expect(map.sections.count <= 4, "\(describe(map))")
}

/// Real steps of level are each a section of their own, however long the track.
@Test func levelStepsAreEachASection() {
    var audio = SongAudio(seconds: 200)
    let gains = [0.02, 0.1, 0.03, 0.2, 0.06]
    for (index, gain) in gains.enumerated() {
        let start = Double(index) * 40
        audio.noise(from: start, to: start + 40, startGain: gain, endGain: gain)
    }
    let map = audio.map
    #expect(map.sections.count == gains.count, "\(describe(map))")
    for (section, index) in zip(map.sections, 0...) {
        #expect(abs(section.startSeconds - Double(index) * 40) < 3, "\(describe(map))")
    }
}

/// A calm track gets no drops, but the swell that climbs into its loudest part is an arrival.
@Test func aSwellOfACalmTrackIsAnArrivalNotADrop() {
    var audio = SongAudio(seconds: 300)
    audio.noise(from: 0, to: 80, startGain: 0.01, endGain: 0.01)
    audio.noise(from: 80, to: 130, startGain: 0.01, endGain: 0.04)
    audio.noise(from: 130, to: 200, startGain: 0.15, endGain: 0.15)
    audio.noise(from: 200, to: 300, startGain: 0.01, endGain: 0.01)
    let map = audio.map
    #expect(map.character.calm >= 0.6, "\(describe(map))")
    #expect(!map.sections.contains { $0.kind == .drop }, "\(describe(map))")
    let arrival = map.sections.first { $0.arrivalRank == 1 }
    #expect(arrival != nil, "\(describe(map))")
    #expect(abs((arrival?.startSeconds ?? 0) - 130) < 60, "\(describe(map))")
    #expect(map.sections.compactMap(\.arrivalRank).sorted().first == 1)
}

/// A kick at 85 BPM with a bass note between every other pair of kicks is 85 BPM, not 170: the notes
/// between fill the double's beats but aren't beats.
@Test func anOffBeatBassNoteDoesNotDoubleTheTempo() throws {
    var audio = SongAudio(seconds: 62)
    let beat = 60.0 / 85
    for (index, kick) in stride(from: 0.3, to: 61, by: beat).enumerated() {
        audio.kick(at: kick, gain: 0.5)
        if index % 2 == 0 {
            audio.tone(70, from: kick + beat / 2, to: kick + beat / 2 + 0.25, gain: 0.12)
        }
    }
    let map = audio.map
    let grid = try #require(map.beats, "\(describe(map))")
    #expect(abs(grid.bpm - 85) < 0.2, "\(describe(map))")
}

/// A kick at a known time is a beat within 2 ms of it, and a burst at a known time raises
/// the level of the frame at that time, or the next, most: beats and frames tell the time of playback.
@Test(arguments: [0.31, 0.37, 0.43, 0.49])
func aBeatIsFoundAtItsOwnTime(offset: Double) throws {
    var audio = SongAudio(seconds: 62)
    let kicks = Array(stride(from: offset, to: 61, by: 0.5))
    for kick in kicks { audio.kick(at: kick, gain: 0.5) }
    let map = audio.map
    let grid = try #require(map.beats, "\(describe(map))")
    for index in [0, grid.count / 2, grid.count - 1] {
        let seconds = grid.seconds(ofBeat: index)
        let nearest = kicks.min { abs($0 - seconds) < abs($1 - seconds) }!
        #expect(abs(seconds - nearest) < 0.002, "beat \(index) at \(seconds)")
    }
}

@Test(arguments: [0.23, 0.27, 0.33, 0.37])
func aBurstRaisesTheFrameAtItsTime(offset: Double) {
    var audio = SongAudio(seconds: 20)
    let bursts = Array(stride(from: offset + 1, to: 19, by: 1.0))
    for burst in bursts { audio.hat(at: burst, gain: 0.5) }
    let map = audio.map
    for burst in bursts {
        let index = Int(burst * 10)
        let loudest = (index - 2)...(index + 2)
        let frame = loudest.max { map.frame($0).level < map.frame($1).level }!
        // The level's attack takes up to a frame to show a burst.
        #expect([index, index + 1].contains(frame), "burst at \(burst) raised frame \(frame)")
    }
}

/// A time that isn't a number, or is far outside the track, reads a frame instead of
/// trapping.
@Test func aFrameAtAnUnusualTimeIsReadSafely() {
    let map = sectionsTrack().map
    #expect(map.frame(at: .nan) == map.frame(0))
    #expect(map.frame(at: .infinity) == map.frame(map.frameCount - 1))
    #expect(map.frame(at: -.infinity) == map.frame(0))
    #expect(map.frame(at: 1e300) == map.frame(map.frameCount - 1))
}

/// The range a map gives a live measure scales its own frames' mix to the intensity it holds.
@Test func theMixRangeScalesTheFramesToTheirIntensity() {
    let map = sectionsTrack().map
    let range = map.mixRange
    let radius = SongMapBuilder.smoothingRadius
    let frames = (0..<map.frameCount).map(map.frame)
    let mix = SongMapBuilder.mixes(
        smoothLevel: centeredMean(frames.map(\.level), radius: radius),
        smoothLow: centeredMean(frames.map(\.low), radius: radius),
        onsetRate: frames.map(\.onsetRate))
    #expect(range.highest > range.lowest)
    for index in stride(from: 0, to: frames.count, by: 50)
    where frames[index].level >= IntensityMix.silentLevel {
        let scaled = IntensityMix.scaled(
            mix[index], lowest: range.lowest, highest: range.highest)
        #expect(abs(scaled - frames[index].intensity) < 0.03, "frame \(index)")
    }
}
