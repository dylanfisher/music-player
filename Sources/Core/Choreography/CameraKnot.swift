import simd

/// Where the flock is far denser on one side than across its middle from there, as the last count
/// saw it (ADR 0561): something off the middle for the camera to look at. A ball is as dense either
/// side, so it has none. Read from the count the camera's floor already takes, when it comes back.
package struct CameraKnot {
    /// How the frame was seen when it was counted: its matrix, and the camera's right and up.
    package struct View: Sendable {
        package var projection: simd_float4x4
        package var right: SIMD3<Float>
        package var up: SIMD3<Float>

        package init(projection: simd_float4x4, right: SIMD3<Float>, up: SIMD3<Float>) {
            (self.projection, self.right, self.up) = (projection, right, up)
        }

        /// Where the flock's middle is on the frame, -1 to 1 right and up.
        var middle: SIMD2<Float> { seen(.zero) }

        private func seen(_ place: SIMD3<Float>) -> SIMD2<Float> {
            let clip = projection * SIMD4(place, 1)
            return SIMD2(clip.x, clip.y) / max(clip.w, 1e-3)
        }

        /// The place at `at` on the frame that is as deep as the flock's middle.
        func place(at: SIMD2<Float>) -> SIMD3<Float> {
            let (x, y) = (seen(right) - middle, seen(up) - middle)
            let turned = simd_float2x2(x, y)
            guard abs(turned.determinant) > 1e-6 else { return .zero }
            let off = turned.inverse * (at - middle)
            return off.x * right + off.y * up
        }
    }

    /// The cells either way summed about each, so that no single one is a knot.
    static let columns = 3
    static let rows = 2
    /// How far off the flock's middle a knot is, at least, in frame heights' halves; how much
    /// denser than the place across from it, as a share of its own density; and how dense against
    /// the frame's densest.
    static let off: Float = 0.2
    static let uneven: Float = 0.35
    static let dense: Float = 0.3
    /// How much more a place near the last knot counts, so the pick doesn't hop between two alike.
    static let keeps: Float = 0.5
    static let near: Float = 0.35

    /// The middle of where most of what the `cells` counted hold is, off the flock's own, `across`
    /// a row, as `view` saw them; nil for an empty frame. A cell counts by the square of what it
    /// holds, so the dense body is found and not the dust round it.
    package static func mass(_ cells: [Float], across: Int, view: View) -> SIMD3<Float>? {
        dense(cells, across: across).map { view.place(at: $0) }
    }

    /// Where that is on the frame, -1 to 1 right and up.
    package static func dense(_ cells: [Float], across: Int) -> SIMD2<Float>? {
        let size = SIMD2(Float(across), Float(cells.count / across))
        var (sum, middle) = (Float(0), SIMD2<Float>.zero)
        for index in cells.indices {
            let weight = cells[index] * cells[index]
            sum += weight
            middle += weight * (SIMD2(Float(index % across), Float(index / across)) + 0.5) / size
        }
        return sum > 0 ? 2 * middle / sum - 1 : nil
    }

    /// The knot of the `cells` counted, rows from the bottom, `across` a row, as `view` saw them;
    /// `last` the knot before. Nil with none.
    package static func find(
        _ cells: [Float], across: Int, view: View, last: SIMD3<Float>?
    ) -> SIMD3<Float>? {
        let down = cells.count / across
        var summed = [Float](repeating: 0, count: cells.count)
        for row in 0..<down {
            for column in 0..<across {
                var sum: Float = 0
                for y in max(row - rows, 0)...min(row + rows, down - 1) {
                    for x in max(column - columns, 0)...min(column + columns, across - 1) {
                        sum += cells[y * across + x]
                    }
                }
                summed[row * across + column] = sum
            }
        }
        guard let most = summed.max(), most > 0 else { return nil }
        let size = SIMD2(Float(across), Float(down))
        let middle = view.middle
        let aspect = Float(across) / Float(down)
        let kept = last.map { place -> SIMD2<Float> in
            let clip = view.projection * SIMD4(place, 1)
            return SIMD2(clip.x, clip.y) / max(clip.w, 1e-3)
        }
        var best: (score: Float, at: SIMD2<Float>)?
        for index in summed.indices where summed[index] >= dense * most {
            let at =
                (SIMD2(Float(index % across), Float(index / across)) + 0.5) / size * 2 - 1
            let from = (at - middle) * SIMD2(aspect, 1)
            guard simd_length(from) >= off else { continue }
            let other = (2 * middle - at + 1) / 2 * size
            let inside = other.x >= 0 && other.y >= 0 && other.x < size.x && other.y < size.y
            let facing = inside ? summed[Int(other.y) * across + Int(other.x)] : 0
            let share = (summed[index] - facing) / summed[index]
            guard share >= uneven else { continue }
            var score = summed[index] * share
            if let kept {
                let gone = simd_length((at - kept) * SIMD2(aspect, 1)) / near
                score *= 1 + keeps * max(1 - gone, 0)
            }
            if score > best?.score ?? 0 { best = (score, at) }
        }
        return best.map { view.place(at: $0.at) }
    }
}
