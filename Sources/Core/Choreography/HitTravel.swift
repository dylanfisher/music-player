import Foundation
import simd

/// How a kick travels through the body (item 27, slice 1, ADR 0445): it enters at a point and
/// passes from cell to cell of the density grid at a speed the director sets, so a front
/// crosses the form, running ahead through its dense parts and lagging in its thin ones and
/// bending round its holes, and the kick's wave and throw reach each particle as the front
/// does. The director draws, for each kick, where it enters: at the body's dense core, where
/// the kick's wave starts, so the front spreads out from within, or at its edge on a side, so
/// it crosses the body; and for each look the front's pace. Both from a stream of its own (the
/// track's seed `^ salt`), so the other streams keep their order.
///
/// The way and `out` are the one place the entry is set: a later slice can set them from the
/// kick's stereo pan (item 16) by writing `Frame.way` and `Frame.out` in the director's step,
/// and the renderer reads nothing else for it.
package struct HitTravel {
    /// What the renderer reads on a step.
    package struct Frame: Equatable, Sendable {
        /// The share of the hit that travels: 0 throws every particle at once, as before; 1
        /// throws each as the front reaches it.
        package var share: Float = 0
        /// The front's speed in the flock's radii a second.
        package var speed: Float = 0
        /// The way from the body's centre to the point the kick enters at, a unit: x along the
        /// camera's right, y its up, z toward the eye.
        package var way = SIMD3<Float>(1, 0, 0)
        /// 0 for an entry at the core, where the kick's wave starts; 1 for one on the body's
        /// edge along `way`.
        package var out: Float = 0

        package static let none = Frame()
    }

    /// The stream's salt, apart from the snare's spray, target and parts.
    static let salt: UInt32 = 0x0445_7A4B
    /// The pace a look draws, as a share of Hit Speed's: a look's fronts cross a little slower
    /// or faster than another's.
    static let paces: ClosedRange<Float> = 0.75...1.35
    /// How far the entry's way leans out of the camera's plane at most, against 1 in it, so
    /// the front starts on a side that shows.
    static let lean: Float = 0.4
    /// The beat's length the speed is reckoned on is held to this, so a clock not yet locked
    /// gives no front that stands still or jumps.
    static let beats: ClosedRange<Float> = 0.25...1.5
    /// The share of kicks that enter at the edge; the rest enter at the core, a light that
    /// spreads from the centre as the owner liked on "Resist" (item 23, round 4).
    static let edgeShare: Float = 0.5

    /// The look's pace, a share of Hit Speed.
    private(set) var pace: Float = 1
    private var random = SeededRandom(seed: 1)
    private var seed: UInt32?
    /// The director's count of changes of look when this last drew a pace.
    private var changes = 0
    /// The last kick's way, and whether it entered at the edge.
    var way = SIMD3<Float>(1, 0, 0)
    private(set) var out: Float = 0
    /// The entries a loop's kicks take again (ADR 0630).
    private var loop = LoopHits<(way: SIMD3<Float>, out: Float)>(answer: 1)

    /// Follows the director: a new `seed` starts the stream over from it; a new count of
    /// `changes` of look draws a pace.
    mutating func follow(seed: UInt32, changes: Int) {
        if seed != self.seed {
            self.seed = seed
            random = SeededRandom(seed: seed ^ Self.salt)
            loop.clear()
        }
        if changes != self.changes {
            let width = Self.paces.upperBound - Self.paces.lowerBound
            pace = Self.paces.lowerBound + width * random.next()
        }
        self.changes = changes
    }

    /// Draws the next kick's entry: at the edge one time in `edgeShare`, else at the core;
    /// and a way any way round in the camera's plane, leaning out of it by up to `lean`. A kick at
    /// `hit` that repeats another enters as that one did; the stream goes on as if it hadn't.
    mutating func drawWay(at hit: LoopHit? = nil) -> SIMD3<Float> {
        out = random.next() < Self.edgeShare ? 1 : 0
        let turn = 2 * Float.pi * random.next()
        let lean = Self.lean * (2 * random.next() - 1)
        way = simd_normalize(SIMD3(cos(turn), sin(turn), lean))
        (way, out) = loop.take((way, out), at: hit)
        return way
    }

    /// The frame at Hits Travel `share` and Hit Speed `widths` (the body's widths a beat), on
    /// a beat of `beat` seconds: the speed in radii a second, the body's width its bound's
    /// diameter.
    func frame(share: Float, widths: Float, beat: Float) -> Frame {
        let share = min(max(share, 0), 1)
        guard share > 0, widths > 0 else { return .none }
        let beat = min(max(beat, Self.beats.lowerBound), Self.beats.upperBound)
        let speed = widths * pace * 2 * FlockSpace.sphereRadius / beat
        return Frame(share: share, speed: speed, way: way, out: out)
    }
}

extension Director {
    /// The kick's travel on `direction`: a new way for each kick that starts a wave, the look's
    /// pace, and the panel's Hits Travel and Hit Speed. Out of line, so `step`'s frame stays
    /// small.
    @inline(never)
    mutating func stepHitTravel(_ direction: inout Direction, beat: Float, base: TuningValues) {
        heardSnare.travel.follow(seed: trackSeed, changes: looks.changes)
        let share = base.float(.hitsTravel)
        if direction.kickWave > 0, share > 0 {
            _ = heardSnare.travel.drawWay(at: loopHit(base))
            if bassNotes.frame.amount > 0, let side = bassNotes.side {
                heardSnare.travel.keepClear(of: side)
            }
        }
        direction.hitTravel = heardSnare.travel.frame(
            share: share, widths: base.float(.hitTravelSpeed), beat: beat)
    }
}
