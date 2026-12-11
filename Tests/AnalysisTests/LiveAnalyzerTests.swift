import Foundation
import Testing

@testable import Analysis

/// Feeds `samples` in pieces of `piece`, calling `each` with the analyzer and the samples fed so
/// far after every piece.
private func feed(
    _ analyzer: LiveAnalyzer, _ samples: [Float], rate: Double, piece: Int = 800,
    each: (LiveAnalyzer, Int) -> Void = { _, _ in }
) {
    samples.withUnsafeBufferPointer { all in
        var offset = 0
        while offset < all.count {
            let count = min(piece, all.count - offset)
            analyzer.add(
                UnsafeBufferPointer(rebasing: all[offset..<offset + count]), sampleRateHz: rate)
            offset += count
            each(analyzer, offset)
        }
    }
}

private func tone(_ hz: Double, seconds: Double, rate: Double) -> [Float] {
    (0..<Int(seconds * rate)).map { Float(0.5 * sin(2 * .pi * hz * Double($0) / rate)) }
}

/// The middle of `band` in log frequency.
private func middleHz(_ band: Int) -> Double {
    let ratio = pow(LiveAnalyzer.highestHz / LiveAnalyzer.lowestHz, 1 / 16.0)
    return LiveAnalyzer.lowestHz * pow(ratio, Double(band) + 0.5)
}

private func loudest(_ bands: SIMD16<Float>) -> Int {
    (0..<16).max { bands[$0] < bands[$1] }!
}

/// A sine at the middle of each band is loudest in that band, at either rate the tap delivers.
@Test(arguments: [44_100.0, 48_000])
func aSineLandsInItsBand(rate: Double) {
    for band in 0..<16 {
        let analyzer = LiveAnalyzer(trackers: false)
        feed(analyzer, tone(middleHz(band), seconds: 0.5, rate: rate), rate: rate)
        let bands = analyzer.features.bands
        #expect(loudest(bands) == band, "\(middleHz(band)) Hz at \(rate) Hz: \(bands)")
        #expect(bands[band] > 0.8)
    }
}

/// Clicks every quarter second each raise an onset in every group within a display frame, and
/// nothing else does.
@Test(arguments: [44_100.0, 48_000])
func aClickTrainsOnsetsLandWithinAFrameOfTheClicks(rate: Double) {
    let period = Int(rate / 4)
    let clicks = (0..<12).map { period / 2 + $0 * period }
    var samples = [Float](repeating: 0, count: 12 * period)
    for click in clicks { samples[click] = 1 }
    var fired: [[Int]] = [[], [], []]
    let analyzer = LiveAnalyzer(trackers: false)
    feed(analyzer, samples, rate: rate, piece: LiveAnalyzer.hopSamples) { analyzer, fed in
        for group in 0..<3 where analyzer.features.onsets[group] == 1 { fired[group].append(fed) }
    }
    let frame = Int(rate / 60)
    for group in 0..<3 {
        #expect(fired[group].count == clicks.count, "group \(group) fired at \(fired[group])")
        for (click, onset) in zip(clicks, fired[group]) {
            #expect((click...click + frame).contains(onset), "group \(group): \(click), \(onset)")
        }
    }
}

/// Silence gives no bands, no level and no onsets, but reads as tapped.
@Test func silenceGivesNothing() {
    let analyzer = LiveAnalyzer(trackers: false)
    var onsets = 0
    feed(analyzer, [Float](repeating: 0, count: 96_000), rate: 48_000) { analyzer, _ in
        onsets += (0..<3).filter { analyzer.features.onsets[$0] > 0 }.count
    }
    #expect(onsets == 0)
    #expect(analyzer.features.bands == .zero)
    #expect(analyzer.features.level == 0)
    #expect(analyzer.features.isTapped)
}

/// A steady tone raises an onset as it starts and none while it holds.
@Test func aSteadyToneRaisesNoOnsetsWhileItHolds() {
    let analyzer = LiveAnalyzer(trackers: false)
    var late = 0
    feed(analyzer, tone(1_000, seconds: 2, rate: 48_000), rate: 48_000, piece: 256) {
        analyzer, fed in
        if fed > 4_800 { late += (0..<3).filter { analyzer.features.onsets[$0] == 1 }.count }
    }
    #expect(late == 0)
    #expect(analyzer.features.level > 0.9)
}

/// Silence after a tone lets the bands and level fall, slowly.
@Test func silenceAfterAToneLetsTheBandsFall() {
    let analyzer = LiveAnalyzer(trackers: false)
    feed(analyzer, tone(1_000, seconds: 0.5, rate: 48_000), rate: 48_000)
    let band = loudest(analyzer.features.bands)
    let held = analyzer.features.bands[band]
    analyzer.addSilence(seconds: 0.05)
    #expect(analyzer.features.bands[band] > held / 2)
    analyzer.addSilence(seconds: 1)
    #expect(analyzer.features.bands.max() < 0.05)
    #expect(analyzer.features.level < 0.05)
}

