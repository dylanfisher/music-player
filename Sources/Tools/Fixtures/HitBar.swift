import Foundation

/// A drum track at 120 BPM with every hit's time known (plan item 10): a bar of sixteenths with
/// the kick on 1, 3 and the and of 3 (off the grid's beat), the snare on 2 and 4, hats on the
/// other eighths, so every eighth has one hit and no two kinds land together. The picture's
/// hit measure (`HitStills`) draws it and the drums tracker's tests read it.
enum HitBar {
    enum Drum { case kick, snare, hat }

    static let sixteenth = 0.125
    static let bar: [Int: Drum] = [
        0: .kick, 2: .hat, 4: .snare, 6: .hat, 8: .kick, 10: .kick, 12: .snare, 14: .hat,
    ]

    /// The seconds of each `drum` hit from `after` to `seconds`.
    static func times(of drum: Drum, after: Double = 0, seconds: Double) -> [Double] {
        (0..<Int(seconds / sixteenth)).compactMap { step in
            let at = Double(step) * sixteenth
            return bar[step % 16] == drum && at >= after ? at : nil
        }
    }

    /// The latest `drum` hit at or before sixteenth `step`, in sixteenths back.
    static func since(_ drum: Drum, step: Int) -> Int? {
        (0..<16).first { back in step - back >= 0 && bar[(step - back) % 16] == drum }
    }

    /// White noise from the frame alone, so both channels hear the same, -1 to 1.
    static func noise(_ frame: Int) -> Double {
        var hash = UInt64(bitPattern: Int64(frame)) &* 0x9E37_79B9_7F4A_7C15
        hash ^= hash >> 31
        hash &*= 0xBF58_476D_1CE4_E5B9
        hash ^= hash >> 29
        return Double(Int64(bitPattern: hash)) / Double(Int64.max)
    }

    /// The track's sample at `frame` of `rateHz`, -1 to 1: a kick falling from 150 to 50 Hz, a
    /// snare of noise and a 190 Hz body, a hat of the noise's highs.
    static func sample(_ frame: Int, rateHz: Int) -> Double {
        let t = Double(frame) / Double(rateHz)
        let step = Int(t / sixteenth)
        func after(_ drum: Drum) -> Double? {
            since(drum, step: step).map { t - Double(step - $0) * sixteenth }
        }
        let noise = Self.noise(frame)
        var value = 0.0
        if let k = after(.kick) {
            let phase = 2 * .pi * (50 * k + 100 * (1 - exp(-30 * k)) / 30)
            value += 0.7 * sin(phase) * exp(-12 * k)
        }
        if let s = after(.snare) {
            value += 0.35 * noise * exp(-20 * s) + 0.25 * sin(2 * .pi * 190 * s) * exp(-25 * s)
        }
        if let h = after(.hat) {
            // The noise's first difference, its highs.
            value += 0.2 * (noise - Self.noise(frame - 1)) * exp(-70 * h)
        }
        return max(-1, min(1, value))
    }
}
