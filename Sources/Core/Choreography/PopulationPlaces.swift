import Foundation
import simd

extension Populations {
    /// Spike 28, second step: each population's place, a soft centre in the flock's space
    /// that a force draws it toward while its layer plays. The centres move from the layers,
    /// slowly: the bass's turns about the body's centre; the drums' trails the bass's round the
    /// turn at touching distance while both play and swings wide when the bass drops out; the
    /// voice's stands opposite the others while it sings. With one layer playing its centre
    /// comes to the body's centre, so the picture is one body; a silent layer's centre returns
    /// there too, so an entering population gathers out of the body and travels to its place.
    struct Places {
        var bass = SIMD3<Float>.zero
        var voice = SIMD3<Float>.zero
        var drums = SIMD3<Float>.zero
        /// The arrangement's slow turn, in radians.
        var turn: Float = 0

        /// Moves the centres a step of `dt` toward where `presence` (bass, voice, drums, 0
        /// to 1) puts them.
        mutating func step(_ presence: SIMD3<Float>, dt: Float) {
            let dt = max(dt, 0)
            turn = (turn + dt * 2 * .pi / Populations.turnSeconds)
                .truncatingRemainder(dividingBy: 2 * .pi)
            let (b, v, d) = (presence.x, presence.y, presence.z)
            // Apart only with two or more playing: one layer alone is one body.
            let part = min(max(b + v + d - 1, 0), 1)
            func way(_ angle: Float) -> SIMD3<Float> {
                simd_normalize(SIMD3(cos(angle), 0.55 * sin(angle), 0.45 * sin(angle)))
            }
            func unit(_ v: SIMD3<Float>, or fallback: SIMD3<Float>) -> SIMD3<Float> {
                simd_length(v) > 1e-3 ? simd_normalize(v) : fallback
            }
            let bassAim = part * Populations.reach * way(turn)
            // The drums' trail the bass's round the same turn, `lag` behind: touching bodies.
            let chased = part * Populations.reach * way(turn - Populations.lag)
            let wide = part * Populations.wide * way(turn + .pi)
            let drumsAim = wide + b * (chased - wide)
            let others = b * bass + d * drums
            let away = unit(-others, or: way(turn - 2.1))
            let voiceAim =
                part * Populations.reach * simd_normalize(away + SIMD3(0, Populations.lift, 0))
            let share = SongCues.share(dt, Populations.followSeconds)
            let most = Populations.travel * dt
            func toward(_ at: inout SIMD3<Float>, _ aim: SIMD3<Float>) {
                var move = (aim - at) * share
                let length = simd_length(move)
                if length > most { move *= most / length }
                at += move
            }
            toward(&bass, b * bassAim)
            toward(&drums, d * drumsAim)
            toward(&voice, v * voiceAim)
        }
    }

    /// The centres' distance from the body's centre in world units (the bound's radius is 1,
    /// the flock's spread about 0.8), the drums' lag behind the bass's round the turn
    /// while it pursues it, a chord of about 0.8, so the two bodies touch, and its distance
    /// from the body's centre once the bass is gone; the voice's lift above the plane the
    /// others turn in.
    static let reach: Float = 0.5
    static let lag: Float = 1.9
    static let wide: Float = 0.65
    static let lift: Float = 0.5
    /// How slowly a centre follows where the layers put it, and its top speed in world
    /// units a second, so the groups travel rather than jump.
    static let followSeconds: Float = 2.5
    static let travel: Float = 0.25
    /// One turn of the arrangement.
    static let turnSeconds: Float = 50
    /// A playing population's pull to its centre in world units a second squared, past
    /// `core` from it; inside `core` it falls off to none, so the population keeps its own
    /// flocking about the centre rather than packing onto it.
    static let pull: Float = 6
    package static let core: Float = 0.45
}
