/// A look between two others in the audition (item 26, ADR 0448): its parents, A and B, the
/// share of the way from A to B, and its kind. The director holds it as a change from A to B
/// stopped at the share.
package struct LookMiddle: Equatable, Sendable {
    /// What the middle is: A's and B's shapes blended (`LookShape.mixed`), or mingled, each
    /// particle steering by one of the two (ADR 0281).
    package enum Kind: String, Codable, Sendable {
        case blend, mingle
    }

    package var from: Look
    package var to: Look
    /// 0 to 1, strictly between: at 0 or 1 the look is a parent's alone.
    package var share: Float
    package var kind: Kind

    /// The parent nearer the share: A under half, B from half. The axes that don't mix, the
    /// orbs' arrangement and count, are its.
    var nearer: Look { share < 0.5 ? from : to }
}

extension Director {
    /// The middle the audition asks the director to hold this frame, nil for none (ADR 0448).
    /// While one is held the director makes no change of look of its own, and the panel's
    /// fixed look waits; when the audition stops asking, the picture eases on from the middle.
    package mutating func audition(middle: LookMiddle?) {
        looks.asked = middle
    }
}
