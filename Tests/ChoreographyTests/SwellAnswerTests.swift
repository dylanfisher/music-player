import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A synth swell read from the live features and answered by gathering the flock as it rises
/// and loosening it as it falls (`SynthSwell`, `SwellAnswer`, ADR 0468).
@Suite(.largeStack) struct SwellAnswerTests {
    static let dt: Float = 1.0 / 60

    /// A pad under steady bass whose mids and highs swell over 8 s from 1 s, brightest at
    /// 5 s, the higher bands the more.
    static func pad(_ seconds: Double) -> LiveFeatures {
        let swell =
            seconds < 1 || seconds > 9 ? 0 : Float(0.5 - 0.5 * cos((seconds - 1) / 8 * 2 * .pi))
        var bands = SIMD16<Float>(repeating: 0.35)
        for band in 0..<5 { bands[band] = 0.5 }
        for band in 5..<16 { bands[band] += swell * (0.1 + 0.3 * Float(band - 5) / 10) }
        return LiveFeatures(bands: bands, level: 0.6, onsets: .zero, isTapped: true)
    }

    /// A steady loud passage.
    static func steady(_ seconds: Double) -> LiveFeatures {
        LiveFeatures(
            bands: SIMD16(repeating: 0.8), level: 0.85, onsets: .zero, isTapped: true)
    }

    /// Four on the floor at 128 BPM over a quiet pad: each kick loud in the low bands with a
    /// click in the low mids, falling away as the analyzer's release lets it.
    static func kicks(_ seconds: Double) -> LiveFeatures {
        let beat = 60.0 / 128
        let since = Float(seconds.truncatingRemainder(dividingBy: beat))
        let hit = exp(-since / 0.3)
        var bands = SIMD16<Float>(repeating: 0.3)
        for band in 0..<5 { bands[band] += 0.6 * hit }
        for band in 5..<9 { bands[band] += 0.4 * hit }
        return LiveFeatures(bands: bands, level: 0.5 + 0.4 * hit, onsets: .zero, isTapped: true)
    }

    /// The swell's level each half second over `seconds` of `source`.
    static func levels(_ source: (Double) -> LiveFeatures, seconds: Double) -> [Float] {
        var reading = SynthSwell()
        var levels: [Float] = []
        for index in 0..<Int(seconds * 60) {
            reading.step(source(Double(index) / 60), dt: dt)
            if index % 30 == 29 { levels.append(reading.level) }
        }
        return levels
    }

    /// The pad's swell rises to its peak and falls after it.
    @Test func aPadSwellRisesThenFalls() {
        let levels = Self.levels(Self.pad, seconds: 14)
        let peak = levels.indices.max { levels[$0] < levels[$1] }!
        #expect(levels[peak] > 0.5)
        // The peak comes in the swell's second half, after the tone's climb.
        #expect((8...14).contains(peak))
        #expect(levels[3] < levels[6] && levels[6] < levels[peak])
        #expect(levels.last! < 0.2 * levels[peak])
        var reading = SynthSwell()
        var rising: [Bool] = []
        for index in 0..<(8 * 60) {
            reading.step(Self.pad(Double(index) / 60), dt: Self.dt)
            if index == 210 || index == 419 { rising.append(reading.rising) }
        }
        #expect(rising == [true, false])
    }

    /// A steady loud passage, a four-on-the-floor kick pattern and a sudden entrance read no
    /// swell.
    @Test func steadyLoudKicksAndAnEntranceReadNone() {
        #expect(Self.levels(Self.steady, seconds: 20).allSatisfy { $0 == 0 })
        #expect(Self.levels(Self.kicks, seconds: 20).allSatisfy { $0 == 0 })
        let entrance = Self.levels(
            { $0 < 4 ? Self.pad(0) : Self.steady($0) }, seconds: 20)
        #expect(entrance.allSatisfy { $0 == 0 })
    }

    /// The directed light, saturation and edge follow the swell up and loosen after it; at
    /// Swell Answer 0 nothing moves; the acid rise and the swell lead the light, never add.
    @Test func theLightAndEdgeFollowTheSwell() {
        let still = Direction(base: TuningValues())
        func directed(at seconds: Double, lever: Float, acid: Float = 0) -> Direction {
            var answer = SwellAnswer()
            for index in 0..<Int(seconds * 60) {
                answer.step(
                    Self.pad(Double(index) / 60), lever: lever, acid: acid, dt: Self.dt)
            }
            var direction = still
            var rise = AcidRise()
            var synth = SynthFeatures.zero
            synth.acidResonance = 1
            synth.acidTravel = 1
            synth.acidFrequency = acid
            for _ in 0..<60 { rise.step(synth, lever: 1, dt: Self.dt) }
            rise.apply(to: &direction, swell: answer)
            answer.apply(to: &direction)
            direction.focal = answer.sharpened(FocalShell.Frame(strength: 0.5))
            return direction
        }
        let peak = directed(at: 6, lever: 1)
        #expect(peak.swell > 0.5)
        #expect(peak.light > still.light * 1.1 && peak.light <= still.light * 1.2)
        // The white edge falls in the swell's top third alone: the pad's peak just reaches it.
        #expect(peak.whiteHot < still.whiteHot)
        let half = directed(at: 6, lever: 0.5)
        #expect(half.light > still.light && half.whiteHot == still.whiteHot)
        #expect(peak.saturation > still.saturation && peak.orbAttraction > still.orbAttraction)
        #expect(peak.focal.strength > 0.5 && peak.focal.width < FocalShell.softWidth)
        let after = directed(at: 14, lever: 1)
        #expect(after.light < peak.light && after.saturation < peak.saturation)
        let off = directed(at: 6, lever: 0)
        #expect(off.swell == 0 && off.light == still.light && off.saturation == still.saturation)
        #expect(off.focal == FocalShell.Frame(strength: 0.5))
        // A whole acid rise beside the swell lifts the light and hardens the edge by the larger
        // of the two answers, never their sum (ADR 0465).
        let both = directed(at: 6, lever: 1, acid: 1)
        let acid = directed(at: 6, lever: 0, acid: 1)
        #expect(acid.light > still.light && acid.whiteHot < still.whiteHot)
        #expect(both.light == max(peak.light, acid.light))
        #expect(both.whiteHot == min(peak.whiteHot, acid.whiteHot))
    }

