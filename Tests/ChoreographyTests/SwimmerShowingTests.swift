import Foundation
import Testing

@testable import Choreography

/// Swimmers as the subject (ADR 0488): some showings, by the track's seed, hand most of the
/// flock to the swimmers and frame the reach wider; most stay as they were; each eases in and
/// out over the change of look; Swimmer Showings 0 changes nothing.
@Suite(.largeStack) struct SwimmerShowingTests {
    static let dt: Float = 1.0 / 60
    static let beat: Float = 0.5

    /// A look's swimmers and body as drawn before the showing.
    static func drawn() -> (Swimmers.Frame, FormBody.Frame) {
        var swimmers = Swimmers.Frame.none
        swimmers.share = 0.2
        var body = FormBody.Frame.neutral
        (body.nearer, body.softness, body.hardness) = (0.5, 0.3, 0.7)
        return (swimmers, body)
    }

    /// A rest takes the showing away by its depth (`IdleSleep`): half awake gives half the
    /// share, asleep leaves the swimmers and the body as drawn. Fails if `apply` ignores `awake`.
    @Test func aRestTakesTheShowingAwayByItsDepth() throws {
        var showing = SwimmerShowing()
        var change = 0
        while !showing.drawn {
            change += 1
            try #require(change < 100)
            showing.step(
                changes: change, seed: 3, suit: 1, lever: 1, beat: Self.beat, dt: Self.dt)
        }
        for _ in 0..<Int(4 / Self.dt) {
            showing.step(changes: change, seed: 3, suit: 1, lever: 1, beat: Self.beat, dt: Self.dt)
        }
        var (swimmers, body) = Self.drawn()
        let (before, beforeBody) = (swimmers, body)
        showing.apply(to: &swimmers, &body, awake: 0)
        #expect(swimmers.share == before.share && body.nearer == beforeBody.nearer)
        #expect(body.wider == 0 && showing.share(awake: 0) == 0)
        #expect(showing.share(awake: 0.5) == 0.5 * showing.share)
        showing.apply(to: &swimmers, &body, awake: 1)
        #expect(body.wider == showing.share)
    }

    /// Over 400 showings on 20 tracks, at a middling suit: some become swimmer showings and
    /// most don't, near the drawn chance; and quiet, soft music draws more than a hard part.
    @Test func someShowingsBecomeSwimmerShowingsAndMostDont() {
        func share(suit: Float) -> Float {
            var count = 0
            for seed in UInt32(1)...20 {
                var showing = SwimmerShowing()
                for change in 1...20 {
                    showing.step(
                        changes: change, seed: seed, suit: suit, lever: 1, beat: Self.beat,
                        dt: Self.dt)
                    if showing.drawn { count += 1 }
                }
            }
            return Float(count) / 400
        }
        let middling = share(suit: 0.5)
        let expected = SwimmerShowing.chance(suit: 0.5, lever: 1)
        #expect(middling > 0.1 && middling < 0.5, "\(middling)")
        #expect(abs(middling - expected) < 0.07, "\(middling) against \(expected)")
        #expect(share(suit: 1) > share(suit: 0) + 0.15)
    }

    /// Hard and medium music, which suit swimmers least, still show them one look in five at
    /// the lever's 1, where round 9's praised ones were (plan entry 4q). Fails at 0.1...0.4.
    @Test func hardMusicGetsSwimmerShowingsToo() {
        let hard = SwimmerShowing.suit(calm: 0.1, pace: 0.9, partHardness: 0.9)
        #expect(SwimmerShowing.chance(suit: hard, lever: 1) >= 0.2)
        #expect(SwimmerShowing.chance(suit: 0, lever: 0) == 0)
    }

