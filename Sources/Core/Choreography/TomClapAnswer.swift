import Analysis
import Foundation

/// Tom and Clap Answer (ADR 0475): the toms and claps `TomClapTracker` reads, answered through
/// the snare's throw, forces and light only (rule 17), never the whole body and no camera
/// move. Each tom throws pieces of the body, a share growing through a run, the way turning
/// round from the last tom's by its step in pitch: down a fill turns it clockwise, up the
/// other way, so a run of toms rolls round through the body. A clap lights the form's edges
/// wide and moves them a little every way, the snare's highlights in place of its scatter;
/// a snare the tracker reports with a clap is the clap's. A clap the tracker can't tell
/// apart leaves the snare's answer. While toms run, a fill's on-the-beat throws give way to
/// them (`MomentAnswer`). Values in, values out. At Tom and Clap Answer 0 nothing changes.
struct TomClapAnswer {
    /// The turn a semitone of a tom's step gives its way, in radians, and the least and most
    /// a tom turns.
    static let turnPerSemitone: Float = 0.12
    static let turns: ClosedRange<Float> = 0.35...1.2
    /// A run's first tom throws up the screen.
    static let firstAngle: Float = .pi / 2
    /// The toms after which a run's share of the body is at its most.
    static let fullRun: Float = 3
    /// A clap's throw, a share of a snare's, and the share of the form's edges it lights.
    static let clapSize: Float = 0.5
    static let clapEdges: Float = 0.8
    /// A snare reported this soon after a clap is the clap's.
    static let clapHoldSeconds: Float = 0.1
    /// A tom or clap within this of the last is the same one read again: a frame with no new
    /// samples still holds the last call's hits. Under the tracker's own least gaps.
    static let againSeconds = TomClapTracker.againSeconds
    /// The seconds the marker fades over.
    static let markerFade: Float = 0.3

    /// This step's tom, its size times the lever, 0 for none, with its way and the share of
    /// its run's progress; and its clap, its size times the lever, 0 for none.
    private(set) var tom: Float = 0
    private(set) var way = SIMD2<Float>(0, 1)
    private(set) var progress: Float = 0
    private(set) var clap: Float = 0
    private(set) var marker: Float = 0
    private var angle = Self.firstAngle
    private var turnSign: Float = -1
    private var runCount = 0
    private var sinceTom = Float.infinity
    private var sinceClap = Float.infinity
    private var lever: Float = 0

    /// Whether a snare heard now is a clap's, which the clap answers in its place.
    var hushesSnare: Bool { lever > 0 && sinceClap <= Self.clapHoldSeconds }
    /// Whether toms are running, so a fill's throws give way to theirs.
    var rolling: Bool { lever > 0 && sinceTom <= TomClapTracker.runSeconds }

    /// Steps `dt` on the tracker's `drums` at Tom and Clap Answer `lever`. A tom takes at least as much of
    /// the body as the drums are in a `run` by the map (`HitRuns`).
    mutating func step(_ drums: DrumReading, lever: Float, run: Float = 0, dt: Float) {
        self.lever = lever
        (tom, clap) = (0, 0)
        if dt > 0 { (sinceTom, sinceClap) = (sinceTom + dt, sinceClap + dt) }
        marker -= marker * min(dt / Self.markerFade, 1)
        guard lever > 0 else {
            (marker, sinceTom, sinceClap) = (0, .infinity, .infinity)
            return
        }
        if drums.tom > 0, sinceTom >= Self.againSeconds {
            if sinceTom > TomClapTracker.runSeconds {
                (angle, runCount) = (Self.firstAngle, 0)
            } else {
                // A tom at the last one's pitch keeps turning the way the run turned.
                if drums.tomStep != 0 { turnSign = drums.tomStep < 0 ? -1 : 1 }
                let turn = min(
                    max(abs(drums.tomStep) * Self.turnPerSemitone, Self.turns.lowerBound),
                    Self.turns.upperBound)
                angle = (angle + turnSign * turn).truncatingRemainder(dividingBy: 2 * .pi)
            }
            progress = max(min(Float(runCount) / Self.fullRun, 1), run)
            (runCount, sinceTom) = (runCount + 1, 0)
            way = SIMD2(cos(angle), sin(angle))
            tom = lever * drums.tom
            marker = max(marker, tom)
        }
        if drums.clap > 0, sinceClap >= Self.againSeconds {
            sinceClap = 0
            clap = lever * drums.clap
            marker = max(marker, clap)
        }
    }

    /// The clap's part: the form's edges, wide, lit in place of a throw.
    static let clapPart = SnareParts.Part(kind: .whole, share: clapEdges, edges: true)

    /// Answers this step's tom or clap on `direction` through the snare's throw, sized as a
    /// snare's at a whole kick, `snareSize`, as a fill's throws are, and none where the
    /// snare's answer is `calmed` (rule 8); a tom or a clap gives way to a snare thrown this
    /// step. Sets the marker.
    func apply(to direction: inout Direction, snareSize: Float, calmed: Bool) {
        direction.tomClap = marker
        guard !calmed, direction.snareTwist == 0 else { return }
        if clap > 0 {
            direction.snareTwist = Self.clapSize * clap * snareSize
            direction.snarePart = Self.clapPart
            direction.snareSpray.spread = 1
        } else if tom > 0 {
            direction.snareTwist = tom * snareSize
            direction.snareWay = way
            direction.snarePart = MomentAnswer.part(direction.snarePart, progress: progress)
        }
    }
}
