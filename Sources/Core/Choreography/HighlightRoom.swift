import Foundation

/// How far past its usual cap the flock's brightest light may rise on an HDR screen (ADR 0532):
/// a frame with little bright area opens the room, a frame with much closes it, from the share
/// of the frame the GPU last counted past `bright`. The count reads the light as drawn with the
/// room shut, so opening it never moves the count. Values in, values out.
package struct HighlightRoom {
    /// The room over the knee with little of the frame bright and the lever whole.
    package static let widest: Float = 6
    /// The light, drawn with the room shut, from which a pixel counts as bright: twice SDR
    /// white. Dimmer light gains next to nothing from the room.
    package static let bright: Float = 2
    /// The share of the frame past `bright` over which the room shuts, and the part of it under
    /// which the room opens. Between the two it holds, so a steady picture never pumps.
    static let most: Float = 0.02
    static let opensUnder: Float = 0.5
    /// How long it takes to shut with the share at twice `most` or over, and to open.
    static let shutSeconds: Float = 0.15
    static let openSeconds: Float = 4
    /// How far the flock's cap stays under the accents' peak, so a hit still stands over it.
    static let underAccents: Float = 1
    /// How much of the lever's room the calmest music gets.
    static let calmReach: Float = 0.6

    /// How far open the room is, 0 to 1.
    package private(set) var open: Float = 0

    /// Moves the room for a step of `dt`, by the share of the frame `share` last counted past
    /// `bright`, nil before the first count. A screen with no room for the count to see past
    /// `bright`, at `headroom`, shuts it, so it opens slowly once there is some.
    package mutating func step(dt: Float, share: Float?, headroom: Float) {
        guard let share, headroom > Self.bright else {
            open = max(open - dt / Self.shutSeconds, 0)
            return
        }
        if share > Self.most {
            open -= dt / Self.shutSeconds * min((share - Self.most) / Self.most, 1)
        } else if share < Self.opensUnder * Self.most {
            open += dt / Self.openSeconds
        }
        open = min(max(open, 0), 1)
    }

    /// The light the flock's cap rises over its usual `cap`, at `reach` of the lever's room, 0
    /// to 1, `usual` the room it has with this at 0, under the accents' peak `peak`; 0 exactly
    /// at reach 0, with the room shut, and where the screen has no more to give.
    package func extra(reach: Float, usual: Float, cap: Float, peak: Float) -> Float {
        let eased = open * open * (3 - 2 * open)
        return max(min((Self.widest - usual) * reach * eased, peak - Self.underAccents - cap), 0)
    }
}

extension Director {
    /// How much of HDR Highlights' room the music gets now (ADR 0532): all of it on hard music,
    /// `HighlightRoom.calmReach` on the calmest, by the calm shown, which eases.
    package var highlightReach: Float {
        1 - (1 - HighlightRoom.calmReach) * min(max(shown.calm, 0), 1)
    }
}

/// The headroom a picture is drawn for, following its screen's (ADR 0532): the screen's moves
/// in steps with its brightness, and at once when the window changes screens. It eases by ratio,
/// down fast, since light over the new headroom is cut off meanwhile, and up slower.
package struct HeadroomFollow: Sendable {
    static let downSeconds: Double = 0.08
    static let upSeconds: Double = 0.4
    /// The ratio from the screen's at which it lands on it, so a steady screen is met exactly.
    static let lands: Float = 1.002

    package private(set) var value: Float?

    package init() {}

    /// The headroom to draw for `seconds` after the last frame, on a screen that shows
    /// `target`: the screen's own at the first frame.
    package mutating func step(toward target: Float, seconds: Double) -> Float {
        let target = max(target, 1)
        guard let last = value, seconds.isFinite, max(last, target) / min(last, target) > Self.lands
        else {
            value = target
            return target
        }
        let time = target < last ? Self.downSeconds : Self.upSeconds
        let share = Float(1 - exp(-max(seconds, 0) / time))
        let next = last * pow(target / last, share)
        value = next
        return next
    }
}
