import Foundation

/// What a roll of the audition may set a gene to (ADR 0447): a number in a band of the panel's
/// range, narrower where the whole range holds values no look is made of, or one of a choice's
/// options, by its index, or a whole count.
enum LookGene: Equatable, Sendable {
    case number(ClosedRange<Double>)
    case options([Double])

    /// Whether `value` is one a roll may give.
    func holds(_ value: Double) -> Bool {
        switch self {
        case .number(let range): range.contains(value)
        case .options(let values): values.contains(value)
        }
    }
}

extension Tune {
    /// What a roll may move, nil for a value no roll moves (ADR 0447): the look's six axes and
    /// the values that give a look its character. Not the diagnostics, the tone curve, the
    /// camera's ceilings, the director's own levers, or a value a driver leads: the hue and its
    /// drivers, the formation's pull, the orbs' radius at rest and their paths (rule 13). Item
    /// 25's genome reads the same set.
    var gene: LookGene? {
        switch self {
        case .formation: Self.options(Self.rolledFormations)
        // The melody palette comes only with the melody.
        case .palette: Self.options(Palette.picks.filter { $0 != .melody })
        case .brightnessLaw: Self.options(BrightnessLaw.picks)
        case .cameraMove: Self.options(CameraMove.picks)
        case .orbArrangement: Self.options(OrbArrangement.picks)
        case .orbCount: .options((Orbs.fewest...Orbs.most).map(Double.init))
        // The free looks' conditions.
        case .alignment: .number(0...0.6)
        case .cohesion: .number(0...0.6)
        case .separation: .number(0.8...2.4)
        case .crowdDensity: .number(3...12)
        case .flowStrength: .number(0.6...2.4)
        case .flowSpeed: .number(0.2...1)
        case .flowScale: .number(0.6...2.6)
        case .speedSpread: .number(0.2...1.2)
        case .swarmJitter: .number(0...1.2)
        case .slimeTrails: .number(0...0.8)
        case .cellEscape: .number(0...0.8)
        case .cellBranch: .number(0...1)
        case .selfStir: .number(0...0.12)
        // The forms.
        case .shapeShare: .number(0.25...0.85)
        case .formAndField, .edgeBand, .edgeSwing, .latticeBend, .calmStructure, .coilFamily,
            .shapeProportions:
            .number(0...1)
        case .formationLight: .number(0.3...1)
        case .filaments, .focalShell, .fineStructure: .number(0...1)
        // The particles and their trails.
        case .spriteWidth: .number(1.5...3.5)
        case .streakFrames: .number(1...4)
        case .whiteHot: .number(0.6...0.98)
        case .heat: .number(0...0.4)
        case .trailSeconds: .number(0.2...1)
        case .slowTrails: .number(0...0.8)
        case .slowTrailSeconds: .number(1...8)
        case .tracerLength: .number(0.5...3)
        case .tracers: .number(0...0.3)
        case .darkTrails: .number(0...0.6)
        // The color that isn't the hue.
        case .saturation: .number(0.5...1)
        case .heatColor, .trailCooling: .number(0...1)
        case .depthHue, .densityRamp: .number(0...0.6)
        // The scheme, from the first number that isn't the track's own.
        case .schemeDraw: .number(0.01...1)
        case .schemeHue: .number(0...1)
        // The mingle.
        case .mingleBars: .number(2...16)
        case .mingleChurn: .number(0.5...8)
        case .mingleLoose: .number(0...0.8)
        case .mingleEdge: .number(0.04...0.3)
        // The strands' length and the rings' spread, each under its drivers' multipliers.
        case .strandLength, .ringSpread: .number(0.2...0.9)
        default: nil
        }
    }

    /// Every gene, in the registry's order but for the genes added after seeded tests pinned
    /// the rolls, which come last so the draws before them keep their order.
    package static let genes =
        allCases.filter { $0.gene != nil && !addedLast.contains($0) }
        + addedLast

    private static let addedLast: [Tune] = [.strandLength, .ringSpread, .schemeDraw, .schemeHue]

    /// The genes the evolving style and the kept looks move: every number but the scheme, which is
    /// the track's own and changes only by hand.
    static let styleGenes = genes.filter {
        !lookAxes.contains($0) && $0 != .schemeDraw && $0 != .schemeHue
    }

    /// The genes that are the look's axes, which the director's hold of the panel's fixed look
    /// eases (`Director.holdFixedLook`); the audition eases the rest itself.
    static let lookAxes: [Tune] = [
        .formation, .palette, .brightnessLaw, .cameraMove, .orbArrangement, .orbCount,
    ]