    /// In a whole swimmer showing, eased in: the swimmers' share is up, the cloud keeps less,
    /// the floor's nearer framing is let go and its fill wider than the whole ball's, each in
    /// its range. Fails without the showing's apply or the floor's wider fill.
    @Test func aSwimmerShowingRaisesTheSwimmersThinsTheCloudAndWidensTheFloor() throws {
        var showing = SwimmerShowing()
        var change = 0
        // The first track's showings until one is drawn.
        while !showing.drawn {
            change += 1
            try #require(change < 100)
            showing.step(
                changes: change, seed: 3, suit: 1, lever: 1, beat: Self.beat, dt: Self.dt)
        }
        for _ in 0..<Int(4 / Self.dt) {
            showing.step(changes: change, seed: 3, suit: 1, lever: 1, beat: Self.beat, dt: Self.dt)
        }
        #expect(showing.share == showing.depth)
        #expect(SwimmerShowing.depths.contains(showing.share))
        var (swimmers, body) = Self.drawn()
        let (before, beforeBody) = (swimmers, body)
        showing.apply(to: &swimmers, &body)
        #expect(swimmers.share > before.share && swimmers.share <= 1)
        #expect(swimmers.share >= 0.6, "the cloud keeps \(1 - swimmers.share)")
        #expect(body.nearer < beforeBody.nearer && body.nearer >= 0)
        #expect(body.hardness < beforeBody.hardness && body.hardness >= 0)
        #expect(body.wider == showing.share)
        let floor = CameraFloor()
        let fill = floor.fill(
            nearer: body.nearer, calm: 0.3, hardness: body.hardness, wider: body.wider)
        #expect(fill < CameraFloor.fill && fill >= SwimmerShowing.wideFill, "\(fill)")
        #expect(
            fill < floor.fill(nearer: beforeBody.nearer, calm: 0.3, hardness: beforeBody.hardness))
    }

    /// Nothing jumps: over 60 changes of look on three tracks, a track change among them, from
    /// the first frame, the share moves no faster than the ease's smoothstep allows.
    @Test func nothingJumpsIntoOrOutOfOne() {
        var showing = SwimmerShowing()
        var (last, steepest, most): (Float, Float, Float) = (0, 0, 0)
        for index in 0..<Int(360 / Self.dt) {
            let seconds = Float(index) * Self.dt
            showing.step(
                changes: Int(seconds / 6), seed: UInt32(1 + Int(seconds / 120)), suit: 1,
                lever: 1, beat: Self.beat, dt: Self.dt)
            steepest = max(steepest, abs(showing.share - last))
            (last, most) = (showing.share, max(most, showing.share))
        }
        #expect(most > 0.5, "no swimmer showing came in")
        #expect(steepest <= 1.5 * Self.dt / SwimmerShowing.leastSeconds + 1e-5, "\(steepest)")
    }

    /// At Swimmer Showings 0 no showing is drawn, and the swimmers and the body are as drawn.
    @Test func atZeroNothingChanges() {
        var showing = SwimmerShowing()
        for index in 0..<Int(120 / Self.dt) {
            showing.step(
                changes: index / 360, seed: 3, suit: 1, lever: 0, beat: Self.beat, dt: Self.dt)
            #expect(showing.share == 0 && !showing.drawn)
        }
        var (swimmers, body) = Self.drawn()
        showing.apply(to: &swimmers, &body)
        #expect(swimmers == Self.drawn().0 && body == Self.drawn().1)
    }

    /// Through the director on the test pattern: on one of the first four tracks' seeds some
    /// showing in five minutes becomes a swimmer showing, with the swimmers' share up there;
    /// at Swimmer Showings 0 none does, nor at Swimmers 0, where no swimmer is out.
    @Test func theDirectorDrawsSwimmerShowings() throws {
        func run(_ lever: Double, seed: UInt32, swimmers: Double = 1) -> [DirectorTests.Frame] {
            var base = TuningValues()
            base[.swimmerShowings] = lever
            base[.swimmers] = swimmers
            return DirectorTests.run(
                seconds: 300, base: base, director: Director(seed: seed),
                source: DirectorTests.pattern)
        }
        let found = (UInt32(1)...4).lazy.map { ($0, run(1, seed: $0)) }.first {
            $0.1.contains { $0.direction.swimmerShowing > 0.5 }
        }
        let (seed, on) = try #require(found)
        let showings = on.filter { $0.direction.swimmerShowing > 0.5 }
        #expect(showings.allSatisfy { $0.direction.swimmers.share >= 0.5 })
        #expect(showings.allSatisfy { $0.direction.body.wider > 0.5 })
        #expect(on.contains { $0.direction.swimmerShowing == 0 })
        #expect(run(0, seed: seed).allSatisfy { $0.direction.swimmerShowing == 0 })
        #expect(
            run(1, seed: seed, swimmers: 0).allSatisfy {
                $0.direction.swimmerShowing == 0 && $0.direction.swimmers.share == 0
            })
    }
}
