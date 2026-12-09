import Analysis
import Foundation

/// What the tuning panel's top shows about the frames being drawn, and the line Copy Settings
/// ends with, so the agent the owner pastes it to knows what the values were seen at.
struct TuningReadouts {
    struct Size: Equatable {
        var width: Int
        var height: Int
        var text: String { "\(width)×\(height)" }
    }

    var frames: FrameStats.Summary?
    /// The screen's frame interval.
    var nominalSeconds: Double
    var gpuSeconds: Double?
    var particles: Int
    /// Why fewer particles are drawn than were chosen (`VisualizerModel.particleNote`).
    var particleNote: String? = nil
    var sceneSize: Size?
    var drawableSize: Size?
    var headroom: Double
    var timestep: TimestepMode
    var stepSeconds: Double
    var features: LiveFeatures
    /// The share of the sphere's cells holding particles (ADR 0246), nil before the first
    /// count.
    var occupancy: Double?
    /// The director's readout (ADR 0246) as its lines, nil with it off.
    var director: [String]?
    var gpuName: String
    var system: String

    /// "1,250,000 particles", with why when it isn't the count chosen.
    static func particlesText(_ particles: Int, note: String?) -> String {
        "\(particles.formatted()) particles" + (note.map { " (\($0))" } ?? "")
    }

    private var particlesText: String { Self.particlesText(particles, note: particleNote) }

    private static func ms(_ seconds: Double?) -> String {
        seconds.map { String(format: "%.2f ms", $0 * 1000) } ?? "– ms"
    }

    private var occupied: String {
        occupancy.map { String(format: "%.0f%%", $0 * 100) } ?? "–"
    }

    private var fps: String {
        guard let frames, frames.averageSeconds > 0 else { return "– fps" }
        return String(format: "%.1f fps", 1 / frames.averageSeconds)
    }

    /// The panel's readout lines.
    var lines: [String] {
        [
            "\(fps)  avg \(Self.ms(frames?.averageSeconds))  worst \(Self.ms(frames?.worstSeconds))"
                + "  spread \(Self.ms(frames?.spreadSeconds))",
            "GPU \(Self.ms(gpuSeconds))  \(particlesText)  step \(timestep.rawValue)"
                + " \(Self.ms(stepSeconds)) of \(Self.ms(nominalSeconds))",
            "scene \(sceneSize?.text ?? "–")  drawable \(drawableSize?.text ?? "–")  headroom "
                + String(format: "%.2f", headroom),
            (features.isTapped ? "audio tapped" : "nothing tapped") + "  occupancy \(occupied)",
        ]
            + (director.map { ["director " + $0[0]] + $0.dropFirst().map { "  " + $0 } } ?? [
                "director off"
            ])
    }

    /// The readouts as one comment line of the settings text.
    var summary: String {
        "# \(fps), worst \(Self.ms(frames?.worstSeconds)), spread \(Self.ms(frames?.spreadSeconds)),"
            + " GPU \(Self.ms(gpuSeconds)), \(particlesText),"
            + " scene \(sceneSize?.text ?? "–"), drawable \(drawableSize?.text ?? "–"),"
            + " headroom \(String(format: "%.2f", headroom)), timestep \(timestep.rawValue),"
            + " occupancy \(occupied), director \(director?.joined(separator: "  ") ?? "off"),"
            + " \(gpuName), \(system)"
    }
}
