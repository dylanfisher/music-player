import Foundation
import simd

extension Populations {
    /// Each population's place: a soft centre in the flock's space that a force draws it
    /// toward. The centres move from the layers, slowly: the bass's turns about the body's
    /// centre; the drums' trails the bass's round the turn at touching distance while both play
    /// and swings wide when the bass drops out; the voice's stands opposite the others while it
    /// sings. With one layer playing its centre comes to the body's centre, so the picture is
    /// one body. A silent layer's centre goes to the playing ones', faster than a playing one
    /// travels, and its population is drawn there (`rejoin`), so it melts into them rather
    /// than sitting where it was. Each centre also drifts on slow sines of its own, so no
    /// body holds still in its place.
    struct Places {
        var bass = SIMD3<Float>.zero
        var voice = SIMD3<Float>.zero
        var drums = SIMD3<Float>.zero
        /// The arrangement's slow turn, in radians.
        var turn: Float = 0
        /// Seconds stepped, which the drift follows.
        var clock: Float = 0

        /// Moves the centres a step of `dt` toward where `presence` (bass, voice, drums, 0
        /// to 1) puts them.
        mutating func step(_ presence: SIMD3<Float>, dt: Float) {
            let dt = max(dt, 0)
            turn = (turn + dt * 2 * .pi / Populations.turnSeconds)
                .truncatingRemainder(dividingBy: 2 * .pi)
            clock = (clock + dt).truncatingRemainder(dividingBy: 3600)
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
            // Where a silent population goes: the playing ones' centres, by their presence.
            func joined(_ a: SIMD3<Float>, _ pa: Float, _ c: SIMD3<Float>, _ pc: Float)
                -> SIMD3<Float>
            {
                pa + pc > 1e-3 ? (pa * a + pc * c) / (pa + pc) : .zero
            }
            let share = SongCues.share(dt, Populations.followSeconds)
            let clock = clock
            func toward(_ at: inout SIMD3<Float>, _ aim: SIMD3<Float>, _ p: Float, _ k: Float) {
                var move = (aim + p * Places.drift(k, clock: clock) - at) * share
                let most = Populations.travel * (1 + Populations.rejoinTravel * (1 - p)) * dt
                let length = simd_length(move)
                if length > most { move *= most / length }
                at += move
            }
            let (bassAt, voiceAt, drumsAt) = (bass, voice, drums)
            toward(&bass, b * bassAim + (1 - b) * joined(voiceAt, v, drumsAt, d), b, 0)
            toward(&drums, d * drumsAim + (1 - d) * joined(bassAt, b, voiceAt, v), d, 1)
            toward(&voice, v * voiceAim + (1 - v) * joined(bassAt, b, drumsAt, d), v, 2)
        }

        /// A playing centre's wander about its aim: three slow sines a population, periods of
        /// 17 to 31 s, at most `drift` from it.
        static func drift(_ k: Float, clock: Float) -> SIMD3<Float> {
            let t = clock * 2 * .pi
            return Populations.drift
                * SIMD3(
                    sin(t / (17 + 3 * k) + 1.3 * k), sin(t / (23 + 2 * k) + 2.1 + k),
                    sin(t / (31 - 4 * k) + 0.7 * k))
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
    /// units a second, so the groups travel rather than jump; a silent population's centre
    /// travels up to `1 + rejoinTravel` times as fast, back into the playing ones.
    static let followSeconds: Float = 2.5
    static let travel: Float = 0.25
    static let rejoinTravel: Float = 2
    /// One turn of the arrangement.
    static let turnSeconds: Float = 50
    /// How far a playing centre wanders about its aim.
    static let drift: Float = 0.12
    /// A playing population's pull to its centre in world units a second squared, past
    /// `core` from it; inside `core` it falls off to none, so the population keeps its own
    /// flocking about the centre rather than packing onto it. A silent one's pull to where
    /// its centre has gone, the playing ones', by how much they play.
    static let pull: Float = 4
    static let rejoin: Float = 0.5
    package static let core: Float = 0.65
    /// How far the kernel bends the place a cell is drawn to, in world units, and how much
    /// the grip varies from place to place within a body (`PopulationLanes`): lobed, uneven
    /// bodies with ragged edges rather than balls.
    package static let warp: Float = 0.4
    package static let uneven: Float = 0.8
}
