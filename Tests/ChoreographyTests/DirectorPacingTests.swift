import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The pace the director keeps its drifted values to (`Director.Paced`, ADR 0260).
extension DirectorTests {
    /// At a drift depth of 0 the pace changes nothing: over 300 s of the test pattern and of
    /// hard music, the director's drifted values are bit for bit the ones a second director
    /// gives unpaced, its pace started over every frame, which hands the values through.
    @Test(arguments: [false, true])
    func noDriftLeavesEveryValueUnpaced(hard: Bool) {
        var base = TuningValues()
        base[.driftDepth] = 0
        var paced = Director()
        var unpaced = Director()
        var shaping = AudioShaping()
        var differing: [String] = []
        for index in 0..<Int(300 * Self.fps) {
            let time = Double(index) / Self.fps
            let features = shaping.features(
                live: hard ? Self.hard(time) : Self.pattern(time), mode: .live,
                smoothingSeconds: base[.audioSmoothing], dt: 1 / Self.fps)
            unpaced.paced.started = false
            let shown = paced.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: base)
            let given = unpaced.step(
                features: features, occupancy: nil, dt: Float(1 / Self.fps), base: base)
            for tune in Director.Paced.tunes
            where shown.value(of: tune)!.bitPattern != given.value(of: tune)!.bitPattern {
                differing.append(
                    "\(tune.rawValue) at \(time) s: \(shown.value(of: tune)!) for "
                        + "\(given.value(of: tune)!)")
            }
        }
        #expect(differing.isEmpty, "\(differing.count) values paced: \(differing.prefix(5))")
    }

    /// After a comeback top speed and spread may move 6 spans a second for 2 s, twice the pace
    /// of the rest, and then 3 again: each jumps across its whole range at a burst and back
    /// 3 s later, with Path Speed beside them.
    @Test func aComebackLetsTopSpeedAndSpreadMoveTwiceAsFast() {
        let dt = Float(1 / Self.fps)
        let tunes: [Tune] = [.topSpeed, .spread, .pathSpeed]
        var pace = Director.Paced()
        var last = [Float](repeating: 0, count: tunes.count)
        var within = [Float](repeating: 0, count: tunes.count)
        var after = [Float](repeating: 0, count: tunes.count)
        for index in 0..<Int(5 * Self.fps) {
            let time = Float(index) * dt
            var direction = Direction(base: TuningValues())
            if index == 1 { direction.event = .burst(.drop) }
            let up = index >= 1 && time < 3
            for tune in tunes {
                let value = Float(up ? tune.range.upperBound : tune.range.lowerBound)
                switch tune {
                case .topSpeed: direction.topSpeed = value
                case .spread: direction.spread = value
                default: direction.pathSpeed = value
                }
            }
            pace.pace(&direction, dt: dt, drifting: true)
            for (slot, tune) in tunes.enumerated() {
                let value = direction.value(of: tune)!
                let span = Float(tune.range.upperBound - tune.range.lowerBound)
                let speed = index == 0 ? 0 : abs(value - last[slot]) / span / dt
                if time < 3 { within[slot] = max(within[slot], speed) }
                if time >= 3 { after[slot] = max(after[slot], speed) }
                last[slot] = value
            }
        }
        for slot in 0..<2 {
            #expect(
                within[slot] > Self.smoothest && within[slot] < Self.comebackSmoothest,
                "\(tunes[slot].rawValue) moved \(within[slot]) spans a second after a comeback")
        }
        #expect(within[2] < Self.smoothest, "Path speed moved \(within[2]) spans a second")
        for slot in 0..<3 {
            #expect(
                after[slot] > 0.9 * Self.smoothest && after[slot] < Self.smoothest,
                "\(tunes[slot].rawValue) moved \(after[slot]) spans a second out of a comeback")
        }
    }
}
