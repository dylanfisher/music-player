import Testing

@testable import Choreography

/// The highlights' room and the headroom the picture follows (ADR 0532).
@Suite struct HighlightRoomTests {
    static let dt: Float = 1.0 / 60

    /// The room after `seconds` of frames with `share` bright, from `room`.
    static func after(_ seconds: Float, share: Float?, headroom: Float = 8, _ room: HighlightRoom)
        -> HighlightRoom
    {
        var room = room
        for _ in 0..<Int(seconds / dt) { room.step(dt: dt, share: share, headroom: headroom) }
        return room
    }

    /// It opens over seconds on a dark frame, shuts in a fraction of one on a bright one, holds
    /// between the two, and is shut before the first count and on a screen with no room.
    @Test func theRoomShutsFastOpensSlowlyAndHoldsBetween() {
        let shut = HighlightRoom()
        let second = Self.after(1, share: 0, shut)
        #expect(second.open > 0 && second.open < 0.5)
        let open = Self.after(6, share: 0, shut)
        #expect(open.open == 1)
        let between = HighlightRoom.most * (1 + HighlightRoom.opensUnder) / 2
        #expect(Self.after(5, share: between, open).open == 1)
        #expect(Self.after(5, share: between, second).open == second.open)
        #expect(Self.after(0.3, share: 0.3, open).open == 0)
        #expect(Self.after(5, share: nil, shut).open == 0)
        #expect(Self.after(5, share: 0, headroom: 1, open).open == 0)
    }

    /// The whole room reaches six over the knee where the screen has it, stays under the
    /// accents' peak, and is exactly none at a lever of 0, shut, or on an SDR screen.
    @Test func theExtraKeepsUnderTheAccentsAndIsNoneAtZero() {
        let open = Self.after(6, share: 0, HighlightRoom())
        #expect(open.extra(reach: 1, usual: 2, cap: 3, peak: 15.9) == 4)
        #expect(abs(open.extra(reach: 1, usual: 2, cap: 3, peak: 5) - 1) < 1e-5)
        #expect(open.extra(reach: 1, usual: 2, cap: 3, peak: 3.1) == 0)
        #expect(open.extra(reach: 1, usual: 2, cap: 1, peak: 1) == 0)
        #expect(open.extra(reach: 0, usual: 2, cap: 3, peak: 15.9) == 0)
        #expect(HighlightRoom().extra(reach: 1, usual: 2, cap: 3, peak: 15.9) == 0)
    }

    /// The headroom drawn for starts on the screen's, never jumps toward a new one, falls
    /// faster than it rises, and lands on it exactly.
    @Test func theHeadroomFollowsTheScreensWithoutAJump() {
        var follow = HeadroomFollow()
        #expect(follow.step(toward: 8, seconds: 0) == 8)
        func frames(to target: Float) -> Int {
            var last = follow.value!
            for frame in 1...600 {
                let next = follow.step(toward: target, seconds: 1.0 / 60)
                #expect(max(next, last) / min(next, last) < 1.6, "\(last) to \(next)")
                last = next
                if next == target { return frame }
            }
            return .max
        }
        let down = frames(to: 1)
        let up = frames(to: 8)
        #expect(down < 60 && up > 2 * down && up < 300, "\(down) down, \(up) up")
    }
}
