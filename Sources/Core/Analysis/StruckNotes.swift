import Accelerate
import simd

/// Struck notes, as a piano's (ADR 0253): from a 4096-point spectrum every 512 samples, the
/// spectral peaks that rise sharply, each a key placed by its peak's frequency. The key is
/// read again once the note fills the window, which a window this long places within a
/// semitone down to about 100 Hz; until then it may be a semitone out. Each note is followed
/// as it decays. How piano-like the track is comes from the last few seconds' notes: a few a
/// second, most of them decaying, their pitches on one tuning.
final class StruckNotes {
    static let points = 4096
    static let hopSamples = 512
    /// The keys struck, as MIDI numbers: A1 (55 Hz) to C7 (2093 Hz).
    static let keys = LiveFeatures.noteKeys
    /// How far up peaks are looked at, for the partials over the highest key.
    static let highestPartialHz = 6000.0
    /// A note's rise: its peak this much over the same bins `riseHops` hops before, no more
    /// than `belowLoudest` under the loudest peak now, and over `floorDB`.
    static let riseDB: Float = 9
    static let riseHops = 4
    static let belowLoudest: Float = 20
    static let floorDB: Float = -65
    /// A note's peak stands this far over the bins three to six away on either side, so a
    /// broadband hit, whose peaks are shallow, strikes none.
    static let prominenceDB: Float = 15
    /// The most notes struck in one hop, the loudest.
    static let mostAtOnce = 4
    /// After a rise a key waits this long before it can rise again.
    static let refractoryHops = 12
    /// The steps over a note struck with it at which a key's rise is that note's partial.
    static let partialSteps: Set<Int> = [12, 19, 24, 28, 31]
    /// Neighboring partials' steps over their key, which two keys rising together without
    /// it are read as; and how far under them the key must already ring.
    static let neighborPartials = [(12, 19), (19, 24), (24, 28), (28, 31)]
    static let ringingDB: Float = 6
    /// The hops over which a note's peak is looked for and its key read again, and after
    /// which its decay is read.
    static let peakHops = 6
    static let decayHops = 35
    /// A note's fall by `decayHops` from which it counts as decaying.
    static let decayingDB: Float = 3
    /// A note's strength is its level on a scale `strengthDB` deep under the loudest recent
    /// note's peak, which falls `loudFallDB` a second; it ends at 0 or after `longestHops`.
    static let strengthDB: Float = 30
    static let loudFallDB: Float = 1
    static let longestHops = 350
    static let slots = 8
    /// How long the piano measures remember, in seconds.
    static let memorySeconds = 6.0
    /// The notes a second, the decaying share and how closely the pitches keep one tuning
    /// (the mean of their offsets from the nearest key as unit vectors) over which a track
    /// counts as piano-like; past `rate.fall`, too many notes for a piano.
    static let rate: (rise: ClosedRange<Float>, fall: ClosedRange<Float>) = (1...2, 6...10)
    static let decaying: ClosedRange<Float> = 0.6...0.8
    static let tuning: ClosedRange<Float> = 0.3...0.6

    struct Note: Equatable {
        var key: Int
        var bin: Int
        /// Its level in dB now, at its peak, and the hops since it was struck.
        var level: Float
        var peak: Float
        var age: Int
    }

    private let fft = PowerSpectrum(points: points)
    private var window = [Float](repeating: 0, count: points)
    private var sinceHop = 0
    private var power = [Float](repeating: 0, count: points / 2)
    private var binHz = 0.0
    private var hopSeconds = 0.0
    /// The bins' levels in dB this hop and the last `riseHops`, in a ring.
    private var history = [[Float]](
        repeating: [Float](repeating: -120, count: points / 2), count: riseHops + 1)
    private var newest = 0
    private var quiet = [Int](repeating: 0, count: 128)
    private var candidates: [(key: Int, bin: Int, level: Float)] = []
    private(set) var notes: [Note] = []
    private var loudest: Float = -120
    /// The piano measures' running sums: notes, notes whose decay was read and those that
    /// decayed, and their offsets from the nearest key as unit vectors.
    private var noted: Float = 0
    private var read: Float = 0
    private var decayed: Float = 0
    private var tuned = SIMD2<Float>.zero
    private var keep: Float = 1
    /// How piano-like the last few seconds were, 0 to 1.
    private(set) var confidence: Float = 0
    /// Every note heard, its time in seconds since the rate was set, its key as read once it
    /// fills the window, and its strength at its peak, for the track harness; nil keeps none.
    var heard: [(seconds: Double, key: Int, strength: Float)]?
    private var hops = 0
    /// Hears each hop's power spectrum after the notes have, for the trackers that read the
    /// same spectrum (ADR 0261).
    var afterHop: ((_ power: UnsafeBufferPointer<Float>, _ fullScalePower: Float) -> Void)?
    /// Whether the notes are looked for; without them only the spectrum is made, every
    /// `spectrumHopSamples`.
    private let findsNotes: Bool
    /// The samples between two spectra: every second hop without the notes, which the map's
    /// means a second don't need closer (ADR 0507).
    var spectrumHopSamples: Int { findsNotes ? Self.hopSamples : 2 * Self.hopSamples }

