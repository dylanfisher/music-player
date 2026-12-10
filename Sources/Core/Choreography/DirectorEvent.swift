/// What the director fires (ADR 0246): a phrase's events, the reasons for a burst, and every
/// event a step can report.
extension Director {
    /// What a phrase's downbeat can do.
    package enum PhraseEvent: String, CaseIterable {
        case comet
        case hueJump = "hue jump"
        case spinFlip = "spin flip"
        case flowFlip = "flow flip"
        case spread
    }

    /// What a burst was for.
    package enum BurstReason: String {
        case drop, entrance, macro
    }

    package enum Event: Equatable, CustomStringConvertible {
        case phrase(PhraseEvent)
        case cue(SongCues.Cue)
        case entrance
        case burst(BurstReason)
        case unclump(PhraseEvent)
        case look(Formation)
        case bar
        /// A calm track's planned rise: the whole field widens and brightens.
        case swell

        package var description: String {
            switch self {
            case .phrase(let event): "phrase: \(event.rawValue)"
            case .cue(let cue): cue.rawValue
            case .entrance: "entrance"
            case .burst(let reason): "burst: \(reason.rawValue)"
            case .unclump(let event): "unclump: \(event.rawValue)"
            case .look(let formation): "look: \(formation.rawValue)"
            case .bar: "bar"
            case .swell: "swell"
            }
        }
    }
}
