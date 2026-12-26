import Analysis
import Foundation

/// The lines a voice sings (ADR 0599). The owner: "voice and vocals
/// aren't really represented very well yet". Where the map has a voice layer it gives each stretch
/// sung to a tenth of a second, gaps of half a second included, which `LayerEvents` joins over 6 s for
/// the figure; inside one the voice's own band falling away is a rest too, which a band under the
/// voice hides. With no layer the live detector's hold says someone sings. A voice that only speaks
/// is `SpokenWord`'s, by as much as it speaks alone. Values in, values out.
struct SungPhrase: Equatable, Sendable {
    /// The voice's strength in the map over which it counts, and the seconds that is eased over.
    static let counts: ClosedRange<Float> = 0.05...0.4
    static let strengthSeconds = (up: Float(0.3), down: Float(1.5))
    /// How far under its loudest lately the voice's band is a rest, how long it must be, and the
    /// seconds that loudest falls over.
    static let restShare: Float = 0.2
    static let restSeconds: Float = 0.15
    static let loudestSeconds: Float = 6

    /// How far a voice leads now, 0 to 1, whether it sounds or rests between two lines.
    private(set) var strength: Float = 0
    /// Whether a line sounds now.
    private(set) var isSinging = false
    private(set) var loudest: Float = 0
    private var rested: Float = 0

    /// Steps `dt` at the map's position `at`, nil with none, where its voice layer is `layer`; with
    /// no layer the voice's figure being `isOn` says someone sings. `band` is the level of the
    /// voice's band as heard.
    mutating func step(
        _ layer: SoundLayers.Layer?, at: Double?, isOn: Bool, band: Float, dt: Float
    ) {
        loudest = max(band, loudest * exp(-dt / Self.loudestSeconds))
        rested = band < Self.restShare * loudest ? rested + dt : 0
        let inLine: Bool
        let heard: Float
        if let at, let layer {
            inLine = layer.isPresent(at: at)
            // The second a line starts in is mostly the gap before it, so the next speaks for it.
            let strongest = max(layer.strength(at: at), layer.strength(at: at + 1))
            heard = isOn ? TrackCharacter.smooth(strongest, Self.counts) : 0
        } else {
            (inLine, heard) = (isOn, isOn ? 1 : 0)
        }
        isSinging = inLine && rested < Self.restSeconds
        // Held over a gap, whose seconds of the layer are weak.
        if inLine || !isOn {
            strength +=
                (heard - strength)
                * SongCues.share(
                    dt, heard > strength ? Self.strengthSeconds.up : Self.strengthSeconds.down)
            if heard == 0, strength < 1e-3 { strength = 0 }
        }
    }
}