    init(findsNotes: Bool = true) {
        self.findsNotes = findsNotes
        candidates.reserveCapacity(64)
        notes.reserveCapacity(Self.slots)
    }

    func configure(_ rateHz: Double) {
        binHz = rateHz / Double(Self.points)
        hopSeconds = Double(Self.hopSamples) / rateHz
        keep = Float(exp(-hopSeconds / Self.memorySeconds))
        window.withUnsafeMutableBufferPointer { $0.update(repeating: 0) }
        for index in history.indices {
            history[index].withUnsafeMutableBufferPointer { $0.update(repeating: -120) }
        }
        sinceHop = 0
        hops = 0
        notes.removeAll(keepingCapacity: true)
        (loudest, noted, read, decayed, tuned, confidence) = (-120, 0, 0, 0, .zero, 0)
    }

    /// The four notes struck last, the newest first, as `LiveFeatures.notes` holds them.
    var lanes: SIMD8<Float> {
        var lanes = SIMD8<Float>.zero
        var lane = 0
        for note in notes.reversed() where lane < 4 {
            lanes[2 * lane] = Float(note.key)
            lanes[2 * lane + 1] = strength(note.level)
            lane += 1
        }
        return lanes
    }

    private func strength(_ level: Float) -> Float {
        min(max((level - loudest + Self.strengthDB) / Self.strengthDB, 0), 1)
    }

    /// Adds `total` samples from `samples`, or silence for nil.
    func add(_ samples: UnsafePointer<Float>?, count total: Int) {
        var offset = 0
        while offset < total {
            let count = min(total - offset, spectrumHopSamples - sinceHop)
            window.withUnsafeMutableBufferPointer { window in
                let base = window.baseAddress!
                base.update(from: base + count, count: Self.points - count)
                let end = base + Self.points - count
                if let samples {
                    end.update(from: samples + offset, count: count)
                } else {
                    end.update(repeating: 0, count: count)
                }
            }
            offset += count
            sinceHop += count
            if sinceHop == spectrumHopSamples {
                sinceHop = 0
                hop()
            }
        }
    }

    static func hz(_ key: Int) -> Double { 440 * pow(2, (Double(key) - 69) / 12) }

    /// The MIDI key, fractional, of the peak at `bin` of `levels`, placed by a parabola
    /// through it and its neighbors.
    private func exactKey(_ bin: Int, _ levels: [Float]) -> Double {
        let (a, b, c) = (levels[bin - 1], levels[bin], levels[bin + 1])
        let offset = parabolicOffset(a, b, c)
        return 69 + 12 * log2((Double(bin) + Double(offset)) * binHz / 440)
    }

    private func hop() {
        hops += 1
        window.withUnsafeBufferPointer { window in
            power.withUnsafeMutableBufferPointer { power in
                fft.power(of: window.baseAddress!, into: power.baseAddress!)
            }
        }
        if findsNotes { findNotes() }
        if let afterHop {
            power.withUnsafeBufferPointer { afterHop($0, fft.fullScalePower) }
        }
    }

