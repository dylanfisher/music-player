import Foundation
import simd

/// A display as the visualizer's windows see it (ADR 0533).
package struct DisplayPlace: Equatable, Sendable {
    /// Its `CGDirectDisplayID`.
    package var id: UInt32
    /// Where it lies among the displays, in points, y up, as `NSScreen.frame`.
    package var frame: CGRect
    /// Its pixels a point.
    package var scale: Double
    package var framesPerSecond: Int

    package init(id: UInt32, frame: CGRect, scale: Double, framesPerSecond: Int) {
        (self.id, self.frame, self.scale) = (id, frame, scale)
        self.framesPerSecond = framesPerSecond
    }
}

/// What the displays show together: the same picture each, or one picture across them all.
package enum DisplayArrangement: Sendable {
    case same, spanning
}

/// The part of the whole picture one display shows, in that display's own pixels.
package struct ViewPart: Equatable, Sendable {
    /// The whole picture's size, and where the part lies in it from the top left.
    package var canvas: SIMD2<Float>
    package var origin: SIMD2<Float>
    package var size: SIMD2<Float>

    package init(canvas: SIMD2<Float>, origin: SIMD2<Float>, size: SIMD2<Float>) {
        (self.canvas, self.origin, self.size) = (canvas, origin, size)
    }

    /// The whole of a picture `width` by `height`.
    package init(width: Int, height: Int) {
        let size = SIMD2(Float(width), Float(height))
        self.init(canvas: size, origin: .zero, size: size)
    }

    /// What `place` shows of one picture over the union of `places`: whatever lies between two
    /// displays, or past the edge of a shorter one, is drawn nowhere.
    package init(of place: DisplayPlace, across places: [DisplayPlace]) {
        let union = places.reduce(place.frame) { $0.union($1.frame) }
        func pixels(_ x: CGFloat, _ y: CGFloat) -> SIMD2<Float> {
            SIMD2(Float(x * place.scale), Float(y * place.scale))
        }
        self.init(
            canvas: pixels(union.width, union.height),
            origin: pixels(place.frame.minX - union.minX, union.maxY - place.frame.maxY),
            size: pixels(place.frame.width, place.frame.height))
    }

    /// Whether a target `width` by `height` holds it, pixel for pixel.
    package func fits(width: Int, height: Int) -> Bool {
        size == SIMD2(Float(width), Float(height))
    }

    /// Takes the whole picture's clip space to the part's, which fills its own.
    package var crop: simd_float4x4 {
        let scale = canvas / size
        let middle = (origin + size / 2) / canvas * 2 - 1
        return simd_float4x4(
            SIMD4(scale.x, 0, 0, 0), SIMD4(0, scale.y, 0, 0), SIMD4(0, 0, 1, 0),
            SIMD4(-middle.x * scale.x, middle.y * scale.y, 0, 1))
    }
}

extension DisplayPlace {
    /// The display whose refresh drives the simulation, of `places`: the fastest of those whose
    /// window can be seen, so none of the others is shown fewer frames than it has; of equals
    /// `usual`, where the window was, then the first. With every window covered, as with none.
    package static func driver(
        of places: [DisplayPlace], covered: Set<UInt32> = [], usual: UInt32?
    ) -> DisplayPlace? {
        let seen = places.filter { !covered.contains($0.id) }
        let from = seen.isEmpty ? places : seen
        guard let fastest = from.map(\.framesPerSecond).max() else { return nil }
        let candidates = from.filter { $0.framesPerSecond == fastest }
        return candidates.first { $0.id == usual } ?? candidates.first
    }
}

/// Which of the driving display's frames another display draws: each at its own refresh, kept to
/// on average where the two rates don't divide.
package struct ViewPace: Sendable {
    package var refresh: Double
    private var next: Double?

    package init(refresh: Double) { self.refresh = refresh }

    /// Whether the display is due the frame at `now`, the frames `tick` seconds apart.
    package mutating func isDue(now: Double, tick: Double) -> Bool {
        guard let due = next else {
            next = now + refresh
            return true
        }
        guard now >= due - tick / 2 else { return false }
        // Behind by more than a refresh, as after a pause, it starts over.
        next = (now - due > refresh ? now : due) + refresh
        return true
    }
}
