import Analysis
import Foundation

/// What drives the director's count and phrases now (ADR 0280), for the tuning panel's
/// readouts: the map's beat grid, or its span then, which the beat clock follows, where the
/// director plans from a map that has one, else the live beat clock, locked or searching; and the
/// deep map's bars where they are sure, else the director's own count. Where the clock counts and
/// the map's tempo differs from it by more than `tempoTolerance`, both show.
package struct BeatSource: Equatable, Sendable {
    package enum Beat: Equatable, Sendable {
        /// The map's grid, with how sure it is, 0 to 1.
        case grid(bpm: Double, confidence: Float)
        case clock(bpm: Double, locked: Bool)
    }

    package enum Phrase: Equatable, Sendable {
        /// The deep map's bars, a phrase this many bars.
        case bars(Int)
        /// The director's count of the clock's beats, a phrase this many.
        case counted(beats: Int)
    }

    /// The share two tempos may differ by and show as one, 2.5 BPM at 128. A half or double
    /// tempo shows both: it counts other beats.
    static let tempoTolerance = 0.02

    package var beat: Beat
    package var phrase: Phrase
    /// The map's tempo, where the clock counts and it differs from the clock's.
    var mapBPM: Double?

    /// The source of a director that planned from `plan` at its last step if `planning`, its
    /// clock at `clockBPM`, locked or not, and counting phrases of `phraseBeats`. The map's
    /// tempo, to set beside the clock's, is its grid's, else its deep map's bars'.
    init(
        planning: Bool, plan: SongPlan?, clockBPM: Double, locked: Bool, phraseBeats: Int
    ) {
        let used = planning ? plan : nil
        if let grid = used?.gridNow {
            beat = .grid(bpm: grid.bpm, confidence: grid.confidence)
        } else {
            beat = .clock(bpm: clockBPM, locked: locked)
            mapBPM = (plan?.beat.bpm ?? plan?.beat.bars?.grid.bpm).flatMap {
                abs($0 / clockBPM - 1) > Self.tempoTolerance ? $0 : nil
            }
        }
        phrase =
            used?.phrasesNow.map { _ in .bars(SongPlan.Phrases.bars) }
            ?? .counted(beats: phraseBeats)
    }

    /// The panel's line.
    package var text: String {
        let beatText =
            switch beat {
            case .grid(let bpm, let confidence):
                String(format: "map grid %.1f BPM conf %.2f", bpm, confidence)
            case .clock(let bpm, let locked):
                String(format: "live clock %@ %.1f BPM", locked ? "locked" : "searching", bpm)
                    + (mapBPM.map { String(format: ", map %.1f BPM", $0) } ?? "")
            }
        let phraseText =
            switch phrase {
            case .bars(let bars): "deep map's bars, \(bars) bars each"
            case .counted(let beats): "counted, \(beats) beats"
            }
        return "beats \(beatText)  phrases \(phraseText)"
    }
}

extension Director {
    /// What drove the count and the phrases at the last step.
    package var beatSource: BeatSource {
        BeatSource(
            planning: wasPlanning, plan: plan, clockBPM: Double(clock.bpm),
            locked: clock.isLocked, phraseBeats: phraseBeats)
    }
}