    private func findNotes() {
        newest = (newest + 1) % history.count
        let length = vDSP_Length(power.count)
        var scale = 1 / fft.fullScalePower
        var tiny: Float = 1e-12
        var ten: Float = 10
        var count = Int32(power.count)
        history[newest].withUnsafeMutableBufferPointer { levels in
            let base = levels.baseAddress!
            vDSP_vsmsa(power, 1, &scale, &tiny, base, 1, length)
            vvlog10f(base, base, &count)
            vDSP_vsmul(base, 1, &ten, base, 1, length)
        }
        let levels = history[newest]
        let before = history[(newest + 1) % history.count]
        let first = max(Int(Self.hz(Self.keys.lowerBound) * 0.97 / binHz), 6)
        let last = min(Int(Self.highestPartialHz / binHz), power.count - 7)
        var top: Float = -120
        for bin in first...last { top = max(top, levels[bin]) }
        loudest = max(loudest - Self.loudFallDB * Float(hopSeconds), Self.floorDB)

        noted *= keep
        read *= keep
        decayed *= keep
        tuned *= keep
        for index in notes.indices { follow(&notes[index], levels) }
        notes.removeAll {
            $0.age > Self.longestHops || $0.age > Self.peakHops && strength($0.level) <= 0
        }

        candidates.removeAll(keepingCapacity: true)
        for bin in first...last
        where levels[bin] > levels[bin - 1] && levels[bin] >= levels[bin + 1] {
            let level = levels[bin]
            let was = max(before[bin - 1], before[bin], before[bin + 1])
            guard level - was >= Self.riseDB, level >= top - Self.belowLoudest,
                level >= Self.floorDB
            else { continue }
            var floor: Float = 0
            for side in 3...6 { floor += levels[bin - side] + levels[bin + side] }
            guard level - floor / 8 >= Self.prominenceDB else { continue }
            let key = Int(exactKey(bin, levels).rounded())
            guard key >= 0 && key < 128, quiet[key] == 0 else { continue }
            quiet[key] = Self.refractoryHops
            candidates.append((key, bin, level))
        }
        for key in quiet.indices where quiet[key] > 0 { quiet[key] -= 1 }
        inferFundamentals(levels)
        // The loudest first. A key a semitone from a note just struck is its smear, one a
        // partial's step over it is its partial, and one a partial's step under it is its
        // fundamental, which takes its place.
        candidates.sort { $0.level > $1.level }
        var struck = 0
        for candidate in candidates where struck < Self.mostAtOnce {
            guard Self.keys.contains(candidate.key) else { continue }
            let covered = notes.contains {
                $0.age <= Self.riseHops
                    && (abs($0.key - candidate.key) <= 1
                        || Self.partialSteps.contains(candidate.key - $0.key))
            }
            if covered { continue }
            if let partial = notes.lastIndex(where: {
                $0.age <= Self.riseHops && Self.partialSteps.contains($0.key - candidate.key)
            }) {
                if notes[partial].age == 0 { struck -= 1 } else { noted -= 1 }
                notes.remove(at: partial)
            }
            if notes.count == Self.slots { notes.removeFirst() }
            notes.append(
                Note(
                    key: candidate.key, bin: candidate.bin, level: candidate.level,
                    peak: candidate.level, age: 0))
            struck += 1
        }
        for note in notes where note.age == 0 {
            loudest = max(loudest, note.level)
            noted += 1
        }
        let rate = noted * (1 - keep) / Float(hopSeconds)
        let decaying = read > 1 ? decayed / read : 0
        let tuning = noted > 1 ? simd_length(tuned) / noted : 0
        let pace = Self.smooth(rate, Self.rate.rise) * (1 - Self.smooth(rate, Self.rate.fall))
        let target = pace * Self.smooth(decaying, Self.decaying) * Self.smooth(tuning, Self.tuning)
        confidence += (target - confidence) * (1 - keep)
    }

    /// A note struck an octave or a twelfth over a key still ringing barely rises at its
    /// fundamental, which the ringing partial already fills, but its own partials do: two
    /// keys rising now or a moment ago that are neighboring partials of a key ringing at
    /// least as loud strike that key, and a note struck a moment ago at one of them is
    /// taken back.
    private func inferFundamentals(_ levels: [Float]) {
        let count = candidates.count
        for first in 0..<count {
            let a = candidates[first]
            for second in 0..<(count + notes.count) {
                let fromNote = second >= count
                if fromNote ? notes[second - count].age > Self.riseHops : second <= first {
                    continue
                }
                let b =
                    fromNote
                    ? (key: notes[second - count].key, level: notes[second - count].peak)
                    : (key: candidates[second].key, level: candidates[second].level)
                let (low, high) = a.key < b.key ? (a.key, b.key) : (b.key, a.key)
                guard let (lower, _) = Self.neighborPartials.first(where: { $1 - $0 == high - low })
                else { continue }
                let key = low - lower
                let bin = Int((Self.hz(key) / binHz).rounded())
                let loudest = max(a.level, b.level)
                guard Self.keys.contains(key), bin >= 2,
                    max(levels[bin - 1], levels[bin], levels[bin + 1]) >= loudest - Self.ringingDB,
                    !candidates.contains(where: { abs($0.key - key) <= 1 })
                else { continue }
                candidates.append((key, bin, loudest + 0.01))
                if fromNote {
                    noted -= 1
                    notes.remove(at: second - count)
                }
                break
            }
        }
    }

    private static func smooth(_ x: Float, _ range: ClosedRange<Float>) -> Float {
        let t = min(max((x - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
        return t * t * (3 - 2 * t)
    }

    private func follow(_ note: inout Note, _ levels: [Float]) {
        note.age += 1
        note.level = max(levels[note.bin - 1], levels[note.bin], levels[note.bin + 1])
        if note.age <= Self.peakHops {
            note.peak = max(note.peak, note.level)
            loudest = max(loudest, note.peak)
        }
        if note.age == Self.peakHops {
            // The note fills the window now: its key from its peak's frequency.
            var bin = note.bin
            for near in (note.bin - 2)...(note.bin + 2) where levels[near] > levels[bin] {
                bin = near
            }
            let exact = exactKey(bin, levels)
            note.key = Int(exact.rounded())
            note.bin = bin
            let turn = Float(2 * Double.pi * (exact - exact.rounded()))
            tuned += SIMD2(cos(turn), sin(turn))
            heard?.append(
                (Double(hops - Self.peakHops) * hopSeconds, note.key, strength(note.peak)))
        }
        if note.age == Self.decayHops {
            read += 1
            if note.peak - note.level >= Self.decayingDB { decayed += 1 }
        }
    }
}
