import Foundation

/// A flash that travels (the owner, Dutchwallpaper 1:00: "one point in the particles is
/// excited, and that excitement ... flows through connected particles organically ... each
/// flash has a unique emergent lighting that trails off", ADR 0460). On a kick or a snare the
/// director answers, a light starts at the densest cell near the hit and passes from cell to
/// dense cell of the grid, losing a share at each, so a dense, connected body carries it far
/// and thin matter lets it die. Light only: it adds no force.
///
/// The director sets how strong it is (rule 7): whole on hard music, most of it on medium
/// music, little to none on calm, wandering by a fifth on a slow sine of the track's own
/// phase. The kick's flash starts where the kick's wave does; the snare's out along its
/// sweep's way, half the flock's radius from the centre.
package struct FlashTravel {
    /// What the renderer reads on a step.
    package struct Frame: Equatable, Sendable {
        /// The directed lever, 0 for no flash, which the panel's marker shows.
        package var level: Float = 0
        /// The size of a flash to start this step, 0 to 1, 0 for none.
        package var size: Float = 0
        /// Whether it starts at the snare's sweep rather than at the kick's wave.
        package var fromSnare = false

        package static let none = Frame()
    }

    /// The stream's salt, apart from the other answers'.
    static let salt: UInt32 = 0x0460_F1A5
    /// The calm over which the flash falls from whole to none.
    static let calmFade: ClosedRange<Float> = 0.35...0.85
    /// The hardness over which it rises from `mediumShare` to whole.
    static let hardRise: ClosedRange<Float> = 0.35...0.75
    static let mediumShare: Float = 0.6
    /// The wander's depth and period.
    static let wanderDepth: Float = 0.2
    static let wanderSeconds: Float = 47
    /// The snare's flash's size against the kick's.
    static let snareSize: Float = 0.8

    private var seed: UInt32?
    private var phase: Float = 0
    private var clock: Float = 0

    /// Follows the director: a new `seed` draws the wander's phase and starts its clock.
    mutating func follow(seed: UInt32) {
        guard seed != self.seed else { return }
        self.seed = seed
        var random = SeededRandom(seed: seed ^ Self.salt)
        phase = 2 * Float.pi * random.next()
        clock = 0
    }

    /// How much of the lever the music lets through: none on calm music, `mediumShare` on
    /// medium, whole on hard.
    static func share(calm: Float, hardness: Float) -> Float {
        func smooth(_ x: Float, _ range: ClosedRange<Float>) -> Float {
            let t = min(max((x - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
            return t * t * (3 - 2 * t)
        }
        let hard = mediumShare + (1 - mediumShare) * smooth(hardness, hardRise)
        return (1 - smooth(calm, calmFade)) * hard
    }

    /// The frame for a step of `dt` at lever `lever`, with a kick (`kicked`) or a snare
    /// (`snared`) answered this step at `hit`, 0 to 1, the strength the director gave it: a
    /// flash is as large as the hit that starts it (ADR 0482).
    mutating func step(
        lever: Float, calm: Float, hardness: Float, kicked: Bool, snared: Bool, hit: Float,
        dt: Float
    ) -> Frame {
        if dt > 0 { clock += dt }
        guard lever > 0 else { return .none }
        let wander = 1 + Self.wanderDepth * sin(2 * Float.pi * clock / Self.wanderSeconds + phase)
        let level = min(max(lever * Self.share(calm: calm, hardness: hardness) * wander, 0), 1)
        guard level > 0 else { return .none }
        let size = (kicked ? 1 : (snared ? Self.snareSize : 0)) * min(max(hit, 0), 1)
        guard size > 0 else { return Frame(level: level) }
        return Frame(level: level, size: size, fromSnare: !kicked && snared)
    }
}

extension Director {
    /// The flash on `direction`, after the kick's wave and the snare's sweep are decided, as
    /// large as the director's kick, given way to what holds the flock as the wave is. Out
    /// of line, so `step`'s frame stays small.
    @inline(never)
    mutating func stepFlash(
        _ direction: inout Direction, snared: Bool, giveWay: Float, dt: Float,
        base: TuningValues
    ) {
        heardSnare.flash.follow(seed: trackSeed)
        direction.flash = heardSnare.flash.step(
            lever: base.float(.flashTravel), calm: shown.calm, hardness: shown.hardness,
            kicked: direction.kickWave > 0, snared: snared,
            hit: KickWave.size(strength: 1, kick: direction.kick, giveWay: giveWay), dt: dt)
    }
}
