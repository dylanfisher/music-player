import Analysis
import Foundation
import simd

/// The puffs a voice's syllables let go (ADR 0609). As a syllable starts, some particles leave the
/// end of the part that reaches out (`LeadPart`), or the body's edge while the part is home, drift
/// off along its way, spread and thin out, and trail behind, so a sung line hangs in the air behind
/// itself for a beat or two. A louder syllable lets a bigger one go, and a held one goes on filling
/// it. Whether one goes, how big, which way, how fast and for how long are by chance and by degree: a
/// weak syllable, or one close behind another, often lets none go. Only as far as someone sings or
/// speaks over music; a talk alone has its one body (`SpokenWord`). Under Voice Figure; at 0 there are
/// none. Values in, values out.
package struct VoicePuffs: Equatable, Sendable {
    /// One of them, lengths in body radii.
    package struct Puff: Equatable, Sendable {
        /// A number of its own, by which the renderer keeps where it left from.
        package var number: UInt32 = 0
        package var age: Float = 0
        package var life: Float = 1
        /// How big it is, 0 to 1 and a little over.
        package var size: Float = 0
        /// How fast it leaves, a second, and how far it goes off the part's way, up and aside.
        package var pace: Float = 0
        package var aside = SIMD2<Float>.zero
        /// The share it takes of the particles there that may go.
        package var share: Float = 0
        package var seed: Float = 0

        private var slowing: Float { VoicePuffs.slows * life }
        /// How far it has drifted and how fast it does now: it leaves on a breath and slows in the air.
        package var travelled: Float { pace * slowing * (1 - exp(-age / slowing)) }
        package var speed: Float { pace * exp(-age / slowing) }
        /// How far it goes in its life.
        package var reaches: Float { pace * slowing * (1 - exp(-life / slowing)) }
        /// How wide it is and how fast it widens.
        package var radius: Float {
            (VoicePuffs.small + VoicePuffs.bigger * size) * (1 + VoicePuffs.spreads * age / life)
        }
        package var widening: Float {
            (VoicePuffs.small + VoicePuffs.bigger * size) * VoicePuffs.spreads / life
        }
        /// How hard it holds its particles, 0 to 1: it gathers softly and lets go toward its end.
        package var hold: Float {
            min(size * 1.5, 1) * (1 - exp(-age / VoicePuffs.gathers))
                * (1 - TrackCharacter.smooth(age / life, 0.8...1))
        }
    }

    /// The most at once; past it the one nearest its end makes room.
    package static let most = 8
    /// How far the syllables' pulse must rise to start one, and the share of its last peak it must fall
    /// to first.
    static let starts: Float = 0.12
    static let falls: Float = 0.6
    /// The seconds since the last over which another gets likely, and the least size there is.
    static let apart: Float = 0.16
    static let least: Float = 0.12
    /// How long a held syllable goes on filling its puff, and how much of its size that is.
    static let fillSeconds: Float = 0.5
    static let filled: Float = 0.4
    static let gathers: Float = 0.08
    static let closes: Float = 3
    static let small: Float = 0.12
    static let bigger: Float = 0.13
    static let spreads: Float = 0.7
    static let slows: Float = 0.5
    /// What each draws: its size, its life in beats, its pace, how far aside it goes and its share.
    static let sizes: ClosedRange<Float> = 0.5...1.25
    static let lives: ClosedRange<Float> = 1.6...3
    static let beat: ClosedRange<Float> = 0.45...0.9
    static let paces: ClosedRange<Float> = 1.8...2.9
    static let calmPace: Float = 0.6
    static let asides: Float = 0.45
    static let shares: ClosedRange<Float> = 0.6...1
    static let salt: UInt32 = 0x0609_9FF5

    package private(set) var puffs: [Puff] = []
    /// How much further than the flock's edge they may go, 0 to 1: it opens as one leaves, and closes
    /// slowly behind the last, so what it carried out comes home and isn't put back.
    package private(set) var room: Float = 0
    private var count: UInt32 = 0
    /// Finite, since `Direction` carries it.
    private var since: Float = 1000
    /// The pulse's peak while a syllable sounds, 0 between two, and its lowest since.
    private var peak: Float = 0
    private var low: Float = 0
    /// What the newest is still to grow to, and the band's level as it began.
    private var goal: Float = 0
    private var level: Float = 0

    /// What a step hears.
    struct Moment {
        /// How far a voice leads and nothing else holds the flock, 0 to 1, and whether it sounds.
        var voice: Float
        var isSinging: Bool
        var syllable: Float
        /// The voice's band, and that against its loudest lately.
        var band: Float
        var loudness: Float
        var calm: Float
        var beatSeconds: Float
        var seed: UInt32
    }

    mutating func step(_ moment: Moment, lever: Float, dt: Float) {
        guard lever > 0 else {
            if self != VoicePuffs() { self = VoicePuffs() }
            return
        }
        for index in puffs.indices { puffs[index].age += dt }
        puffs.removeAll { $0.age >= $0.life }
        room =
            puffs.isEmpty
            ? max(room - dt / Self.closes, 0) : min(room + dt / Self.gathers, 1)
        since += dt
        let pulse = moment.syllable
        var starts = false
        if peak > 0 {
            peak = max(peak, pulse)
            if pulse < Self.falls * peak { (peak, low) = (0, pulse) }
        } else {
            low = min(low, pulse)
            starts = pulse > low + Self.starts
            if starts { peak = pulse }
        }
        guard moment.voice > 0, moment.isSinging else { return }
        if starts { begin(moment) }
        // A held note goes on filling the one it let go.
        if since < Self.fillSeconds, let last = puffs.indices.last, puffs[last].number == count {
            let holds = moment.band > 0.5 * level
            if holds { puffs[last].size += (goal - puffs[last].size) * SongCues.share(dt, 0.2) }
        }
    }

    /// A syllable starts. The same count of numbers for every syllable, whatever it lets go.
    private mutating func begin(_ moment: Moment) {
        count &+= 1
        var random = SeededRandom(seed: moment.seed ^ Self.salt ^ (count &* 0x9E37_79B9))
        func drawn(_ range: ClosedRange<Float>) -> Float {
            range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
        }
        let (goes, size) = (random.next(), drawn(Self.sizes))
        var puff = Puff()
        (puff.life, puff.pace) = (drawn(Self.lives), drawn(Self.paces))
        let angle = 2 * .pi * random.next()
        puff.aside = Self.asides * random.next().squareRoot() * SIMD2(cos(angle), sin(angle))
        (puff.share, puff.seed) = (drawn(Self.shares), Float(Int(random.next() * 1024) % 1024))
        let said = min(0.25 + 0.55 * moment.loudness + 0.4 * moment.syllable, 1)
        let strong = said * moment.voice
        let likely = strong * (1 - exp(-since / Self.apart))
        goal = strong * size
        guard goes < likely, goal >= Self.least else { return }
        (since, level) = (0, moment.band)
        puff.number = count
        puff.size = goal * (1 - Self.filled)
        puff.life *= min(max(moment.beatSeconds, Self.beat.lowerBound), Self.beat.upperBound)
        puff.pace *= 1 + (Self.calmPace - 1) * moment.calm
        if puffs.count >= Self.most,
            let old = puffs.indices.max(by: {
                puffs[$0].age / puffs[$0].life < puffs[$1].age / puffs[$1].life
            })
        {
            puffs.remove(at: old)
        }
        puffs.append(puff)
    }
}
