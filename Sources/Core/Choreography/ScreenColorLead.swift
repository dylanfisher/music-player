import simd

/// The color on screen some seconds from now, for lights that take about as long to show one.
/// Only a new scheme coming in is known ahead: the color is turned as far as the scheme's color
/// nearest it will turn, so what the picture shows still decides it.
extension ColorSchemeShow {
    /// `color`, on screen now in linear Display P3, as it will be in `seconds`, where the scheme
    /// has `share` of the picture's colors.
    package func leading(_ color: SIMD3<Float>, by seconds: Float, share: Float) -> SIMD3<Float> {
        let (now, then) = (colors, colors(in: seconds))
        guard share > 0, now != then, color.max() > 0 else { return color }
        let seen = Self.fullLab(color)
        let parts: [KeyPath<ColorScheme.Colors, SIMD3<Float>>] = [
            \.dominant, \.support, \.accent, \.deep, \.way, \.lit,
        ]
        let near = parts.min {
            simd_distance(Self.fullLab(now[keyPath: $0]), seen)
                < simd_distance(Self.fullLab(now[keyPath: $1]), seen)
        }!
        let (from, to) = (Self.fullLab(now[keyPath: near]), Self.fullLab(then[keyPath: near]))
        // A paler picture than its scheme turns by less.
        let vivid = min(Self.chroma(seen) / max(Self.chroma(from), 1e-3), 1)
        let led = ColorScheme.linear(seen + (to - from) * share * vivid)
        return led.max() > 0 ? led / led.max() : color
    }

    /// `color` at full light, in OKLab.
    private static func fullLab(_ color: SIMD3<Float>) -> SIMD3<Float> {
        ColorScheme.lab(color / max(color.max(), 1e-4))
    }

    private static func chroma(_ lab: SIMD3<Float>) -> Float { simd_length(SIMD2(lab.y, lab.z)) }
}
