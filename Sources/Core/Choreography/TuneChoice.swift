/// A choice parameter's options, as an enum whose raw values are the identifiers the text uses.
package protocol TuneChoice: RawRepresentable<String>, CaseIterable, Equatable
where AllCases == [Self] {
    var label: String { get }
}

/// How far each frame steps the flock (ADR 0245).
package enum TimestepMode: String, TuneChoice {
    /// The time between the draw callbacks, which jitter by a millisecond or more.
    case measured
    /// The screen's frame interval, times the frames the interval spans when some are dropped.
    case fixed
    /// The measured interval, averaged.
    case smoothed

    package var label: String {
        switch self {
        case .measured: "Measured"
        case .fixed: "Fixed to frames"
        case .smoothed: "Smoothed"
        }
    }
}

/// How each particle is drawn.
package enum StreakMode: String, TuneChoice {
    /// A line back along its velocity, one pixel wide.
    case lines
    /// A line back to where it was last frame, so consecutive streaks meet.
    case joined
    /// A soft, anti-aliased capsule from where it was to where it is.
    case sprites

    package var label: String {
        switch self {
        case .lines: "Lines along velocity"
        case .joined: "Lines from last position"
        case .sprites: "Soft sprites"
        }
    }

    /// What the shaders read.
    package var index: Float { Float(Self.allCases.firstIndex(of: self)!) }
}

package enum UpscaleFilter: String, TuneChoice {
    case linear, nearest
    package var label: String { rawValue.capitalized }
}

/// Where the features the flock follows come from.
package enum AudioMode: String, TuneChoice {
    case live
    /// Held at the values they had when frozen.
    case frozen
    /// Nothing tapped.
    case none
    /// `TestPattern`, a 120 BPM beat in phrases with a breakdown and a drop.
    case pattern
    /// `ToneSource`, one sine at a time.
    case tones

    package var label: String {
        switch self {
        case .live: "Live"
        case .frozen: "Frozen"
        case .none: "No audio"
        case .pattern: "Test pattern"
        case .tones: "Tones"
        }
    }
}

/// How many beats a phrase of the director's runs.
enum PhraseLength: String, TuneChoice {
    case beats8 = "8"
    case beats16 = "16"
    case beats32 = "32"

    var label: String { "\(rawValue) beats" }
    var beats: Int { Int(rawValue)! }
}

/// How many particles to draw: the device's tier, or a fixed count.
enum ParticleChoice: String, TuneChoice {
    case tier
    case k50 = "50000"
    case k150 = "150000"
    case k300 = "300000"
    case k500 = "500000"
    case m1 = "1000000"
    case m2 = "2000000"
    case m3 = "3000000"
    case m4 = "4000000"
    case m5 = "5000000"
    case k7500 = "7500000"
    case m10 = "10000000"

    var label: String {
        guard let count else { return "Device tier" }
        return count.formatted()
    }

    /// The count, or nil for the device's tier.
    var count: Int? { Int(rawValue) }
}
