import Analysis
import Foundation

/// How the tone generator moves its one frequency, for the tuning panel's Tone tune.
enum ToneTune: String, TuneChoice {
    /// The frequency the panel sets.
    case hold
    /// The middle of each of the live analysis's bands in turn, lowest first.
    case bands
    /// Up from the lowest band to the highest and back down.
    case sweep
    /// A minor arpeggio over the frequency the panel sets.
    case melody

    var label: String {
        switch self {
        case .hold: "One frequency"
        case .bands: "Step through bands"
        case .sweep: "Sweep up and down"
        case .melody: "Melody"
        }
    }

    static let sweepSeconds = 16.0
    /// The melody's semitones over the frequency set, a note each.
    static let melodySemitones: [Double] = [0, 7, 12, 15, 12, 7, 3, 7, -4, 3, 8, 12, 8, 3, 0, -5]

    /// The frequency `seconds` in, on the `note`th note.
    func hz(at seconds: Double, note: Int, base: Double) -> Double {
        let (low, high) = (LiveAnalyzer.lowestHz, LiveAnalyzer.highestHz)
        func along(_ share: Double) -> Double { low * pow(high / low, share) }
        switch self {
        case .hold: return base
        case .bands:
            let count = LiveAnalyzer.bandCount
            return along((Double(note % count) + 0.5) / Double(count))
        case .sweep:
            let turn = (seconds / Self.sweepSeconds).truncatingRemainder(dividingBy: 2)
            return along(turn < 1 ? turn : 2 - turn)
        case .melody:
            let semitones = Self.melodySemitones[note % Self.melodySemitones.count]
            return min(max(base * pow(2, semitones / 12), low), high)
        }
    }
}

/// What the tone generator plays, as the tuning panel sets it.
package struct ToneSettings: Equatable {
    var tune = ToneTune.hold
    var hz = 440.0
    var levelDB = -12.0
    /// Notes a second; 0 holds the tone with no gaps.
    var rate = 2.0
}

extension ToneSettings {
    package init(_ values: TuningValues) {
        self.init(
            tune: values.choice(.toneTune, as: ToneTune.self), hz: values[.toneHz],
            levelDB: values[.toneLevel], rate: values[.toneRate])
    }
}

/// One sine at a time, heard by a live analyzer of its own, so the flock answers a tone as it
/// would the same tone in a track. Nothing plays it aloud.
final class ToneSource {
    static let rateHz = 44_100.0
    /// The share of a note that sounds; the rest is the gap before the next.
    static let soundingShare = 0.6
    /// Notes a second for a tune that steps while the rate is 0.
    static let heldStepRate = 1.0
    /// How fast the sine's level follows, so a note's edges don't click across every band.
    static let edgeSeconds = 0.005
    /// The most one frame synthesizes, so a frame after a stall does bounded work.
    static let mostSeconds = 0.25

    private let analyzer = LiveAnalyzer()
    private var samples: [Float] = []
    private var seconds = 0.0
    /// The notes begun, with the share of the one sounding: kept as a sum, so a new rate
    /// carries on from the note it's on.
    private var notes = 0.0
    private var phase = 0.0
    private var gain = 0.0
    /// The part of a sample the last frame's step left over.
    private var owed = 0.0

    /// The features `dt` seconds on.
    func advance(_ dt: Double, _ settings: ToneSettings) -> LiveFeatures {
        owed += min(dt, Self.mostSeconds) * Self.rateHz
        let count = Int(owed)
        owed -= Double(count)
        guard count > 0 else { return analyzer.features }
        let loud = pow(10, settings.levelDB / 20)
        let follow = 1 - exp(-1 / (Self.edgeSeconds * Self.rateHz))
        let noteStep = (settings.rate > 0 ? settings.rate : Self.heldStepRate) / Self.rateHz
        // The frequency is worked out once for each note, and once a frame for the sweep.
        var note = Int(notes)
        var hz = settings.tune.hz(at: seconds, note: note, base: settings.hz)
        samples.removeAll(keepingCapacity: true)
        for _ in 0..<count {
            if Int(notes) != note {
                note = Int(notes)
                hz = settings.tune.hz(at: seconds, note: note, base: settings.hz)
            }
            let sounds = settings.rate == 0 || notes - Double(note) < Self.soundingShare
            gain += ((sounds ? loud : 0) - gain) * follow
            samples.append(Float(gain * sin(phase)))
            phase = (phase + 2 * .pi * hz / Self.rateHz).truncatingRemainder(dividingBy: 2 * .pi)
            notes += noteStep
        }
        seconds += Double(count) / Self.rateHz
        samples.withUnsafeBufferPointer { analyzer.add($0, sampleRateHz: Self.rateHz) }
        return analyzer.features
    }
}
