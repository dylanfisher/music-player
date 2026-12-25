import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The drops the bass makes alone (ADR 0576), on a hand-built map: hard music whose drums never
/// stop and whose bass goes for some seconds and comes back.
@Suite(.largeStack) struct BassDropsTests {
    static let back = 70.0

    /// The bass gone for `gone` seconds before `back`, the low bands falling by `lows` with it. The
    /// intensity falls as it comes back, as it does where the drums thin out.
    static func map(gone: Double = 10, lows: Float = 0.25, calm: Float = 0.05) -> SongMap {
        func isGone(_ seconds: Double) -> Bool { (back - gone..<back).contains(seconds) }
        var map = FoundDropsTests.map(duration: 140, calm: calm) { _ in 0.7 }
        let frames = (0..<map.frameCount).map { index in
            let at = Double(index) / SongMap.framesPerSecond
            return SongMap.Frame(
                intensity: at < back ? 0.7 : 0.4, level: 0.9, low: isGone(at) ? 0.88 - lows : 0.88,
                onsetRate: at < back ? 8 : 5)
        }
        map = SongMap(
            durationSeconds: 140, frames: frames, beats: map.beats, sections: map.sections,
            character: map.character)
        func layer(_ strength: (Double) -> UInt8) -> SoundLayers.Layer {
            SoundLayers.Layer(
                reader: .musicUnderstanding, strength: Data((0..<140).map { strength(Double($0)) }),
                present: [])
        }
        map.layers = SoundLayers(
            voice: nil, drums: layer { _ in 190 }, bass: layer { isGone($0) ? 25 : 195 })
        return map
    }

    static func found(_ map: SongMap) -> [SongPlan.Event] {
        FoundDropsTests.plan(map).events.filter { $0.found == .bass }
    }

    /// The bass coming back whole is a drop on its beat; a short gap, one the low bands hardly show
    /// and one in calm music are none.
    @Test func theBassComingBackIsADrop() throws {
        let events = Self.found(Self.map())
        try #require(events.count == 1)
        #expect(abs(events[0].seconds - Self.back) <= 0.6, "\(events[0].seconds)")
        #expect(events[0].isDrop && events[0].size >= FoundDrops.sizes.lowerBound)
        #expect(Self.found(Self.map(gone: 3)).isEmpty)
        #expect(Self.found(Self.map(lows: 0.1)).isEmpty)
        #expect(Self.found(Self.map(calm: 0.8)).isEmpty)
    }

    /// The director bursts on it.
    @Test func theDirectorBurstsOnIt() {
        var director = Director()
        director.startTrack(nil, seed: 3)
        let map = Self.map()
        director.useMap(map)
        var bursts: [Double] = []
        for index in 0..<Int(75 * 60) {
            let seconds = Double(index) / 60
            let frame = map.frame(at: seconds)
            let beats = seconds * 2
            let kick: Float = beats - beats.rounded(.down) < 0.03 ? 0.8 : 0
            let direction = director.step(
                features: LiveFeatures(
                    bands: SIMD16(repeating: frame.low), level: frame.level,
                    onsets: SIMD3(kick, 0, 0), isTapped: true),
                occupancy: nil, dt: 1 / 60, base: TuningValues(), position: seconds)
            if direction.burst > 0, seconds > 55, bursts.isEmpty { bursts.append(seconds) }
        }
        #expect(bursts.contains { abs($0 - Self.back) < 1 }, "\(bursts)")
    }
}
