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
    init?(_ color: SIMD3<Float>) {
        let sums = Self.xyz * color
        let sum = sums.sum()
        guard sum > 1e-4 else { return nil }
        (x, y) = (sums.x / sum, sums.y / sum)
    }
}

extension ColorScheme.Colors {
    /// The colors for a room's lights, the first for the first light: the dominant, the support
    /// and the accent.
    package var lights: [LightColor] { [dominant, support, accent].compactMap(LightColor.init) }
}
