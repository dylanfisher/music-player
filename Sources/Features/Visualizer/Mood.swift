/// The director's moods (ADR 0246): a section's downbeat changes it, eased, and each moves the
/// values its own way.
extension Director {
    enum Mood: String, CaseIterable {
        case ribbons, field, vortex, shells
    }

    /// How a mood moves the values: the spread it adds, and what the pace, the orbs'
    /// attraction and spin and the flow are multiplied by, and the camera distance it adds;
    /// a field brings the camera in, so the field fills the picture.
    struct MoodShape: Equatable {
        var spread: Float
        var pace: Float
        var attraction: Float
        var spin: Float
        var flow: Float
        var distance: Float

        static func of(_ mood: Mood) -> MoodShape {
            switch mood {
            case .ribbons:
                MoodShape(spread: 0, pace: 1, attraction: 1, spin: 1, flow: 1, distance: 0)
            case .field:
                MoodShape(spread: 1, pace: 0.7, attraction: 1, spin: 1, flow: 1, distance: -0.6)
            case .vortex:
                MoodShape(spread: 0, pace: 1.3, attraction: 1.6, spin: 2.2, flow: 0.4, distance: 0)
            case .shells:
                MoodShape(
                    spread: 0.1, pace: 0.9, attraction: 2.5, spin: 0.3, flow: 0.5, distance: 0.3)
            }
        }

        func mixed(with other: MoodShape, _ share: Float) -> MoodShape {
            func mix(_ a: Float, _ b: Float) -> Float { a + (b - a) * share }
            return MoodShape(
                spread: mix(spread, other.spread), pace: mix(pace, other.pace),
                attraction: mix(attraction, other.attraction), spin: mix(spin, other.spin),
                flow: mix(flow, other.flow), distance: mix(distance, other.distance))
        }
    }
}
