import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// Swimmers in music (ADR 0497) from the panel to the swimmers' step, on this Mac's GPU: 16k
/// particles under a swimmers draw the director is held to, to `SwimmersWiringTests`' music.
@Suite(.largeStack) struct SwimmerMusicWiringTests {
    typealias Wiring = SwimmersWiringTests
    typealias Feel = SwimmersFeelTests

    static func renderer(music: Double) throws -> FlockRenderer {
        let made = try Wiring.renderer()
        made.tuning[.swimmerMusic] = music
        // A bare drum loop with no hats can read as a swell (ADR 0550), which moves the body.
        (made.tuning[.swellStir], made.tuning[.wobbleRock]) = (0, 0)
        return made
    }

    /// The swimmers' mean speed round the body's own turning axis, signed along it: the axis
    /// of the body's angular momentum about its centre, and each swimmer's speed across the
    /// way out from that axis. The swimmers are those within the middle half of the body, where
    /// it can carry them: one in the open keeps its own slow pace. The body's own mean speed
    /// beside it.
    static func turning(_ positions: [SIMD4<Float>], _ velocities: [SIMD4<Float>]) -> (
        swimmers: Float, body: Float
    ) {
        let places = Wiring.xyz(positions)
        let speeds = Wiring.xyz(velocities)
        let body = places.indices.filter { !Feel.swims($0) }
        let centre = body.reduce(SIMD3<Float>.zero) { $0 + places[$1] } / Float(body.count)
        let spin = body.reduce(SIMD3<Float>.zero) {
            $0 + simd_cross(places[$1] - centre, speeds[$1])
        }
        let axis = simd_normalize(spin)
        func mean(_ indices: [Int]) -> Float {
            var sum: Float = 0
            var count = 0
            for index in indices {
                let out = places[index] - centre
                let aside = out - simd_dot(out, axis) * axis
                guard simd_length(aside) > 1e-4 else { continue }
                sum += simd_dot(speeds[index], simd_normalize(simd_cross(axis, aside)))
                count += 1
            }
            return sum / Float(max(count, 1))
        }
        let reach = body.map { simd_distance(places[$0], centre) }.sorted()[body.count / 2]
        let inside = places.indices.filter {
            Feel.swims($0) && simd_distance(places[$0], centre) < reach
        }
        return (mean(inside), mean(body))
    }

    /// With the body turning round the orbs, the swimmers at Swimmers in music 1 turn with it
    /// faster than at 0, where they swim at their own pace, and the same way: the mean over
    /// 2 s of three seeds whose body turns, as one with a still body has no axis to turn round.
    /// One seed alone gains from 1.4 to 7 times.
    /// Mutation: the carry and the orbs' spin at 0 fails.
    @Test func theSwimmersTurnWithTheBody() throws {
        try Feel.timed {
            func run(_ music: Double, seed: UInt32) throws -> Float {
                let made = try Self.renderer(music: music)
                made.follow(
                    track: VisualizedTrack(title: "turning", artist: nil, genre: nil), seed: seed)
                made.tuning[.orbSpin] = 12
                let hold = Feel.hold(made, target: nil)
                try Wiring.steps(made, 0..<Wiring.settled, change: hold)
                var sum = (swimmers: Float.zero, body: Float.zero)
                for read in 0..<3 {
                    let from = Wiring.settled + 40 * read
                    try Wiring.steps(made, from..<(from + 40), change: hold)
                    let turning = Self.turning(
                        try made.readPositions(), try made.readVelocities())
                    sum.swimmers += turning.swimmers / 3
                    sum.body += turning.body / 3
                }
                #expect((try #require(made.lastStep).swimMusic.x > 0) == (music > 0))
                #expect(sum.body > 0.1, "seed \(seed)'s body turns at \(sum.body)")
                return sum.swimmers
            }
            let seeds: [UInt32] = [1, 5, 6]
            let off = try seeds.reduce(0) { try $0 + run(0, seed: $1) } / Float(seeds.count)
            let on = try seeds.reduce(0) { try $0 + run(1, seed: $1) } / Float(seeds.count)
            print("swimmers' speed round the body's axis: \(off) at 0, \(on) at 1")
            #expect(on > 0, "\(on) against the body's turn")
            #expect(on > 1.5 * max(off, 0) + 1e-4, "\(off) to \(on)")
        }
    }

    /// A kick lifts the swimmers' mean speed for a moment, each by its own amount: against the
    /// same run with no kick, their mean speed 4 frames after it is up by a fifth or more at
    /// Swimmers in music 1 and by over a third again what Swimmers feel the body alone gives at
    /// 0; the swimmers' gains spread (their deviation over their mean past 0.5), and 0.6 s on
    /// the lift is under half its peak. Mutation: the drums' lane at 0 fails the lift; one
    /// number for every swimmer fails the spread.
    @Test func aKickExcitesTheSwimmersEachTheirOwnWay() throws {
        try Feel.timed {
            let kick = Wiring.settled + 10
            let reads = [kick + 4, kick + 36]
            func speeds(_ music: Double, thrown: Bool) throws -> [[Float]] {
                let made = try Self.renderer(music: music)
                try Wiring.steps(made, 0..<Wiring.settled, change: Feel.hold(made, target: nil))
                let hit = Feel.hitAt(made, at: kick) { $0.kickWave = thrown ? 1 : 0 }
                var read: [[Float]] = []
                var from = Wiring.settled
                for until in reads {
                    try Wiring.steps(made, from..<until, change: hit)
                    read.append(Wiring.xyz(try made.readVelocities()).map { simd_length($0) })
                    from = until
                }
                return read
            }
            func lift(_ music: Double) throws -> (peak: Float, after: Float, spread: Float) {
                let (kicked, still) = (
                    try speeds(music, thrown: true), try speeds(music, thrown: false)
                )
                let swimmers = kicked[0].indices.filter { Feel.swims($0) }
                func mean(_ values: [Float]) -> Float {
                    swimmers.reduce(0) { $0 + values[$1] } / Float(swimmers.count)
                }
                let gains = swimmers.map { kicked[0][$0] - still[0][$0] }
                let gain = gains.reduce(0, +) / Float(gains.count)
                let deviation =
                    (gains.reduce(0) { $0 + ($1 - gain) * ($1 - gain) }
                    / Float(gains.count)).squareRoot()
                return (
                    mean(kicked[0]) / mean(still[0]) - 1, mean(kicked[1]) / mean(still[1]) - 1,
                    deviation / max(abs(gain), 1e-6)
                )
            }
            let off = try lift(0)
            let on = try lift(1)
            print("kick on swimmers: lift \(off) at 0, \(on) at 1")
            #expect(on.peak > 0.2, "lift \(on.peak)")
            #expect(on.peak > 1.35 * off.peak, "lift \(off.peak) to \(on.peak)")
            #expect(on.spread > 0.5, "spread \(on.spread)")
            #expect(on.after < 0.5 * on.peak, "lift \(on.peak) to \(on.after) 0.6 s on")
        }
    }
}
