import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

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
    audio.noise(from: bar(48), to: bar(56), startGain: 0.005, endGain: 0.25)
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

/// Two minutes of a pad swelling and fading every 20 seconds keep no beat, have no drop and
/// are calm. (White noise isn't ambient: it gives an onset in some band every tenth of a
/// second, where the owner's ambient tracks give two a second.)
@Test func beatlessSwellsGiveNoGridAndACalmCharacter() {
    var audio = SongAudio(seconds: 120)
    for start in stride(from: 0.0, to: 120, by: 20) {
        audio.swell(from: start, to: start + 10, startGain: 0.05, endGain: 0.4)
        audio.swell(from: start + 10, to: start + 20, startGain: 0.4, endGain: 0.05)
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
    audio.swell(from: 0, to: 80, startGain: 0.05, endGain: 0.05)
    audio.swell(from: 80, to: 130, startGain: 0.05, endGain: 0.2)
    audio.swell(from: 130, to: 200, startGain: 0.75, endGain: 0.75)
    audio.swell(from: 200, to: 300, startGain: 0.05, endGain: 0.05)
    // A soft hit at uneven gaps, under two a second as the owner's ambient tracks give,
    // louder in the loud part.
    var note = 0.25
    for gap in Array(repeating: [0.4, 0.9, 0.6, 1.1, 0.7], count: 100).joined() where note < 300 {
        audio.hat(at: note, gain: (130..<200).contains(note) ? 0.3 : 0.03)
        note += gap
    }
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

/// A beat whose tempo drifts from 112 to 132 BPM and back, under swells a minute apart, as
/// "Breathe" does: it may get no grid, but its hits make it not calm, and its intensity spans
/// its swells (ADR 0248).
@Test func aDriftingBeatWithSwellsIsNotCalm() {
    var audio = SongAudio(seconds: 240)
    var seconds = 0.3
    while seconds < 239 {
        let swell = 0.5 - 0.5 * cos(2 * .pi * seconds / 60)
        audio.kick(at: seconds, gain: 0.1 + 0.6 * swell)
        audio.hat(at: seconds + 0.12, gain: 0.03 + 0.1 * swell)
        audio.hat(at: seconds + 0.25, gain: 0.03 + 0.1 * swell)
        let bpm = 122 + 10 * sin(2 * .pi * seconds / 45)
        seconds += 60 / bpm
    }
    audio.swell(from: 0, to: 240, startGain: 0.1, endGain: 0.1)
    let map = audio.map
    #expect(map.character.calm < 0.3, "\(describe(map))")
    #expect(map.character.pace > 0.5, "\(describe(map))")
    // At a swell's top and the trough after it.
    #expect(
        map.frame(at: 150).intensity - map.frame(at: 180).intensity > 0.5,
        "\(map.frame(at: 150).intensity) \(map.frame(at: 180).intensity)")
}

/// A flat pad with no beat is calm and slow.
@Test func aFlatPadIsCalmAndSlow() {
    var audio = SongAudio(seconds: 120)
    audio.swell(from: 0, to: 120, startGain: 0.3, endGain: 0.3)
    let map = audio.map
    #expect(map.character.calm > 0.8, "\(describe(map))")
    #expect(map.character.pace < 0.1, "\(describe(map))")
    #expect(map.peakStretches.isEmpty, "\(describe(map))")
}

/// An A/B/A/B/C/B song structure links every returning verse to the first A and every returning
/// chorus (including a slightly louder final chorus) to the first B, leaving the bridge C
/// unmatched.
@Test func verseChorusBridgeRepeatsLinkToFirstOccurrence() {
    let songBPM = 120.0
    let sectionBars = 12
    func sBar(_ index: Int) -> Double { SongAudio.seconds(ofBar: index, bpm: songBPM) }
    var audio = SongAudio(seconds: sBar(sectionBars * 6))
    let beat = 60.0 / songBPM

    func addVerse(bars: Range<Int>) {
        // Sparser verse: half-time kick, light hat, low bass and mid vocal-register tone.
        for index in stride(from: bars.lowerBound * 4, to: bars.upperBound * 4, by: 2) {
            audio.kick(at: Double(index) * beat, gain: 0.22)
        }
        audio.tone(110, from: sBar(bars.lowerBound), to: sBar(bars.upperBound), gain: 0.08)
        audio.tone(220, from: sBar(bars.lowerBound), to: sBar(bars.upperBound), gain: 0.06)
    }

    func addChorus(bars: Range<Int>, boost: Double = 1.0) {
        audio.groove(bars: bars, bpm: songBPM, kick: 0.65 * boost, hat: 0.16 * boost)
        for index in stride(from: bars.lowerBound * 4 + 1, to: bars.upperBound * 4, by: 2) {
            audio.snare(at: Double(index) * beat, gain: 0.22 * boost)
        }
        for hz in [440.0, 554.37, 659.25, 880.0] {
            audio.tone(
                hz, from: sBar(bars.lowerBound), to: sBar(bars.upperBound), gain: 0.07 * boost)
        }
    }

    func addBridge(bars: Range<Int>) {
        audio.pad(from: sBar(bars.lowerBound), to: sBar(bars.upperBound), gain: 0.04)
        audio.tone(311.13, from: sBar(bars.lowerBound), to: sBar(bars.upperBound), gain: 0.03)
    }

    // A (0), B (1), A (2), B (3), C (4), B louder (5).
    addVerse(bars: 0..<12)
    addChorus(bars: 12..<24, boost: 1.0)
    addVerse(bars: 24..<36)
    addChorus(bars: 36..<48, boost: 1.0)
    addBridge(bars: 48..<60)
    addChorus(bars: 60..<72, boost: 1.25)

    let map = audio.map
    #expect(map.sections.count == 6, "\(describe(map))")
    guard map.sections.count == 6 else { return }
    #expect(map.sections[0].returnOf == nil, "\(describe(map))")
    #expect(map.sections[1].returnOf == nil, "\(describe(map))")
    #expect(map.sections[2].returnOf == 0, "\(describe(map))")
    #expect(map.sections[3].returnOf == 1, "\(describe(map))")
    #expect(map.sections[4].returnOf == nil, "\(describe(map))")
    #expect(map.sections[5].returnOf == 1, "\(describe(map))")
}

/// A short quiet rest immediately before a drop is recorded on that drop section, while a drop
/// with no pre-drop silence records none.
@Test func preDropRestIsDetectedBeforeADrop() {
    var audio = SongAudio(seconds: bar(72))
    let beat = 60.0 / bpm
    // Quiet intro (0..<16) -> moderate groove (16..<32) -> breakdown + build (32..<48) ->
    // 1.5 s silence rest right before bar 48 -> big drop (48..<64) -> outro (64..<72).
    audio.groove(bars: 0..<16, bpm: bpm, kick: 0, hat: 0.04)
    audio.pad(from: 0, to: bar(16), gain: 0.03)
    audio.groove(bars: 16..<32, bpm: bpm, kick: 0.35, hat: 0.08)
    audio.tone(50, from: bar(16), to: bar(32), gain: 0.1)
    audio.pad(from: bar(32), to: bar(48) - 1.5, gain: 0.06)
    audio.noise(from: bar(40), to: bar(48) - 1.5, startGain: 0.01, endGain: 0.25)
    for step in (40 * 4)..<(48 * 4) {
        let time = Double(step) * beat
        if time < bar(48) - 1.5 {
            audio.snare(at: time, gain: 0.18)
        }
    }
    // 1.5 s rest from bar(48) - 1.5 to bar(48), then drop.
    audio.groove(bars: 48..<64, bpm: bpm, kick: 0.9, hat: 0.15)
    audio.tone(50, from: bar(48), to: bar(64), gain: 0.3)
    audio.pad(from: bar(48), to: bar(64), gain: 0.06)
    audio.groove(bars: 64..<72, bpm: bpm, kick: 0.15, hat: 0.06)

    let map = audio.map
    let mainDrop = map.sections.first { $0.kind == .drop && $0.dropRank == 1 }
    #expect(mainDrop != nil, "\(describe(map))")
    if let rest = mainDrop?.preDropRestSeconds {
        #expect((0.8...2.4).contains(rest), "expected ~1.5 s rest, got \(rest): \(describe(map))")
    } else {
        Issue.record("expected preDropRestSeconds on main drop: \(describe(map))")
    }

    // The standard sectionsTrack has a continuous build into its main drop with no silence rest.
    let standardMap = sectionsTrack().map
    let standardMainDrop = standardMap.sections.first { $0.kind == .drop && $0.dropRank == 1 }
    #expect(standardMainDrop?.preDropRestSeconds == nil, "\(describe(standardMap))")
}

/// Peak-intensity stretches identify the sustained high-energy climax of a track and survive
/// Codable round-trips.
@Test func peakStretchesIdentifyClimaxAndRoundTrip() throws {
    let map = sectionsTrack().map
    #expect(!map.peakStretches.isEmpty, "\(describe(map))")
    let mainDrop = try #require(map.sections.first { $0.kind == .drop && $0.dropRank == 1 })
    let overlapsMainDrop = map.peakStretches.contains { stretch in
        stretch.startSeconds < mainDrop.endSeconds && stretch.endSeconds > mainDrop.startSeconds
            && stretch.endSeconds - stretch.startSeconds >= 4.0 && stretch.peakIntensity >= 0.85
    }
    #expect(overlapsMainDrop, "stretches: \(map.peakStretches)\n\(describe(map))")

    let data = try PropertyListEncoder().encode(map)
    let decoded = try PropertyListDecoder().decode(SongMap.self, from: data)
    #expect(decoded == map)
}

/// A quiet breakdown longer than the 4 s pre-drop rest window is not truncated by
/// `advancePastLeadingRests` and does not report a short `preDropRestSeconds`.
@Test func longQuietBreakdownIsNotTruncatedAsAPreDropRest() {
    let frameSeconds = 0.1
    let duration = 60.0
    let count = Int(duration / frameSeconds)
    let dimensions = SongMapBuilder.profileDimensions
    var profiles = [Float](repeating: 0, count: count * dimensions)
    var intensity = [Float](repeating: 0, count: count)
    var hitRate = [Float](repeating: 0, count: count)
    var level = [Float](repeating: 0, count: count)

    // 0-20 s: loud groove. 20-36 s: 16 s quiet breakdown (> 4 s). 36-60 s: loud drop.
    for frame in 0..<count {
        let t = Double(frame) * frameSeconds
        let loud = t < 20.0 || t >= 36.0
        level[frame] = loud ? 0.85 : 0.10
        intensity[frame] = loud ? 0.90 : 0.05
        hitRate[frame] = loud ? 3.0 : 0.0
        for d in 0..<dimensions {
            profiles[frame * dimensions + d] = loud ? 0.70 : 0.05
        }
    }

    let sections = SectionFinder.sections(
        profiles: profiles, dimensions: dimensions, intensity: intensity, hitRate: hitRate,
        level: level, frameSeconds: frameSeconds, durationSeconds: duration,
        beat: TrackBeat(grid: nil, spans: nil),
        allowsDrops: true)
    #expect(sections.count == 3, "sections: \(sections)")
    guard sections.count == 3 else { return }
    #expect(sections[1].kind == .breakdown)
    #expect(
        abs(sections[1].startSeconds - 20.0) <= 1.0, "breakdown start: \(sections[1].startSeconds)")
    #expect(abs(sections[2].startSeconds - 36.0) <= 1.0, "drop start: \(sections[2].startSeconds)")
    #expect(sections[2].preDropRestSeconds == nil)
}

