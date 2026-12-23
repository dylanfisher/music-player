import Foundation

/// The ceiling on white (ADR 0252): from the share of the frame near white the GPU last
/// counted, how far the slow trails' light, then the picture's, comes down so that share stays
/// under White Ceiling; and from the share the trails light, how much sooner their tails fade
/// and how much of the trailing share draws dark. Values in, values out.
package struct LightCeiling {
    /// One frame's values for the renderer.
    package struct Frame: Equatable {
        /// What the slow trails' light and the rest of the picture's are multiplied by.
        package var trails: Float = 1
        package var picture: Float = 1
        /// What the slow trails' fade time is multiplied by.
        package var fade: Float = 1
        /// How full the frame is of the trails' light, 0 to 1, which the dark share follows.
        package var fullness: Float = 0

        package init() {}
    }

    /// The stops the trails come down before the picture does, with the frame full of them.
    static let trailStops: Float = 2
    /// The most stops the picture comes down.
    static let pictureStops: Float = 3
    /// How fast it comes down, in stops a second at twice the ceiling, and goes back up, in
    /// stops a second, once the share is under `holdUnder` of the ceiling. Between the two
    /// it holds, so a steady picture's exposure stays where it is and never pumps.
    static let downRate: Float = 1.5
    static let upRate: Float = 0.15
    static let holdUnder: Float = 0.6
    /// The light, in the frame drawn, from which a pixel counts as near white: past it a
    /// pixel reads as white on any screen, the knee's SDR white or the tone curve's top.
    package static let nearWhite: Float = 0.9
    /// The light of the slow trails alone from which a pixel counts as lit by them.
    package static let trailLit: Float = 0.25
    /// The trails' lit share over which the dark share comes in, fully at its top.
    static let fullRange: ClosedRange<Float> = 0.1...0.5
    /// How fast the fullness and the fade follow the count.
    static let fillSeconds: Float = 2

    private(set) var stops: Float = 0
    /// The trails' lit share, eased.
    private var fill: Float = 0
    package private(set) var frame = Frame()
    /// The highlights' room, from the same count at a brighter level (ADR 0532).
    package var room = HighlightRoom()

    package init() {}

    /// The frame for a step of `dt`, with the shares near `white` and lit by the `trails` the
    /// GPU last counted, under `ceiling`, the trails' tails fading `tailFade` stops sooner
    /// with the frame full of them.
    package mutating func step(
        dt: Float, white: Float?, trails: Float?, ceiling: Float, tailFade: Float
    ) -> Frame {
        if let white, ceiling < 1 {
            if white > ceiling {
                stops += dt * Self.downRate * min((white - ceiling) / ceiling, 2)
            } else if white < Self.holdUnder * ceiling {
                stops -= dt * Self.upRate
            }
        } else if ceiling >= 1 {
            stops -= dt * Self.upRate
        }
        fill += ((trails ?? 0) - fill) * SongCues.share(dt, Self.fillSeconds)
        // With no trails lit the picture comes down at once, not after the trails' stops.
        let trailRoom = Self.trailStops * min(fill / Self.fullRange.lowerBound, 1)
        stops = min(max(stops, 0), trailRoom + Self.pictureStops)
        frame.trails = exp2(-min(stops, trailRoom))
        frame.picture = exp2(-max(stops - trailRoom, 0))
        frame.fullness = TrackCharacter.smooth(fill, Self.fullRange)
        frame.fade = exp2(-tailFade * min(fill / Self.fullRange.upperBound, 1))
        return frame
    }
}
