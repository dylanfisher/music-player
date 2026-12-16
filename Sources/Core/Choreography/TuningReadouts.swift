import Analysis
import Foundation

/// What the tuning panel's top shows about the frames being drawn, and the line Copy Settings
/// ends with, so the agent the owner pastes it to knows what the values were seen at.
package struct TuningReadouts {
    package struct Size: Equatable {
        package var width: Int
        package var height: Int
        package var text: String { "\(width)×\(height)" }

        package init(width: Int, height: Int) {
            self.width = width
            self.height = height
        }
    }

    package var frames: FrameStats.Summary?
    /// The screen's frame interval.
    package var nominalSeconds: Double
    package var gpuSeconds: Double?
    package var particles: Int
    /// Why fewer particles are drawn than were chosen (`VisualizerModel.particleNote`).
    package var particleNote: String? = nil
    package var sceneSize: Size?
    package var drawableSize: Size?
    package var headroom: Double
    package var timestep: TimestepMode
    package var stepSeconds: Double
    package var features: LiveFeatures
    /// The share of the sphere's cells holding particles (ADR 0246), nil before the first
    /// count.
    package var occupancy: Double?
    /// The frame's focus figure at the last count (99u2), nil before the first.
    package var focus: FocusFigure?
    /// The director's readout (ADR 0246) as its lines, nil with it off.
    package var director: [String]?
    /// What drives the director's count and phrases, nil with it off.
    package var beatSource: BeatSource?
    /// The look on screen and the change that brought it, nil with the director off.
    package var look: LookStatus?
    /// Who leads each channel and the track's cast (99u2), nil with the director off.
    package var leads: LeadVoice?
    package var cast: TrackCast?
    /// How far the analysis of the track playing has come.
    package var analysis: AnalysisStatus?
    /// How long the map of the track playing took, as far as it has come (ADR 0418).
    package var analysisTimings: SongMapTimings?
    package var gpuName: String
    package var system: String

    package init(
        frames: FrameStats.Summary? = nil, nominalSeconds: Double, gpuSeconds: Double? = nil,
        particles: Int, particleNote: String? = nil, sceneSize: Size? = nil,
        drawableSize: Size? = nil, headroom: Double, timestep: TimestepMode, stepSeconds: Double,
        features: LiveFeatures, occupancy: Double? = nil, focus: FocusFigure? = nil,
        director: [String]? = nil,
        beatSource: BeatSource? = nil, look: LookStatus? = nil, leads: LeadVoice? = nil,
        cast: TrackCast? = nil, analysis: AnalysisStatus? = nil,
        analysisTimings: SongMapTimings? = nil, gpuName: String, system: String
    ) {
        self.frames = frames
        self.nominalSeconds = nominalSeconds
        self.gpuSeconds = gpuSeconds
        self.particles = particles
        self.particleNote = particleNote
        self.sceneSize = sceneSize
        self.drawableSize = drawableSize
        self.headroom = headroom
        self.timestep = timestep
        self.stepSeconds = stepSeconds
        self.features = features
        self.occupancy = occupancy
        self.focus = focus
        self.director = director
        self.beatSource = beatSource
        self.look = look
        self.leads = leads
        self.cast = cast
        self.analysis = analysis
        self.analysisTimings = analysisTimings
        self.gpuName = gpuName
        self.system = system
    }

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

    /// "  focus gini 0.52 dark 0.30 compact 0.41", or nothing before the first count.
    private var focused: String { focus.map { "  focus " + $0.text } ?? "" }

    private var fps: String {
        guard let frames, frames.averageSeconds > 0 else { return "– fps" }
        return String(format: "%.1f fps", 1 / frames.averageSeconds)
    }

    /// The panel's readout lines.
    package var lines: [String] {
        [
            "\(fps)  avg \(Self.ms(frames?.averageSeconds))  worst \(Self.ms(frames?.worstSeconds))"
                + "  spread \(Self.ms(frames?.spreadSeconds))",
            "GPU \(Self.ms(gpuSeconds))  \(particlesText)  step \(timestep.rawValue)"
                + " \(Self.ms(stepSeconds)) of \(Self.ms(nominalSeconds))",
            "scene \(sceneSize?.text ?? "–")  drawable \(drawableSize?.text ?? "–")  headroom "
                + String(format: "%.2f", headroom),
            (features.isTapped ? "audio tapped" : "nothing tapped") + "  occupancy \(occupied)"
                + focused,
        ]
            + (director.map { ["director " + $0[0]] + $0.dropFirst().map { "  " + $0 } } ?? [
                "director off"
            ]) + (beatSource.map { ["  " + $0.text] } ?? [])
            + (look?.lines.map { "  " + $0 } ?? []) + (leads.map { ["  " + $0.line] } ?? [])
            + (cast.map { ["  " + $0.line] } ?? []) + (analysis.map { [$0.text] } ?? [])
            + (analysisTimings.map { ["  " + $0.line] } ?? [])
    }

    /// The readouts as one comment line of the settings text.
    package var summary: String {
        "# \(fps), worst \(Self.ms(frames?.worstSeconds)), spread \(Self.ms(frames?.spreadSeconds)),"
            + " GPU \(Self.ms(gpuSeconds)), \(particlesText),"
            + " scene \(sceneSize?.text ?? "–"), drawable \(drawableSize?.text ?? "–"),"
            + " headroom \(String(format: "%.2f", headroom)), timestep \(timestep.rawValue),"
            + " occupancy \(occupied)," + (focus.map { " focus \($0.text)," } ?? "")
            + " director \(director?.joined(separator: "  ") ?? "off"),"
            + (beatSource.map { " \($0.text)," } ?? "")
            + (look.map {
                " "
                    + $0.lines.map { $0.trimmingCharacters(in: .whitespaces) }
                    .joined(separator: ", ") + ","
            } ?? "")
            + (leads.map { " \($0.line)," } ?? "") + (cast.map { " \($0.line)," } ?? "")
            + (analysis.map { " \($0.text)," } ?? "")
            + (analysisTimings.map { " \($0.line)," } ?? "")
            + " \(gpuName), \(system)"
    }
}