/// The last hops' windows reach past the audio, so a fitted grid can end on a beat after the
/// song; the map keeps only the beats within it, so it reads back.
@Test func aGridEndsByTheSongsEnd() throws {
    let grid = BeatGrid(firstSeconds: 0.5, beatSeconds: 0.5, count: 10, confidence: 1)
    #expect(grid.ending(by: 4.99)?.count == 9)
    #expect(grid.ending(by: 6)?.count == 10)
    #expect(grid.ending(by: 0.4) == nil)
}

/// The map reads the trackers for its courses of the drums and the notes alone (ADR 0504, ADR
/// 0507), so leaving them out changes nothing else in it.
@Test func theTrackersChangeNothingInTheMap() {
    var audio = SongAudio(seconds: bar(16))
    audio.groove(bars: 0..<8, bpm: bpm, kick: 0, hat: 0.05)
    audio.groove(bars: 8..<16, bpm: bpm, kick: 0.6, hat: 0.1)
    audio.tone(50, from: bar(4), to: bar(16), gain: 0.2)
    audio.pad(from: 0, to: bar(16), gain: 0.05)
    func map(trackers: Bool) -> SongMap {
        let builder = SongMapBuilder(rateHz: SongAudio.rateHz, trackers: trackers)
        audio.samples.withUnsafeBufferPointer { builder.add($0) }
        return builder.finish(durationSeconds: audio.seconds)
    }
    let without = map(trackers: false)
    #expect(!without.sections.isEmpty)
    var with = map(trackers: true)
    #expect(with.deep?.kick != nil && without.deep?.kick == nil)
    with.deep?.kick = nil
    with.deep?.snare = nil
    with.deep?.tomClap = nil
    with.deep?.breaks = nil
    with.deep?.register = nil
    with.deep?.bassPitch = nil
    with.deep?.sweep = nil
    with.deep?.hits = nil
    with.deep?.figures = nil
    #expect(without == with)
}

