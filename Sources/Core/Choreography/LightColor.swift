import simd

/// A color for a room's lights: its CIE xy chromaticity, with no brightness, which stays the
/// room's own.
public struct LightColor: Equatable, Encodable, Sendable {
    public let x: Float
    public let y: Float

    /// Linear Display P3 to CIE XYZ.
    private static let xyz = simd_float3x3(rows: [
        SIMD3(0.4865709, 0.2656677, 0.1982173),
        SIMD3(0.2289746, 0.6917385, 0.0792869),
        SIMD3(0, 0.0451134, 1.0439444),
    ])

    /// The chromaticity of `color`, in linear Display P3; nil for black, which has none.
    package init?(_ color: SIMD3<Float>) {
        let sums = Self.xyz * color
        let sum = sums.sum()
        guard sum > 1e-4 else { return nil }
        (x, y) = (sums.x / sum, sums.y / sum)
    }

    /// How far apart two colors look, in CIE u′v′, where a step is about as visible in any hue.
    func distance(to other: LightColor) -> Float { simd_distance(even, other.even) }

    private var even: SIMD2<Float> { SIMD2(4 * x, 9 * y) / (12 * y - 2 * x + 3) }
}
