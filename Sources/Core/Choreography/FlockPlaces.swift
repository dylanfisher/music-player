import Foundation
import simd

/// Where the flocks that have parted from the body are (`Tempers`), as the camera is told of them
/// (ADR 0643): the few places of the tempers' grid that stand out most, and the one the camera goes by.
/// Read from the GPU's count of the grid when it comes back, about twice a second.
///
/// **How far a place stands out** is a product of quantities: how much is there, how tight it is, how much of it
/// is of one temper, how clear of the body and how unlike the other flocks it is, and how much its way has
/// changed lately against theirs. No flock is named or counted, and none has a turn.
///
/// **The one the camera goes by** is the place that stands out most, where the last one counts for more the
/// less long it has been looked at, so a look lasts long enough to be one move and then may pass on. One
/// that joins the body or thins out stops standing out, and nothing else is needed to let it go.
package struct FlockPlaces: Sendable {
    /// One block of the grid as the GPU sums it: the tempers there and in w the body's particles, the
    /// flocks' velocity and in w their number, and their places and in w their squared distance, each
    /// by their number.
    package struct Block: Sendable {
        package var like = SIMD4<Float>.zero
        package var going = SIMD4<Float>.zero
        package var at = SIMD4<Float>.zero

        init() {}
    }

    /// One place, in the flock's own space.
    package struct Place: Equatable, Sendable {
        package var at = SIMD3<Float>.zero
        /// Where it is heading, a second.
        package var heading = SIMD3<Float>.zero
        /// How far it reaches from its middle, and its share of the whole flock.
        package var wide: Float = 0
        package var share: Float = 0
        /// How far it stands out, 0 to 1.
        var stands: Float = 0
        var temper = SIMD3<Float>(0, 0, 1)

        /// How far the camera goes by it, 0 to 1: none for one that has as good as gone.
        package var sight: Float { TrackCharacter.smooth(stands, FlockPlaces.seen) }

        /// The place `seconds` later, no further on than one count is from the next.
        package func moved(_ seconds: Float) -> Place {
            var place = self
            place.at += heading * min(max(seconds, 0), 2 * CameraFloor.countSeconds)
            return place
        }
    }

    /// What the camera is given: the place it goes by, nil with none, and those that stand out, it among
    /// them.
    package struct Seen: Equatable, Sendable {
        package var drawn: Place?
        package var places: [Place] = []

        package init() {}

        package func moved(_ seconds: Float) -> Seen {
            var seen = self
            seen.drawn = drawn?.moved(seconds)
            seen.places = places.map { $0.moved(seconds) }
            return seen
        }
    }

    /// The blocks along a side of the grid.
    package static let side = 12
    /// How many places are kept at most, and how far apart those of one temper are, at least.
    static let most = 5
    static let apart: Float = 0.75
    /// The share of the flock under which a block is only dust, and that at which a place is half as large
    /// as counts.
    static let least: Float = 0.0004
    static let large: Float = 0.012
    /// How far a place stands out where the camera doesn't go by it and where it wholly does.
    static let seen: ClosedRange<Float> = 0.12...0.45
    /// How much more the place looked at counts at first, and the seconds over which that wears off.
    static let keeps: Float = 3
    static let keptSeconds: Float = 14
    /// The seconds over which a change of way is forgotten.
    static let stirSeconds: Float = 5
    /// The reach of a ball for the mean distance of what is in it, squared: five thirds.
    static let ball: Float = 1.291

    package private(set) var seen = Seen()
    /// The seconds the place has been looked at.
    private(set) var held: Float = 0
    private var ways: [SIMD4<Float>] = []
    private var stirs = [Float](repeating: 0, count: side * side * side)

    package init() {}

    /// Takes a count of `blocks`, `after` seconds after the last. `share` is what one particle's worth of
    /// `going.w` is of the whole flock.
    package mutating func take(_ blocks: [Block], share: Float, after: Float) {
        let changed = stirred(blocks, share: share, after: after)
        let all = blocks.reduce(SIMD4<Float>.zero) {
            $0 + SIMD4($1.like.x, $1.like.y, $1.like.z, $1.going.w)
        }
        let mean = SIMD3(all.x, all.y, all.z) / max(all.w, 1e-6)
        var found: [Place] = []
        for index in blocks.indices where blocks[index].going.w * share >= Self.least {
            if let place = place(blocks, index, share: share, mean: mean, changed: changed) {
                found.append(place)
            }
        }
        found.sort { $0.stands > $1.stands }
        var places: [Place] = []
        for place in found where places.count < Self.most {
            let isNew = places.allSatisfy {
                simd_distance($0.at, place.at) > Self.apart
                    || simd_dot($0.temper, place.temper) < 0.5
            }
            if isNew { places.append(place) }
        }
        let last = seen.drawn?.moved(after)
        func kept(_ place: Place) -> Float {
            guard let last else { return 0 }
            let near = max(1 - simd_distance(last.at, place.at) / Self.apart, 0)
            return near * max(simd_dot(last.temper, place.temper), 0)
        }
        let holds = Self.keeps * exp(-held / Self.keptSeconds)
        let drawn = places.max { a, b in
            a.stands * (1 + holds * kept(a)) < b.stands * (1 + holds * kept(b))
        }
        held = drawn.map { kept($0) > 0 } == true ? held + after : 0
        (seen.places, seen.drawn) = (places, drawn)
    }

    /// How much each block's way has changed lately, over what the flocks' has on the whole.
    private mutating func stirred(_ blocks: [Block], share: Float, after: Float) -> [Float] {
        let now = blocks.map { block in
            SIMD4(SIMD3(block.going.x, block.going.y, block.going.z), 0)
                / max(block.going.w, 1e-6) + SIMD4(0, 0, 0, block.going.w * share)
        }
        defer { ways = now }
        guard ways.count == blocks.count else { return stirs }
        let left = exp(-after / Self.stirSeconds)
        var (sum, count) = (Float(0), Float(0))
        for index in now.indices {
            let held = min(now[index].w, ways[index].w)
            stirs[index] *= left
            guard held >= Self.least else { continue }
            let off = now[index] - ways[index]
            stirs[index] += simd_length(SIMD3(off.x, off.y, off.z))
            sum += stirs[index]
            count += 1
        }
        let mean = sum / max(count, 1)
        return stirs.map { min(max($0 / max(mean, 0.05) - 1, 0), 1) }
    }

    /// The place round the block at `index`: what is of its temper there and in those beside it.
    private func place(
        _ blocks: [Block], _ index: Int, share: Float, mean: SIMD3<Float>, changed: [Float]
    ) -> Place? {
        func way(_ block: Block) -> SIMD3<Float> {
            SIMD3(block.like.x, block.like.y, block.like.z)
        }
        let own = way(blocks[index])
        guard simd_length(own) > 1e-4 else { return nil }
        let temper = simd_normalize(own)
        let cell = SIMD3(
            index % Self.side, index / Self.side % Self.side, index / (Self.side * Self.side))
        var (at, heading) = (SIMD4<Float>.zero, SIMD3<Float>.zero)
        var (number, alike, body, others) = (Float(0), Float(0), Float(0), Float(0))
        for z in max(cell.z - 1, 0)...min(cell.z + 1, Self.side - 1) {
            for y in max(cell.y - 1, 0)...min(cell.y + 1, Self.side - 1) {
                for x in max(cell.x - 1, 0)...min(cell.x + 1, Self.side - 1) {
                    let block = blocks[x + Self.side * (y + Self.side * z)]
                    body += block.like.w
                    others += block.going.w
                    guard block.going.w > 1e-6 else { continue }
                    // Of the block, what is of this temper.
                    let its = max(simd_dot(way(block), temper), 0)
                    let part = its / block.going.w
                    number += its
                    alike += its * part
                    at += part * block.at
                    heading += part * SIMD3(block.going.x, block.going.y, block.going.z)
                }
            }
        }
        guard number * share >= Self.least else { return nil }
        var place = Place()
        place.temper = temper
        place.share = number * share
        place.at = SIMD3(at.x, at.y, at.z) / number
        place.heading = heading / number
        let spread = max(at.w / number - simd_length_squared(place.at), 0).squareRoot()
        place.wide = Self.ball * spread
        // As tight as the body would be with as much in it, or as loose as it is wider.
        let even = cbrt(place.share)
        let tight = even / max(place.wide, even)
        let size = place.share / (place.share + Self.large)
        let clear = number / max(others + max(body, 0), 1e-6)
        let differs = 0.5 * (1 - simd_dot(temper, mean))
        place.stands = min(
            size * min(2 * tight, 1) * (alike / number) * clear * (0.7 + 0.6 * differs)
                * (1 + 0.5 * changed[index]), 1)
        return place
    }
}