extension SongAudio {
    /// The map of the samples, as the mapper makes it from a file.
    var map: SongMap {
        let builder = SongMapBuilder(rateHz: Self.rateHz)
        samples.withUnsafeBufferPointer { builder.add($0) }
        return builder.finish(durationSeconds: seconds)
    }

    /// The beat of the samples, as the mapper finds it: the felt grid, the tempo's grid and
    /// how sure the mids are that the tempo is the double.
    var beats: BeatGrid.Found {
        let builder = SongMapBuilder(rateHz: Self.rateHz)
        samples.withUnsafeBufferPointer { builder.add($0) }
        return builder.beats()
    }
}

/// The map keeps the low peaks a grid is fitted to (ADR 0301): on a groove, one within 20 ms
/// of each kick, to 10 ms, and a gap longer than 16 bits of steps holds. Fails if the builder
/// passes no peaks to the map (`lowPeaks:` left out).
@Test func theMapKeepsTheKicksAsLowPeaks() throws {
    var audio = SongAudio(seconds: bar(8))
    audio.groove(bars: 0..<8, bpm: bpm, kick: 0.6, hat: 0.05)
    let map = audio.map
    let kicks = (0..<32).map { Double($0) * 60 / bpm }
    let found = kicks.filter { kick in map.lowPeaks.contains { abs($0 - kick) < 0.02 } }
    #expect(found.count >= 30, "\(found.count) of 32 kicks: \(map.lowPeaks)")
    #expect(map.lowPeaks.allSatisfy { abs($0 * 100 - ($0 * 100).rounded()) < 1e-6 })
    let peaks = [0.5, 0.5, 700.25, 1400.5]
    #expect(SongMap.decodePeaks(SongMap.encodePeaks(peaks)) == peaks)
}
