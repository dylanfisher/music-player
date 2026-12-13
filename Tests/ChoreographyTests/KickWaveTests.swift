import Testing

@testable import Analysis
@testable import Choreography

/// When the kick's wave starts and how big it is (ADR 0286), on scripted steps at 60 fps and
/// 120 BPM.
@Suite struct KickWaveTests {
    static let dt: Float = 1.0 / 60
    static let beat: Float = 0.5
    static let kick = DrumReading(
        kick: 0.8, snare: 0, hat: 0, kickConfidence: 0.4, snareConfidence: 0, hatConfidence: 0)
    static let snare = DrumReading(
        kick: 0, snare: 0.8, hat: 0, kickConfidence: 0, snareConfidence: 0.5, hatConfidence: 0)

    static func moment(
        _ drums: DrumReading = .none, low: Bool = false, grid: Bool = false
    ) -> KickWave.Moment {
        KickWave.Moment(drums: drums, lowRose: low, gridPulse: grid, beatSeconds: beat, dt: dt)
    }

    /// The wave after a kick heard with its low onset on a beat, then `frames` steps of nothing.
    static func afterAKick(frames: Int) -> KickWave {
        var wave = KickWave()
        _ = wave.step(moment(kick, low: true, grid: true))
        for _ in 0..<frames { _ = wave.step(moment()) }
        return wave
    }

    /// A kick the tracker hears off the grid's beat, with its low onset, starts a wave where
    /// the grid pulse is silent. Fails if a heard kick returns `moment.gridPulse` in place of
    /// `true`.
    @Test func aTrackerKickOffTheGridStartsAWave() {
        var wave = Self.afterAKick(frames: 45)
        let started1 = wave.step(Self.moment(Self.kick, low: true, grid: false))
        #expect(started1)
        // A kick heard one frame before its low onset waits for it.
        var late = Self.afterAKick(frames: 45)
        let started2 = late.step(Self.moment(Self.kick))
        #expect(!started2)
        let started3 = late.step(Self.moment(low: true))
        #expect(started3)
        // A frame that reads the same hits again is the same kick.
        let started4 = late.step(Self.moment(Self.kick, low: true))
        #expect(!started4)
    }

    /// While the tracker hears kicks, a snare starts no wave, though its body rises as a low
    /// onset and it lands on the grid's beat. Fails if the grid pulse leads while kicks are
    /// heard (`sinceKick > silentBeats * beatSeconds` dropped).
    @Test func aSnareStartsNone() {
        var wave = Self.afterAKick(frames: 30)
        let started5 = wave.step(Self.moment(Self.snare, low: true, grid: true))
        #expect(!started5)
    }

    /// With no kick heard for two beats, the tracker is unsure and the wave follows the grid
    /// pulse; a tracker kick with no low onset near it isn't one. Fails if the fallback is
    /// removed (`return false` at the end of `step`).
    @Test func anUnsureTrackerFallsBackToTheGridPulse() {
        var wave = KickWave()
        let started6 = wave.step(Self.moment(grid: true))
        #expect(started6)
        var past = Self.afterAKick(frames: Int(2 * Self.beat / Self.dt) + 2)
        let started7 = past.step(Self.moment(grid: true))
        #expect(started7)
        var lone = KickWave()
        _ = lone.step(Self.moment(Self.kick))
        for _ in 0..<3 {
            let started = lone.step(Self.moment())
            #expect(!started)
        }
    }

    /// The size follows the director's kick, so hard music sends a big wave and calm music
    /// nearly none, and gives way to what holds the flock. Fails if `kick` is left out of
    /// `size`.
    @Test func itsSizeFollowsTheHardness() {
        let hard = KickWave.size(strength: 0.6, kick: 0.8, giveWay: 0)
        let calm = KickWave.size(strength: 0.6, kick: 0.05, giveWay: 0)
        #expect(hard > 0.4 && calm < 0.05, "\(hard) \(calm)")
        #expect(KickWave.size(strength: 0.6, kick: 0.8, giveWay: 1) == 0)
        #expect(KickWave.size(strength: 0, kick: 0.8, giveWay: 0) == 0)
    }

    /// A wave takes a free slot or a wave's own, never another shock's (rule 3). Fails if
    /// `startWave` places it as `startShock` does.
    @Test func aWaveTakesOnlyAFreeSlotOrAWaves() {
        var events = FlockEvents()
        for _ in 0..<FlockEvents.shockCount { events.startShock(at: .zero, size: 1) }
        events.startWave(size: 1)
        #expect(events.shapes.shocks.allSatisfy { $0.shape.w == 0 })
        var free = FlockEvents()
        free.startWave(size: 0.5)
        free.startWave(size: 0.5)
        let waves = free.shapes.shocks.filter { $0.shape.w > 0 }
        #expect(waves.count == 2 && waves[0].shape.z > 0)
    }
}
