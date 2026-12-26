import simd

/// Where the figure the flock makes while someone speaks (ADR 0598) is, as the last count saw it. The
/// spoken body is drawn round the flock's middle, but a look's own flow carries particles past its
/// top, a helix's most of all, so the figure stands higher than the body it is drawn to, and a camera
/// that looked at the flock's middle cut it off.
package enum CameraFigure {
    /// The share of the particles left out past each end of it, which are strays and dust.
    static let past: Float = 0.025

    /// The middle, off the flock's own, of what the `cells` counted hold, rows from the bottom,
    /// `across` a row, as `view` saw them; nil for an empty frame. It is halfway between the ends, not
    /// where most of it is. What is off the frame isn't counted, and comes in as the camera turns.
    package static func middle(
        _ cells: [Float], across: Int, view: CameraKnot.View
    ) -> SIMD3<Float>? {
        let down = cells.count / across
        var (columns, rows) = (
            [Float](repeating: 0, count: across), [Float](repeating: 0, count: down)
        )
        for index in cells.indices {
            columns[index % across] += cells[index]
            rows[index / across] += cells[index]
        }
        guard let x = halfway(columns), let y = halfway(rows) else { return nil }
        return view.place(at: SIMD2(x, y))
    }

    /// Halfway between where `bins` along one side of the frame start and end, -1 to 1.
    private static func halfway(_ bins: [Float]) -> Float? {
        let total = bins.reduce(0, +)
        guard total > 0 else { return nil }
        func reached(_ wanted: Float) -> Float {
            var below: Float = 0
            for (index, bin) in bins.enumerated() {
                if bin > 0, below + bin >= wanted {
                    return (Float(index) + (wanted - below) / bin) / Float(bins.count) * 2 - 1
                }
                below += bin
            }
            return 1
        }
        return (reached(past * total) + reached((1 - past) * total)) / 2
    }
}

/// How the camera takes the figure in: it looks at its middle as far as someone speaks. Slower than a
/// phrase, so it is one move and no word moves it.
struct FigureView {
    static let seconds: Float = 3.6

    /// The point looked at, off the flock's middle.
    var point: SIMD3<Float> { SIMD3(x.value, y.value, z.value) }
    private var (x, y, z) = (Glide(), Glide(), Glide())

    mutating func step(_ inputs: CameraRig.Inputs) {
        let talk = inputs.talk * (1 - min(inputs.wide, 1))
        guard talk > 0 || point != .zero else { return }
        let aim = talk > 0 ? (inputs.figure ?? .zero) * talk : .zero
        x.step(to: aim.x, over: Self.seconds, dt: inputs.dt)
        y.step(to: aim.y, over: Self.seconds, dt: inputs.dt)
        z.step(to: aim.z, over: Self.seconds, dt: inputs.dt)
        // Home, to the bit, once the talk is over.
        if talk == 0, simd_length(point) < 1e-4 { self = FigureView() }
    }
}