    /// The pad's swell orders and gathers the body as it rises, its flow broader, its edge
    /// harder and its hue moved; as it falls it loosens past rest, wider, softer and less
    /// ordered; then it comes back to rest. Nothing steps anywhere, the peak included.
    @Test func theBodyGathersOnTheRiseAndLoosensOnTheFall() {
        var still = Direction(base: TuningValues())
        still.body.softness = 0.4
        var answer = SwellAnswer()
        var frames: [Direction] = []
        for index in 0..<(50 * 60) {
            answer.step(Self.pad(Double(index) / 60), lever: 1, dt: Self.dt)
            var direction = still
            AcidRise().apply(to: &direction, swell: answer)
            answer.apply(to: &direction)
            frames.append(direction)
        }
        let rising = frames[Int(4.5 * 60)]
        #expect(rising.swarm.alignment > 1.3 && rising.swarm.noise < 0.9)
        #expect(rising.swarmJitter < still.swarmJitter && rising.flowScale < still.flowScale)
        #expect(rising.orbAttraction > still.orbAttraction && rising.body.softness < 0.36)
        #expect(rising.baseHue != still.baseHue)
        let falling = frames[Int(9.5 * 60)]
        #expect(falling.swarm.alignment < 0.9 && falling.swarm.noise > 1.1)
        #expect(falling.swarmJitter > still.swarmJitter && falling.spread > still.spread)
        #expect(falling.orbAttraction < still.orbAttraction && falling.body.softness > 0.44)
        #expect(frames.last == still)
        #expect(frames.map(\.light).max()! <= still.light * (1 + AcidRise.light))
        func step(_ value: (Direction) -> Float) -> Float {
            zip(frames, frames.dropFirst()).map { abs(value($1) - value($0)) }.max()!
        }
        let steps = [
            step(\.swarm.alignment), step(\.swarm.noise), step(\.flowScale), step(\.light),
            step(\.orbAttraction), step(\.spread), step(\.body.softness),
        ]
        #expect(steps.allSatisfy { $0 > 0 && $0 < 0.02 }, "\(steps)")
        let turned = zip(frames, frames.dropFirst()).map {
            abs(KeyHue.wrapped($1.baseHue - $0.baseHue))
        }
        #expect(turned.max()! < 0.01, "\(turned.max()!)")
    }

    /// An acid line over a swell takes the flow's scale and the hue from it, and gives them
    /// back, one easing out before the other comes in: the flow is never broader and finer at
    /// once, and nothing steps where the lead changes.
    @Test func theAcidAndTheSwellHandTheFlowOver() {
        let still = Direction(base: TuningValues())
        var answer = SwellAnswer()
        var acid = AcidRise()
        var scales: [Float] = []
        for index in 0..<(9 * 60) {
            var synth = SynthFeatures.zero
            if index >= 4 * 60 {
                (synth.acidResonance, synth.acidTravel, synth.acidFrequency) = (1, 1, 1)
            }
            acid.step(synth, lever: 1, dt: Self.dt)
            answer.step(Self.pad(Double(index) / 60), lever: 1, acid: acid.rise, dt: Self.dt)
            var direction = still
            acid.apply(to: &direction, swell: answer)
            scales.append(direction.flowScale)
        }
        #expect(scales[4 * 60] < still.flowScale - 0.03)
        #expect(scales.last! > still.flowScale * 1.3)
        let steps = zip(scales, scales.dropFirst()).map { abs($1 - $0) }
        #expect(steps.max()! < 0.05, "\(steps.max()!)")
    }

    /// Through the director, the panel's marker follows the swell at Swell Answer's default, 1.
    @Test func theDirectorAnswersTheSwell() {
        let frames = DirectorTests.run(seconds: 8, base: TuningValues(), source: Self.pad)
        let marks = frames.map { $0.direction.value(of: .swellAnswer)! }
        #expect(marks.max()! > 0.3 && marks.first! == 0)
    }
}