/// Feeds stereo `left` and `right` in pieces of `piece`, calling `each` after every piece.
private func feedStereo(
    _ analyzer: LiveAnalyzer, left: [Float], right: [Float], rate: Double, piece: Int = 800,
    each: (LiveAnalyzer, Int) -> Void = { _, _ in }
) {
    left.withUnsafeBufferPointer { leftAll in
        right.withUnsafeBufferPointer { rightAll in
            var offset = 0
            while offset < leftAll.count {
                let count = min(piece, leftAll.count - offset)
                analyzer.addStereo(
                    left: UnsafeBufferPointer(rebasing: leftAll[offset..<offset + count]),
                    right: UnsafeBufferPointer(rebasing: rightAll[offset..<offset + count]),
                    sampleRateHz: rate)
                offset += count
                each(analyzer, offset)
            }
        }
    }
}

/// Left-panned, right-panned, center-mono and wide out-of-phase signals produce expected per-group
/// pan and overall width.
@Test func stereoPanAndWidthTrackImage() {
    let rate = 48_000.0
    let frames = Int(0.5 * rate)
    let silence = [Float](repeating: 0, count: frames)
    let low = tone(100, seconds: 0.5, rate: rate)
    let mid = tone(800, seconds: 0.5, rate: rate)
    let high = tone(6_000, seconds: 0.5, rate: rate)

    // Hard left mid tone.
    let leftAnalyzer = LiveAnalyzer(trackers: false)
    feedStereo(leftAnalyzer, left: mid, right: silence, rate: rate)
    #expect(leftAnalyzer.features.stereo.pan[1] < -0.95)
    #expect(abs(leftAnalyzer.features.stereo.width - 0.5) < 0.05)

    // Hard right mid tone.
    let rightAnalyzer = LiveAnalyzer(trackers: false)
    feedStereo(rightAnalyzer, left: silence, right: mid, rate: rate)
    #expect(rightAnalyzer.features.stereo.pan[1] > 0.95)
    #expect(abs(rightAnalyzer.features.stereo.width - 0.5) < 0.05)

    // Center mono: pan 0, width 0.
    let centerAnalyzer = LiveAnalyzer(trackers: false)
    feedStereo(centerAnalyzer, left: mid, right: mid, rate: rate)
    #expect(abs(centerAnalyzer.features.stereo.pan[1]) < 0.01)
    #expect(centerAnalyzer.features.stereo.width < 0.01)

    // Wide out-of-phase (L = +x, R = -x): width near 1, pan near 0.
    let wideAnalyzer = LiveAnalyzer(trackers: false)
    let inverted = mid.map { -$0 }
    feedStereo(wideAnalyzer, left: mid, right: inverted, rate: rate)
    #expect(wideAnalyzer.features.stereo.width > 0.95)
    #expect(abs(wideAnalyzer.features.stereo.pan[1]) < 0.05)

    // Independent per-group pan: low left, mid center, high right simultaneously.
    let mixLeft = (0..<frames).map { low[$0] + 0.5 * mid[$0] }
    let mixRight = (0..<frames).map { 0.5 * mid[$0] + high[$0] }
    let splitAnalyzer = LiveAnalyzer(trackers: false)
    feedStereo(splitAnalyzer, left: mixLeft, right: mixRight, rate: rate)
    let pan = splitAnalyzer.features.stereo.pan
    #expect(pan[0] < -0.85, "expected low left pan, got \(pan)")
    #expect(abs(pan[1]) < 0.1, "expected mid center pan, got \(pan)")
    #expect(pan[2] > 0.85, "expected high right pan, got \(pan)")

    // Silence relaxes pan and width back toward zero.
    splitAnalyzer.addSilence(seconds: 1.5)
    #expect(abs(splitAnalyzer.features.stereo.pan[0]) < 0.05)
    #expect(abs(splitAnalyzer.features.stereo.pan[2]) < 0.05)
    #expect(splitAnalyzer.features.stereo.width < 0.05)
}

/// Alternating left and right clicks bias onsetBias to their side and decay between hits.
@Test func alternatingTransientsBiasOnsetToTheirSide() {
    let rate = 48_000.0
    let period = Int(rate / 4)
    let count = 8
    var left = [Float](repeating: 0, count: count * period)
    var right = [Float](repeating: 0, count: count * period)
    for index in 0..<count {
        let sample = period / 2 + index * period
        if index.isMultiple(of: 2) {
            left[sample] = 1
        } else {
            right[sample] = 1
        }
    }
    var biases: [Float] = []
    let analyzer = LiveAnalyzer(trackers: false)
    feedStereo(analyzer, left: left, right: right, rate: rate, piece: LiveAnalyzer.hopSamples) {
        analyzer, _ in
        if analyzer.features.onsets[1] == 1 {
            biases.append(analyzer.features.stereo.onsetBias)
        }
    }
    #expect(biases.count == count, "fired \(biases.count) onsets: \(biases)")
    for (index, bias) in biases.enumerated() {
        if index.isMultiple(of: 2) {
            #expect(bias < -0.9, "even hit \(index) should be left-biased, got \(bias)")
        } else {
            #expect(bias > 0.9, "odd hit \(index) should be right-biased, got \(bias)")
        }
    }
}
