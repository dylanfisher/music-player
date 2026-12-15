import simd

/// How a figure sits in the frame, as the viewer sees it (rule 16, ADR 0331): a ball of the
/// figure's reach about where it stands, projected through the frame's own matrix, the aim's
/// shift included. A figure framed from outside and held whole is inside the frame, spans a
/// good part of its height and needn't sit at its center.
package struct FigureInFrame: Equatable {
    /// The share of the figure's outline inside the frame, 0 to 1; 0 behind the camera.
    package var inside: Float
    /// How much of the frame's height the outline spans where it is in front of the camera,
    /// past 1 when it is taller than the frame.
    package var span: Float
    /// How far the figure's middle sits from the frame's, in frame halves; nil behind the
    /// camera.
    package var offset: Float?

    /// The points on the outline each reading projects: a sphere evenly covered.
    static let points: [SIMD3<Float>] = {
        let count = 256
        let golden = Float.pi * (3 - Float(5).squareRoot())
        return (0..<count).map { i in
            let z = 1 - 2 * (Float(i) + 0.5) / Float(count)
            let r = max(1 - z * z, 0).squareRoot()
            let angle = golden * Float(i)
            return SIMD3(r * cos(angle), r * sin(angle), z)
        }
    }()

    /// The figure of `radius` standing at `center`, in world units, seen through
    /// `viewProjection`.
    package init(center: SIMD3<Float>, radius: Float, viewProjection: simd_float4x4) {
        func clip(_ p: SIMD3<Float>) -> SIMD4<Float> { viewProjection * SIMD4(p, 1) }
        var inFront = 0
        var inFrame = 0
        var low = Float.infinity
        var high = -Float.infinity
        for point in Self.points {
            let c = clip(center + radius * point)
            guard c.w > 1e-6 else { continue }
            inFront += 1
            let y = c.y / c.w
            low = min(low, y)
            high = max(high, y)
            if abs(c.x / c.w) <= 1, abs(y) <= 1 { inFrame += 1 }
        }
        inside = Float(inFrame) / Float(Self.points.count)
        span = inFront > 0 ? (high - low) / 2 : 0
        let middle = clip(center)
        offset = middle.w > 1e-6 ? simd_length(SIMD2(middle.x, middle.y) / middle.w) : nil
    }

    /// A reading of these values, as a median gives it.
    init(inside: Float, span: Float, offset: Float?) {
        self.inside = inside
        self.span = span
        self.offset = offset
    }

    /// The readings' median, each value's own (ADR 0381): the share inside and the span over
    /// every reading, a figure behind the camera counting as out of the frame; the offset over
    /// the readings in front, nil when none was. Nil for no readings.
    package static func median(of readings: [FigureInFrame]) -> FigureInFrame? {
        guard !readings.isEmpty else { return nil }
        func middle(_ values: [Float]) -> Float? {
            values.isEmpty ? nil : values.sorted()[values.count / 2]
        }
        return FigureInFrame(
            inside: middle(readings.map(\.inside))!, span: middle(readings.map(\.span))!,
            offset: middle(readings.compactMap(\.offset)))
    }
}