    /// The formations a roll gives: the director's picks but the takeover, an event, and those
    /// waiting for the owner or the organic pass.
    private static var rolledFormations: [Formation] {
        let waiting = Formation.awaitingOwner.union(Formation.awaitingOrganicPass)
        return Formation.picks.filter { $0 != .takeover && !waiting.contains($0) }
    }

    private static func options<Choice: TuneChoice>(_ choices: [Choice]) -> LookGene {
        .options(choices.map { Double(Choice.allCases.firstIndex(of: $0)!) })
    }
}

/// A value for every gene (ADR 0447): a look as the audition rolls, keeps and reads it back.
package struct LookGenes: Equatable, Sendable {
    package private(set) var values: [Tune: Double]

    /// What a keep needs that its source lacks, named.
    package struct Missing: Error, CustomStringConvertible, Equatable {
        package var genes: [String]
        package var description: String { "no value for " + genes.joined(separator: ", ") }
    }

    init(values: [Tune: Double]) {
        precondition(Set(values.keys) == Set(Tune.genes), "a look needs every gene")
        self.values = values
    }

    package subscript(tune: Tune) -> Double { values[tune]! }

    /// The look on screen: `base`'s numbers, `look`'s axes, the director's pick,
    /// and the track's `scheme`, nil to leave it to the track.
    package static func of(
        _ base: TuningValues, look: Look, scheme: ColorScheme? = nil
    ) -> LookGenes {
        var values: [Tune: Double] = [:]
        for tune in Tune.genes { values[tune] = base[tune] }
        values[.formation] = index(of: look.formation)
        values[.palette] = index(of: look.palette)
        values[.brightnessLaw] = index(of: look.law)
        values[.cameraMove] = index(of: look.camera)
        values[.orbArrangement] = index(of: look.arrangement)
        values[.orbCount] = Double(look.orbs)
        if let scheme {
            values[.schemeDraw] = TuningValues.snapped(Double(scheme.draw), for: .schemeDraw)
            values[.schemeHue] = TuningValues.snapped(Double(scheme.home), for: .schemeHue)
        }
        return LookGenes(values: values)
    }

    /// `base` with these genes, the director's pick of the orbs' count off so the axes all
    /// hold.
    package func applied(to base: TuningValues) -> TuningValues {
        var values = base
        for (tune, value) in self.values { values[tune] = value }
        values[.directorOrbs] = 0
        return values
    }

    /// The look's six axes these genes give.
    package var look: Look { LookFrame.fixedLook(applied(to: TuningValues())) }

    /// The genes `share` of the way from `a`'s to `b`'s (ADR 0448): each number at that share
    /// between the two, `a`'s exactly at 0 and `b`'s at 1; each axis, which doesn't mix by
    /// number, the nearer one's, `a`'s under half.
    static func between(_ a: LookGenes, _ b: LookGenes, share: Double) -> LookGenes {
        // From `a`, which has every gene: each frame makes one, and `init` checks them all.
        var mixed = a
        for tune in Tune.genes {
            mixed.values[tune] =
                Tune.lookAxes.contains(tune)
                ? (share < 0.5 ? a[tune] : b[tune]) : a[tune] * (1 - share) + b[tune] * share
        }
        return mixed
    }

    /// Each gene's value as the tuning text writes it, by its identifier.
    package var text: [String: String] {
        Dictionary(
            uniqueKeysWithValues: values.map { ($0.rawValue, TuningValues.text($1, of: $0)) })
    }

    /// An entry of a keep's text that names no gene.
    struct Unknown: Error, CustomStringConvertible, Equatable {
        var names: [String]
        var description: String { "not a gene: " + names.joined(separator: ", ") }
    }

    /// The genes `text` holds, as `text` writes them. A gene it lacks reads at its panel
    /// default: the look was made before the gene existed, when that value was the default,
    /// so it is what was on screen. Throws on a name that isn't a gene, or a value the panel
    /// doesn't take.
    init(text: [String: String]) throws {
        let unknown = text.keys.filter { Tune(rawValue: $0)?.gene == nil }.sorted()
        guard unknown.isEmpty else { throw Unknown(names: unknown) }
        var values: [Tune: Double] = [:]
        for tune in Tune.genes {
            values[tune] =
                try text[tune.rawValue].map { try TuningValues.value($0, of: tune).get() }
                ?? tune.defaultValue
        }
        self.init(values: values)
    }

    /// `self` with `tune` at `value`, as the panel holds it.
    func with(_ tune: Tune, _ value: Double) -> LookGenes {
        var next = self
        next.values[tune] = TuningValues.snapped(value, for: tune)
        return next
    }

    private static func index<Choice: TuneChoice>(of choice: Choice) -> Double {
        Double(Choice.allCases.firstIndex(of: choice)!)
    }
}
