import Analysis
import Foundation

/// Echo Answer (ADR 0506): where `EchoTracker` hears a hit repeated by a delay, each repeat
/// re-fires the answer its hit had, as much smaller as the repeat is quieter and somewhere else
/// on the body. A snare's, a tom's or a clap's throw comes back as a push on a few pieces of
/// the body, a hat's sparkle as a smaller one; never the flash nor the drum's verb, forces and
/// small light only (rule 17), and no camera move. The answers are remembered as the frame left
/// them, after the budget of answers gave them their shares, so a repeat is its hit's own answer
/// and wants nothing of the budget. The drums tracker hears a repeat a moment later as a hit of
/// its own: that hit is the repeat, and is hushed. A hit that had no answer has none in its
/// repeats. At Echo Answer 0 nothing changes. Values in, values out.
struct EchoAnswer {
    /// The reading's confidence over which a repeat counts, from none to whole: a chain's first
    /// reading (0.4) is most of the way.
    static let sure: ClosedRange<Float> = 0.2...0.5
    /// How sure a repeat must be to stand in for the hit the drums tracker hears.
    static let leastSure: Float = 0.5
    /// How long after a repeat its own drum hit may be reported: a tom's is the latest.
    static let hushSeconds: Float = 0.12
    /// How far a repeat's hit may be from an answer to have had it: a drum is reported later
    /// than its echo is read, so its answer is the younger.
    static let early: Float = 0.13
    static let late: Float = 0.05
    /// How long an answer is remembered: as long as the tracker keeps its hits.
    static let keptSeconds: Float = 2.4
    /// The turn of a repeat's way from the last one's, in radians: the golden angle, which
    /// never comes back to a way it has thrown.
    static let turn: Float = 137.5 * .pi / 180
    /// The share of a whole body's throw, or of a clap's edges, its first repeat takes.
    static let pieces: Float = 0.35
    static let leastPieces: Float = 0.08
    static let markerFade: Float = 0.3

    /// An answer the director gave a hit.
    struct Answer: Equatable {
        var age: Float = 0
        var twist: Float = 0
        var way = SIMD2<Float>(1, 0)
        var part = SnareParts.Part.whole
        var spread: Float = 0
        var sparkle: Float = 0
    }

    private(set) var answers: [Answer] = []
    /// This step's repeat: the answer it re-fires and its size, a share of the answer's.
    private var due: (answer: Answer, size: Float)?
    /// The last repeat's answer, whose drum hit is hushed for `hushSeconds`.
    private var last = Answer()
    private var sinceRepeat = Float.infinity
    private var angle: Float = 0
    /// The panel's marker: the last repeat's size, fading.
    private(set) var marker: Float = 0

    /// Steps `dt`, takes this step's repeat from the delay's `reading` at Echo Answer `lever`,
    /// and gives `drums` without the hits that are the repeat itself.
    mutating func hear(
        _ reading: EchoReading, drums: DrumReading, lever: Float, dt: Float
    ) -> DrumReading {
        due = nil
        marker -= marker * min(dt / Self.markerFade, 1)
        guard lever > 0 else {
            if !answers.isEmpty || marker != 0 { self = EchoAnswer() }
            return drums
        }
        for index in answers.indices { answers[index].age += dt }
        answers.removeAll { $0.age > Self.keptSeconds }
        sinceRepeat += dt
        let sure = TrackCharacter.smooth(reading.confidence, Self.sure)
        // A frame with no new samples still holds the last call's repeat.
        if let heard = reading.heard, sure >= Self.leastSure,
            sinceRepeat >= Float(EchoTracker.refractorySeconds),
            let answer = answer(aged: heard.seconds)
        {
            due = (answer, lever * sure * min(heard.share, 1))
            (last, sinceRepeat) = (answer, 0)
        }
        guard sinceRepeat <= Self.hushSeconds else { return drums }
        var drums = drums
        if last.twist != 0 { (drums.snare, drums.tom, drums.clap) = (0, 0, 0) }
        if last.sparkle > 0 { drums.hat = 0 }
        return drums
    }

    /// The answer given to the hit struck `seconds` ago, the nearest to it.
    private func answer(aged seconds: Float) -> Answer? {
        answers.filter { $0.age >= seconds - Self.early && $0.age <= seconds + Self.late }
            .min { abs($0.age - seconds) < abs($1.age - seconds) }
    }

    /// Re-fires this step's repeat on `direction`, whose answers are all decided, none while
    /// the drums' answers are `calmed` (rule 8) or a hit was answered this step; or remembers
    /// the step's answers. Sets the marker.
    mutating func apply(to direction: inout Direction, calmed: Bool) {
        if let (answer, size) = due {
            if !calmed, direction.snareTwist == 0, direction.hatSparkle == 0 {
                fire(answer, size, on: &direction)
            }
        } else if direction.snareTwist != 0 || direction.hatSparkle > 0 {
            answers.append(
                Answer(
                    twist: direction.snareTwist, way: direction.snareWay,
                    part: direction.snarePart, spread: direction.snareSpray.spread,
                    sparkle: direction.hatSparkle))
        }
        direction.echo = marker
    }

    private mutating func fire(
        _ answer: Answer, _ size: Float, on direction: inout Direction
    ) {
        marker = max(marker, size)
        direction.hatSparkle = answer.sparkle * size
        guard answer.twist != 0 else { return }
        angle = (angle + Self.turn).truncatingRemainder(dividingBy: 2 * .pi)
        direction.snareTwist = answer.twist * size
        direction.snareWay = SIMD2(
            answer.way.x * cos(angle) - answer.way.y * sin(angle),
            answer.way.x * sin(angle) + answer.way.y * cos(angle))
        direction.snareSpray.spread = answer.spread
        direction.snarePart = Self.part(of: answer.part, size: size)
    }

    /// The part a repeat of `size` takes of the body where its hit took `part`: pieces of it
    /// for a whole body's throw, else the hit's own kind, which the renderer places anew each
    /// throw; a smaller share as the repeats fall.
    static func part(of part: SnareParts.Part, size: Float) -> SnareParts.Part {
        var part = part
        if part.kind == .whole {
            part.share = pieces
            if !part.edges { part.kind = .pieces }
        }
        part.share = max(part.share * size, leastPieces)
        return part
    }
}

extension Director {
    /// Answers a delay's repeats on `direction` (`EchoAnswer`), after the budget and the drums'
    /// verbs, on the terms the drums' waves answer on. Out of line, so `step`'s frame stays
    /// small.
    @inline(never) mutating func stepEchoes(_ direction: inout Direction) {
        heardSnare.echo.apply(
            to: &direction,
            calmed: direction.burst > 0 || direction.comet > 0
                || sinceBurst < CameraCuts.afterBurstBeats * clock.beatSeconds)
    }
}
