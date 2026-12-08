import Analysis

/// What the music does to the flock: louder music moves it faster and lights it brighter, the
/// low bands more than the high. With nothing tapped the flock drifts at its resting speed and
/// brightness.
struct AudioDrive: Equatable {
    /// Multiplies the top speed.
    var speed: Float
    /// Multiplies each particle's brightness.
    var brightness: Float

    static let resting = AudioDrive(speed: 1, brightness: 1)
    /// The most each can grow over resting, at full scale.
    static let maxSpeedGain: Float = 1.5
    static let maxBrightnessGain: Float = 1.2

    init(speed: Float, brightness: Float) {
        self.speed = speed
        self.brightness = brightness
    }

    init(_ features: LiveFeatures) {
        guard features.isTapped else {
            self = .resting
            return
        }
        // The lowest five bands, 30 to 213 Hz, the low onset group's.
        let low =
            (features.bands[0] + features.bands[1] + features.bands[2]
                + features.bands[3] + features.bands[4]) / 5
        let level = min(max(features.level, 0), 1)
        let lift = min(max(0.5 * level + 0.5 * low, 0), 1)
        self.init(
            speed: 1 + Self.maxSpeedGain * lift * lift,
            brightness: 1 + Self.maxBrightnessGain * level)
    }
}
