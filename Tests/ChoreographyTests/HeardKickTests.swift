import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// The heard kick, which the kick's wave and the director's low pulse follow, and the wave's
/// size (ADR 0286), on scripted steps at 60 fps and 120 BPM.
@Suite(.largeStack) struct HeardKickTests {
    static let dt: Float = 1.0 / 60
    static let beat: Float = 0.5
    static let kick = DrumReading(
        kick: 0.8, snare: 0, hat: 0, kickConfidence: 0.4, snareConfidence: 0, hatConfidence: 0)
    static let snare = DrumReading(
        kick: 0, snare: 0.8, hat: 0, kickConfidence: 0, snareConfidence: 0.5, hatConfidence: 0)

    static func moment(_ drums: DrumReading = .none, low: Bool = false) -> HeardKick.Moment {
        HeardKick.Moment(drums: drums, lowRose: low, beatSeconds: beat, dt: dt)
    }

    /// The heard kick after a kick heard with its low onset, then `frames` steps of nothing.
    static func afterAKick(frames: Int) -> HeardKick {
        var heard = HeardKick()
        _ = heard.step(moment(kick, low: true))
        for _ in 0..<frames { _ = heard.step(moment()) }
        return heard
    }

    /// A kick the tracker hears off the grid's beat, with its low onset, fires where the grid
    /// pulse is silent. Fails if a heard kick returns `gridPulse` in place of `now`.
    @Test func aTrackerKickOffTheGridFires() {
        var heard = Self.afterAKick(frames: 45)
        #expect(heard.step(Self.moment(Self.kick, low: true)).fires(gridPulse: false))
        // A kick heard one frame before its low onset waits for it.
        var late = Self.afterAKick(frames: 45)
        #expect(!late.step(Self.moment(Self.kick)).fires(gridPulse: false))
        #expect(late.step(Self.moment(low: true)).fires(gridPulse: false))
        // A frame that reads the same hits again is the same kick.
        #expect(!late.step(Self.moment(Self.kick, low: true)).fires(gridPulse: false))
    }

    /// While the tracker hears kicks, a snare fires nothing, though its body rises as a low
    /// onset and it lands on the grid's beat. Fails if the grid pulse leads while kicks are
    /// heard (`hearing` dropped from `fires`).
    @Test func aSnareFiresNone() {
        var heard = Self.afterAKick(frames: 30)
        #expect(!heard.step(Self.moment(Self.snare, low: true)).fires(gridPulse: true))
    }

    /// With no kick heard for two beats, the tracker is unsure and the grid pulse leads; a
    /// tracker kick with no low onset near it isn't one. Fails if the fallback is removed
    /// (`fires` returning `now` alone).
    @Test func anUnsureTrackerFallsBackToTheGridPulse() {
        var heard = HeardKick()
        #expect(heard.step(Self.moment()).fires(gridPulse: true))
        var past = Self.afterAKick(frames: Int(2 * Self.beat / Self.dt) + 2)
        #expect(past.step(Self.moment()).fires(gridPulse: true))
        var lone = HeardKick()
        _ = lone.step(Self.moment(Self.kick))
        for _ in 0..<3 {
            #expect(!lone.step(Self.moment()).fires(gridPulse: false))
        }
    }

    /// The director's low pulse, which the light pump, the camera punch and the thump read,
    /// fires on an off-beat heard kick, where the grid's `kicked` is false. Fails if the
    /// heard branch of `stepPulse` is dropped (the pulse then stays the unlocked clock's nil).
    @Test func anOffBeatHeardKickFiresThePump() {
        var director = Director()
        var direction = Direction(base: TuningValues())
        let fires = director.stepPulse(
            &direction, features: Self.features(Self.kick), lowRose: true, kicked: false,
            beat: Self.beat, dt: Self.dt)
        #expect(fires && direction.lowOnset == 1)
    }

    /// While kicks are heard, a snare on beat 2 doesn't fire the pulse, though the grid's
    /// `kicked` does. Fails if the heard branch also sets the pulse on `kicked`.
    @Test func aSnareOnTheBeatDoesNotFireThePump() {
        var director = Director()
        var direction = Direction(base: TuningValues())
        _ = director.stepPulse(
            &direction, features: Self.features(Self.kick), lowRose: true, kicked: true,
            beat: Self.beat, dt: Self.dt)
        // The pulse `Director.step` decays, gone a beat later.
        director.beatKick = 0
        for _ in 0..<29 {
            _ = director.stepPulse(
                &direction, features: Self.features(), lowRose: false, kicked: false,
                beat: Self.beat, dt: Self.dt)
        }
        let fires = director.stepPulse(
            &direction, features: Self.features(Self.snare), lowRose: true, kicked: true,
            beat: Self.beat, dt: Self.dt)
        #expect(!fires && direction.lowOnset == 0)
    }

    /// With no kick heard, the pulse is the grid's as before: `kicked` sets it, and with the
    /// clock unlocked the low onset itself leads, so the director leaves `lowOnset` nil. Fails
    /// if the fallback sets `lowOnset` unlocked or skips `kicked`.
    @Test func withNoKickHeardThePulseIsTheGrids() {
        var director = Director()
        var direction = Direction(base: TuningValues())
        let fires = director.stepPulse(
            &direction, features: Self.features(), lowRose: true, kicked: true,
            beat: Self.beat, dt: Self.dt)
        #expect(fires && direction.lowOnset == nil && director.beatKick == 1)
    }

    static func features(_ drums: DrumReading = .none) -> LiveFeatures {
        var features = LiveFeatures(
            bands: SIMD16(repeating: 0.5), level: 0.8, onsets: .zero, isTapped: true)
        features.drums = drums
        return features
    }

    /// The size follows the director's kick, so hard music sends a big wave and calm music
    /// nearly none, and gives way to what holds the flock. Fails if `kick` is left out of
    /// `size`.
    @Test func itsSizeFollowsTheHardness() {
        let hard = KickWave.size(strength: 0.8, kick: 0.8, giveWay: 0)
        let calm = KickWave.size(strength: 0.8, kick: 0.05, giveWay: 0)
        #expect(hard > 0.6 && calm < 0.05, "\(hard) \(calm)")
        #expect(KickWave.size(strength: 0.8, kick: 0.8, giveWay: 1) == 0)
        #expect(KickWave.size(strength: 0, kick: 0.8, giveWay: 0) == 0)
    }

    /// A wave takes a free slot or a wave's own, never another shock's (rule 3); it carries
    /// what it passes `waveDepth` times its size. Fails if `startWave` places it as
    /// `startShock` does, or if `wave` leaves the size out of its depth.
    @Test func aWaveTakesOnlyAFreeSlotOrAWaves() {
        var events = FlockEvents()
        for _ in 0..<FlockEvents.shockCount { events.startShock(at: .zero, size: 1) }
        events.startWave(size: 1)
        #expect(events.shapes.shocks.allSatisfy { $0.shape.w == 0 })
        var free = FlockEvents()
        free.startWave(size: 0.5)
        free.startWave(size: 1)
        let waves = free.shapes.shocks.filter { $0.shape.w > 0 }
        #expect(waves.count == 2 && waves[0].shape.z > 0)
        let depth = FlockEvents.waveDepth * FlockSpace.sphereRadius
        #expect(waves.map(\.shape.x) == [0.5 * depth, depth])
    }
}
