/// Bare scenes for seeing what one parameter does: the director off, no audio, the orbs'
/// forces off and the camera still, so nothing moves the flock but the forces the scene
/// names, and each particle's hue is its heading, so particles that travel together share a
/// colour. The tuning panel's Actions load one over the defaults, keeping the structural
/// values but the audio; Reset All Values leaves it.
package enum TestScene: String, CaseIterable {
    /// The flock's own spacing alone: no alignment, noise or current.
    case bare
    /// The bare field with alignment against noise, where streams form.
    case flock
    /// The bare field stirred by the flow's current alone.
    case flow

    package var title: String {
        switch self {
        case .bare: "Test Scene: Bare Field"
        case .flock: "Test Scene: Flock and Noise"
        case .flow: "Test Scene: Flow Alone"
        }
    }

    /// What every scene sets, as the settings' text writes it.
    private static let ground: [Tune: String] = [
        .director: "off", .audio: AudioMode.none.rawValue, .orbForces: "off", .cameraOrbit: "off",
        .formation: Formation.ribbons.rawValue, .palette: Palette.heading.rawValue,
        .cameraMove: CameraMove.orbit.rawValue, .alignment: "0", .flowStrength: "0",
        .swarmJitter: "0", .slimeTrails: "0", .cellEscape: "0", .speciesLife: "0",
        .planetGravity: "0", .excitationWaves: "0", .kickRipples: "0", .chainLightning: "0",
    ]

    var settings: [Tune: String] {
        var settings = Self.ground
        switch self {
        case .bare: break
        case .flock:
            // Measured at 32,768 particles: the flock's cells half agree here, and less
            // noise or more alignment orders them. At the panel's default alignment no
            // noise is low enough to.
            settings[.alignment] = "30"
            settings[.swarmJitter] = "0.5"
        case .flow: settings[.flowStrength] = nil
        }
        return settings
    }

    /// The scene's values over the defaults, with `current`'s structural values.
    package func values(keeping current: TuningValues) -> TuningValues {
        var values = current.asDefaultsKeepingStructure
        for (tune, text) in settings {
            switch TuningValues.value(text, of: tune) {
            case .success(let value): values[tune] = value
            case .failure(let problem): preconditionFailure("\(title): \(problem)")
            }
        }
        return values
    }
}
