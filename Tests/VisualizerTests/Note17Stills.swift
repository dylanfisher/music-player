import CoreGraphics
import Foundation
import ImageIO
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Stills of a formation pinned on corpus tracks, for the shape slices of the owner's
/// seventeenth note (ADR 0287), opt-in:
/// `VISUALIZER_NOTE17_STILLS=<folder> ./scripts/test --filter Note17Stills`. The director on
/// with the formation fixed from the first frame, as `FountainStills` draws it, but hearing a
/// corpus track's cached features and map, with the track's own seed. Each shot writes its
/// frames full size at 1920 by 1080. `VISUALIZER_NOTE17_SHOTS` narrows the shots (their names,
/// comma-separated), `VISUALIZER_NOTE17_PARTICLES` sets the count (2 million by default) and
/// `VISUALIZER_NOTE17_VIEW` holds every showing's view (`ShapeOrganic.View`'s case name), but
/// a shot's own. The terrain-bend shots pin the terrain's bend (ADR 0289) at 0, a third, two
/// thirds and nearly all of its range, from outside, and the last from inside.
/// `VISUALIZER_NOTE17_TUNE` (comma-separated `name=value`, `Tune`'s raw names) sets panel values
/// before the first frame, so a value at 0 gives a slice's before;
/// `VISUALIZER_NOTE17_UNTREATED` turns the organic treatment off, its prominence 0, which gives
/// a shape's old picture (ADR 0350).
/// `VISUALIZER_NOTE17_STRUCTURES` (comma-separated, 0 to 1, or `drawn`) renders each shot once
/// at each structure held for every showing of a lattice or columns (ADR 0291), and
/// `sheet-<track>.png` puts those shots' frames together for each track. With
/// `VISUALIZER_NOTE17_BEFORE` naming earlier runs' folders (comma-separated), `sheet.png` puts
/// each of their frames, labelled by folder, beside this run's. `stats.tsv` gets a line a frame: its fog figure, its white, luma
/// white, lit and washed-out shares as `FrameGrid` counts them, and the light ceiling's
/// exposure. `figure.tsv` gets the figure in the frame (`FigureInFrame`): the share of its
/// outline inside, the frame's height it spans and its middle's distance from the frame's,
/// and for a knot or a strip what the frame shows of its drawn figure (`framed`).
/// `VISUALIZER_NOTE17_EDGE_BAND` holds Edge Band at a value, 0 for the bound's hard wall.
/// `VISUALIZER_NOTE17_TRACE` prints, as `TRACE` every half second, the director's moves and the
/// treatment's values; as `LIGHT` every second, what the particles' light is made of; and as
/// `NEAR` every second, the shares of the flock near a rebuilt field form's guide (ADR 0359).
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_NOTE17_STILLS"] != nil),
    .serialized, .largeStack)
struct Note17Stills {
    static let environment = ProcessInfo.processInfo.environment
    static let fps = 60.0
    /// A calm track and a hard one from the note's lists.
    static let calm = "02-vapourspace-breathe"
    static let hard = "06-caspa-louder"
    /// The director hears 02 as not calm; 03 is calm (ADR 0291).
    static let ambient = "03-tma3-incandescent"
    /// A second hard track, for the older formations' light.
    static let harder = "25-kaito-release-your-body"

    /// A formation on a track and the seconds its frames are taken at.
    struct Shot {
        var name: String
        var formation: Formation
        var track: String
        var seconds: [Double]
        /// A terrain's bend every showing takes (ADR 0289) and a view it holds, if any.
        var pin: TerrainBend.Draw?
        var view: ShapeOrganic.View?
        /// Whether the build pushes the camera in (ADR 0318).
        var pushes = true
        /// The lead rows left out (ADR 0365), for a strip with a row off.
        var off: Set<CameraCuts.Pattern> = []
    }

    /// The flat plate pinned bent through `bend`, nothing else drawn.
    static func bent(_ bend: Float) -> TerrainBend.Draw {
        var pin = TerrainBend.Draw.flat
        pin.bend = bend
        return pin
    }

    static let shots =
        [
            Shot(name: "jet-calm", formation: .fountain, track: calm, seconds: [12, 40]),
            Shot(name: "jet-hard", formation: .fountain, track: hard, seconds: [12, 30]),
            Shot(name: "terrain-calm", formation: .waveTerrain, track: calm, seconds: [12, 40]),
            Shot(name: "terrain-hard", formation: .waveTerrain, track: hard, seconds: [12, 30]),
            Shot(name: "helix-hard", formation: .helix, track: hard, seconds: [12, 30]),
            // The terrain's pulls beside cymatics and on the landscape (ADR 0293).
            Shot(name: "cymatics-calm", formation: .cymatics, track: calm, seconds: [12, 40]),
            Shot(name: "landscape-calm", formation: .landscape, track: calm, seconds: [12, 40]),
            Shot(name: "landscape-hard", formation: .landscape, track: hard, seconds: [12, 30]),
            // Half a second apart, so the jet's flow can be followed (ADR 0290).
            Shot(name: "jet-hard-run", formation: .fountain, track: hard, seconds: [20, 20.5, 21]),
        ]
        + [Float(0), 0.57, 1.13, 1.65].map { share in
            // The bend's range at one moment, seen from outside (ADR 0289).
            Shot(
                name: String(format: "terrain-bend%03.0f", 100 * share), formation: .waveTerrain,
                track: calm, seconds: [12], pin: bent(share * .pi), view: .oblique)
        } + [
            Shot(
                name: "terrain-tube-inside", formation: .waveTerrain, track: calm, seconds: [12],
                pin: bent(1.65 * .pi), view: .inside)
        ] + structured + older + proportioned + camera + edges + forces + bodies + survey
        + directorEdges

    /// The flock's edge as the director shows it (item 11, ADR 0345), nothing pinned: a hard
    /// track, a medium one and a calm one at two moments each where the bound was in view
    /// from outside and the frame held a ball. Each frame prints what the bound was told.
    static let directorEdges = [
        Shot(name: "director-edge-hard", formation: .director, track: hard, seconds: [20, 30]),
        Shot(name: "director-edge-medium", formation: .director, track: calm, seconds: [100, 120]),
        Shot(
            name: "director-edge-calm", formation: .director, track: ambient, seconds: [100, 110]),
        // The hard-edged disc the owner named, and track 04's sphere and galaxy field forms,
        // which the prevalence run found holding the flock at the grid's guard (ADR 0346).
        Shot(
            name: "disc-24", formation: .director, track: "24-daft-punk-one-more-time",
            seconds: [284, 295]),
        Shot(
            name: "guard-04", formation: .director, track: "04-peakgabber-untitled12",
            seconds: [177, 202, 750]),
    ]

    /// The camera's moments (99v2b, ADR 0316): on the hard track a push across the build, a
    /// snare fill and the drop at 55 s, the helix showing; on the harder one, which cuts, the
    /// build and the cuts from 30 s; on the calm one a drift, the torus showing. Each frame a cut fires prints its time (`CAMERA CUT`).
    static let camera =
        [
            Shot(
                name: "camera-hard", formation: .helix, track: hard,
                seconds: [40, 44, 48, 52, 53, 53.5, 54, 54.5] + (56...66).map(Double.init)),
            Shot(
                name: "camera-cuts", formation: .helix, track: harder,
                seconds: [14, 22, 29, 30.5, 31, 31.5, 32, 32.5, 33, 34, 36, 38, 40]),
            Shot(
                name: "camera-calm", formation: .torus, track: calm,
                seconds: [20, 25, 30, 35, 40, 45, 50, 55, 60]),
        ] + tiers + leadRows

    /// The build and backbeat rows (ADR 0365), each beside a run with the row off: the build
    /// before the harder track's drop at 295.2 s, and the backbeat on Ed Rush's Chubrub from
    /// its first sequence at 19 s, a frame a beat, the helix showing.
    static let leadRows = [false, true].flatMap { off in
        [
            Shot(
                name: off ? "row-build-off" : "row-build", formation: .helix, track: harder,
                seconds: [287.9, 289.9, 291.6, 292.6, 293.1, 293.5, 294, 294.4, 294.9, 295.5],
                off: off ? [.build] : []),
            Shot(
                name: off ? "row-backbeat-off" : "row-backbeat", formation: .helix,
                track: "27-edrush-chubrub",
                seconds: [19.3, 20, 20.7, 21.4, 22, 22.7, 23.4, 24.1, 24.8, 25.5],
                off: off ? [.backbeat] : []),
        ]
    }

    /// The camera's tiers (99v2d, ADR 0317) and its push across a build (ADR 0318): the calm
    /// path on the calm track, a medium track's rotations, and the build before a drop on the
    /// hard track, the torus or the helix showing.
    static let tiers = [
        Shot(
            name: "tier-calm", formation: .torus, track: ambient,
            seconds: stride(from: 30.0, through: 70, by: 5).map { $0 }),
        Shot(
            name: "tier-medium", formation: .torus, track: calm,
            seconds: stride(from: 20.0, through: 60, by: 1).map { $0 }),
        Shot(
            name: "push-build", formation: .helix, track: hard,
            seconds: stride(from: 176.0, through: 196, by: 1).map { $0 }),
        Shot(
            name: "push-off", formation: .helix, track: hard,
            seconds: stride(from: 176.0, through: 196, by: 1).map { $0 }, pushes: false),
    ]

    /// The shapes drawn by their proportions (ADR 0302 to 0304) on each track.
    static let proportioned = [
        ("knot", Formation.torusKnot), ("attractor", .attractor), ("mobius", .mobius),
    ].flatMap { name, formation in
        [("calm", calm), ("hard", hard)].map { label, track in
            Shot(
                name: "\(name)-\(label)", formation: formation, track: track, seconds: [12, 30])
        }
    }

    /// The lattice and the columns on each track (ADR 0291).
    static let structured = [Formation.lattice, .columns].flatMap { formation in
        [("calm", calm, [12.0, 40]), ("hard", hard, [12, 30]), ("ambient", ambient, [12, 40])]
            .map { label, track, seconds in
                Shot(
                    name: "\(formation.rawValue)-\(label)", formation: formation, track: track,
                    seconds: seconds)
            }
    }

    /// The four older formations on two hard tracks, for their light on hard music: each
    /// frame's fog figure and white shares go to `stats.tsv`.
    static let older = [Formation.lattice, .sheets, .rings, .columns].flatMap { formation in
        [("06", hard, [12.0, 30]), ("25", harder, [40.0])].map { label, track, seconds in
            Shot(
                name: "\(formation.rawValue)-\(label)", formation: formation, track: track,
                seconds: seconds)
        }
    }

    /// The flock's bound with no formation, for its edge (ADR 0330).
    static let edges =
        [("calm", calm), ("hard", hard)].map { label, track in
            Shot(name: "edge-\(label)", formation: .ribbons, track: track, seconds: [12, 30])
        } + [
            // The relative swing (ADR 0374) over a stretch of each track, the director's looks:
            // on the hard one its quiet build and the drop at 55 s.
            Shot(
                name: "swing-calm", formation: .director, track: calm,
                seconds: [30, 60, 90, 120, 150, 180]),
            Shot(
                name: "swing-hard", formation: .director, track: hard,
                seconds: [20, 35, 50, 58, 70, 90]),
        ]

    /// Cymatics, the nova and the sub-flocks as forces (ADR 0332 on) on each track.
    static let forces =
        [
            ("standing", Formation.cymatics), ("nova", .nova), ("flocks", .subFlocks),
        ].flatMap { name, formation in
            [("calm", calm), ("hard", hard)].map { label, track in
                Shot(
                    name: "\(name)-\(label)", formation: formation, track: track, seconds: [12, 30])
            }
        } + [
            // Half a second across a kick after the hard track's drop, where the nova's burst
            // starts at about 63.35 s (ADR 0350); before the drop it never bursts.
            Shot(
                name: "nova-hard-kick", formation: .nova, track: hard,
                seconds: [63.2, 63.3, 63.4, 63.5, 63.6, 63.7])
        ]

    /// Every formation the director or the panel can show, on each track at 12 and 30 s, for
    /// the survey of what still reads as a flat figure on a haze (ADR 0350); `sheet-survey.png`
    /// puts them a row a formation.
    static let survey = Formation.allCases.filter { ![.director, .takeover].contains($0) }
        .flatMap { formation in
            [("calm", calm), ("hard", hard)].map { label, track in
                Shot(
                    name: "survey-\(formation.rawValue)-\(label)", formation: formation,
                    track: track, seconds: [12, 30])
            }
        }

    /// The coil family on the helix (ADR 0335) and the thrown body on the sphere (ADR 0334,
    /// with `bodyThrow=1` in `VISUALIZER_NOTE17_TUNE`) on each track.
    static let bodies = [("coil", Formation.helix), ("thrown", .sphere)].flatMap {
        name, formation in
        [("calm", calm), ("hard", hard)].map { label, track in
            Shot(
                name: "\(name)-\(label)", formation: formation, track: track, seconds: [12, 30])
        }
    }

    /// The panel values `VISUALIZER_NOTE17_TUNE` sets.
    static func tuned() throws -> [(Tune, Double)] {
        try (environment["VISUALIZER_NOTE17_TUNE"] ?? "").split(separator: ",").map { pair in
            let parts = pair.split(separator: "=").map(String.init)
            let tune = try #require(Tune(rawValue: parts[0]), "no value \(parts[0])")
            return (tune, try #require(Double(parts[1])))
        }
    }

    /// The structures `VISUALIZER_NOTE17_STRUCTURES` holds, nil for the drawn one; the drawn
    /// one alone without it.
    static let structures: [Float?] =
        environment["VISUALIZER_NOTE17_STRUCTURES"].map {
            $0.split(separator: ",").map { Float(String($0)) }
        } ?? [nil]

    static func tag(_ structure: Float?) -> String {
        structure.map { String(format: "-structure%.2f", $0) } ?? ""
    }

    /// A shot's file at `seconds`, with the tenth where it isn't whole.
    static func file(_ shot: Shot, _ seconds: Double, structure: Float? = nil) -> String {
        let name = shot.name + tag(structure)
        return seconds == seconds.rounded()
            ? String(format: "%@-%02.0fs.png", name, seconds)
            : String(format: "%@-%04.1fs.png", name, seconds)
    }

    @Test func writeTheStills() throws {
        let folder = URL(
            fileURLWithPath: try #require(Self.environment["VISUALIZER_NOTE17_STILLS"]),
            isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let wanted = Self.environment["VISUALIZER_NOTE17_SHOTS"].map {
            Set($0.split(separator: ",").map(String.init))
        }
        let particles =
            Self.environment["VISUALIZER_NOTE17_PARTICLES"].flatMap(Int.init)
            ?? 2_000_000
        let view = try Self.environment["VISUALIZER_NOTE17_VIEW"].map { name in
            try #require(
                ShapeOrganic.View.allCases.first { "\($0)" == name }, "no view \(name)")
        }
        for shot in Self.shots where wanted?.contains(shot.name) ?? true {
            for structure in Self.structures {
                try write(shot, structure: structure, view: view, particles: particles, in: folder)
            }
        }
        try writeSheet(in: folder)
        try writeSurveySheet(in: folder)
        for track in [Self.calm, Self.ambient, Self.hard] {
            try writeStructureSheet(track, in: folder)
        }
    }

    /// The frames of `shot` at a held `structure`, or the drawn one for nil.
    func write(
        _ shot: Shot, structure: Float?, view: ShapeOrganic.View?, particles: Int, in folder: URL
    ) throws {
        let manifest = try CorpusManifest.load()
        let hash = try FeatureCache.sourceHash()
        let track = try #require(try manifest.tracks([shot.track]).first)
        let loaded = try CorpusRenderTests.load(track, hash: hash)
        let render = try CorpusRender(
            particles: particles, track: loaded.identity, seed: loaded.seed,
            map: loaded.cache.map)
        render.renderer.tuning[.formation] = Double(
            Formation.allCases.firstIndex(of: shot.formation)!)
        if let view = shot.view ?? view {
            render.renderer.restingShapes.organic.heldView = view
        }
        render.renderer.restingShapes.organic.terrain.pinned = shot.pin
        render.renderer.restingShapes.organic.showsAwaiting = true
        if Self.environment["VISUALIZER_NOTE17_UNTREATED"] != nil {
            render.renderer.restingShapes.organic.isOn = false
        }
        for (tune, value) in try Self.tuned() { render.renderer.tuning[tune] = value }
        render.renderer.formEased.heldStructure = structure
        // Edge Band held for a before and after of the bound's band (ADR 0346).
        if let band = Self.environment["VISUALIZER_NOTE17_EDGE_BAND"].flatMap(Double.init) {
            render.renderer.tuning[.edgeBand] = band
        }
        let frames = Dictionary(
            uniqueKeysWithValues: shot.seconds.map { (Int(($0 * Self.fps).rounded()), $0) })
        // The camera's tier as it changes (ADR 0317), printed as `CAMERA TIER`.
        var tier: CameraTier?
        var tweening = false
        var novaShell: Float = 0
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps),
            framesPerSecond: Self.fps, last: frames.keys.max()!,
            draws: { frames[$0] != nil }, holds: { frames[$0] != nil },
            onHeld: { frame, _ in
                let seconds = try #require(frames[frame])
                let director = render.renderer.director
                print(
                    String(
                        format:
                            "CAMERA FRAME %@ %.1f s build %.3f distance %.3f elevation %.3f roll %.3f"
                            + " eye %.3f",
                        shot.name, seconds, director.build.value, director.cuts.frame.distance,
                        director.cuts.frame.elevation, director.cuts.frame.roll,
                        (render.renderer.lastStep?.view.z ?? -1) + FlockRenderer.sphereRadius))
                let pixels = try render.pixels()
                let name = Self.file(shot, seconds, structure: structure)
                try FlockClipTests.writePNG(pixels, to: folder.appendingPathComponent(name))
                let shares = try MusicLegibilityTests.shares(of: render.target, render.renderer)
                let line = String(
                    format: "%@\t%.3f\t%.4f\t%.4f\t%.4f\t%.4f\t%.3f\n", name,
                    Fog.of(pixels: pixels, width: 1920, height: 1080), shares.white,
                    shares.lumaWhite, shares.lit, shares.pastel,
                    render.renderer.ceilingFrame.picture)
                try Self.append(line, to: folder.appendingPathComponent("stats.tsv"))
                if let step = render.renderer.lastStep {
                    let seen = FigureInFrame(step: step)
                    try Self.append(
                        String(
                            format: "%@\t%.2f\t%.2f\t%@\t%@\n", name, seen.inside, seen.span,
                            seen.offset.map { String(format: "%.2f", $0) } ?? "behind",
                            Self.framed(step, pixels) ?? "-"),
                        to: folder.appendingPathComponent("figure.tsv"),
                        header: "frame\tinside\tspan\toffset\tdrawn figure\n")
                }
                // What the bound was told, and what the picture's ball figure reads.
                if let step = render.renderer.lastStep, let direction = render.renderer.direction {
                    let ball = Ball.of(pixels: pixels, width: 1920, height: 1080)
                    let outside = CameraFloor.outside(
                        direction.look.shape, organic: direction.shapeOrganic)
                    print(
                        String(
                            format:
                                "EDGE FRAME %@ softness %.3f band %.3f outside %.3f ball %@ edge %.3f"
                                + " disc %@ rim %.1f px inside %.2f guard %.3f",
                            name, step.body.x, step.body.w, outside,
                            ball?.isBall == true ? "yes" : "no", ball?.edgeWidth ?? -1,
                            ball?.isDisc == true ? "yes" : "no", ball?.rimPixels ?? -1,
                            ball?.insideSlope ?? -1,
                            try CorpusPrevalence.guardShare(render.renderer)))
                }
            },
            onStep: { frame, _ in
                // The director is made at the track's start, after the shot is set up.
                render.renderer.director.cuts.pushesOnBuilds = shot.pushes
                render.renderer.director.cuts.offRows = shot.off
                let director = render.renderer.director
                if director.cuts.tier != tier {
                    tier = director.cuts.tier
                    print(
                        String(
                            format: "CAMERA TIER %@ %.3f s %@ hardness %.3f calm %.3f", shot.name,
                            Double(frame) / Self.fps, "\(tier.map { "\($0)" } ?? "none")",
                            director.shown.hardness, director.shown.calm))
                }
                if director.cuts.isTweening != tweening {
                    tweening = director.cuts.isTweening
                    print(
                        String(
                            format: "CAMERA TWEEN %@ %.3f s %@ angle %.3f", shot.name,
                            Double(frame) / Self.fps, tweening ? "starts" : "ends",
                            director.cuts.frame.angle))
                }
                // A nova's burst as its shell leaves rest (ADR 0350), printed as `NOVA BURST`.
                let shell = render.renderer.lastStep?.shapeExtra.x ?? 0
                if shot.formation == .nova, shell > 0.3, novaShell <= 0.3 {
                    print(
                        String(format: "NOVA BURST %@ %.3f s", shot.name, Double(frame) / Self.fps))
                }
                novaShell = shell
                if Self.environment["VISUALIZER_NOTE17_TRACE"] != nil, frame % 30 == 0,
                    let step = render.renderer.lastStep, let direction = render.renderer.direction
                {
                    let renderer = render.renderer
                    let eye = (step.view.z) + FlockRenderer.sphereRadius
                    print(
                        String(
                            format:
                                "TRACE %@ %.1f s int %.2f calm %.2f build %.2f scatter %.2f takeover %.2f field %.2f macro %.2f"
                                + " kind %.0f/%.0f w %.2f/%.2f prom %.2f tight %.2f cover %.2f pull %.3f look %.2f"
                                + " focus %.2f dim %.2f in %.2f size %.2f R %.3f eye %.3f exp %.3f lit %.3f occ %.3f"
                                + " shed %.2f loose %.3f tendril %.3f thick %.2f warp %.3f top %.3f soft %.3f flow %.3f",
                            shot.name, Double(frame) / Self.fps, director.intensity.value,
                            director.shown.calm, director.build.value, renderer.events.scatter,
                            direction.look.shape.takeover, direction.field.weight,
                            direction.macro.weight, step.shapeKinds.x, step.shapeKinds.y,
                            step.shapeWeights.x, step.shapeWeights.y, step.organicA.x,
                            step.organicA.y, step.organicC.x, step.shapeWeights.x,
                            step.shapeLook.w, step.organicE.x, step.organicE.y, step.organicE.z,
                            direction.shapeOrganic.size, step.shapeWeights.z, eye,
                            renderer.ceilingFrame.picture, renderer.litShare ?? -1,
                            renderer.occupancy ?? -1, step.organicC.w, step.organicA.z,
                            step.organicA.w, step.organicC.z, step.organicB.z, step.motion.y,
                            step.body.x, step.organicD.x))
                }
                if Self.environment["VISUALIZER_NOTE17_TRACE"] != nil, frame % 60 == 0,
                    let step = render.renderer.lastStep,
                    let near = Self.nearGuide(step, try render.renderer.readPositions())
                {
                    print(
                        String(
                            format:
                                "NEAR %@ %.1f s tenth %.3f quarter %.3f hardness %.2f calm %.2f drive %.2f ambience %.2f",
                            shot.name, Double(frame) / Self.fps, near.x, near.y,
                            render.renderer.director.shown.hardness,
                            render.renderer.director.shown.calm, render.renderer.director.drive,
                            render.renderer.direction?.ambience.calm ?? -1))
                }
                if Self.environment["VISUALIZER_NOTE17_TRACE"] != nil, frame % 60 == 0,
                    let step = render.renderer.lastStep
                {
                    print(
                        String(
                            format:
                                "LIGHT %@ %.1f s light %.4f palette %.0f/%.0f %.2f law %.2f sat %.2f white %.2f"
                                + " tint %.2f ceiling %.2f shapeLight %.2f trail %.2f tracer %.2f hue %.2f look %.2f/%.2f/%.2f"
                                + " directed %.3f occupancyLight %.3f nearLight %.3f",
                            shot.name, Double(frame) / Self.fps, step.look.x, step.palette.x,
                            step.palette.y, step.palette.z, step.palette.w, step.stir.w,
                            step.limits.w, step.tint.w, step.ceiling.y, step.shapeLight.w,
                            step.trail.x, step.tracer.x, step.stir.z, step.shapeLook.x,
                            step.shapeLook.y, step.shapeLook.z,
                            render.renderer.direction?.light ?? -1, render.renderer.occupancyLight,
                            render.renderer.direction?.shapeOrganic.nearLight ?? -1))
                }
                if render.renderer.director.cuts.frame.cut {
                    print(
                        String(format: "CAMERA CUT %@ %.3f s", shot.name, Double(frame) / Self.fps))
                }
            })
        print(
            "NOTE17 \(shot.name)\(Self.tag(structure)) seed \(loaded.seed)"
                + " particles \(particles) drawn structure"
                + " \(render.renderer.director.looks.geometry.measures.structure)")
    }

    /// The torus knot's or the Möbius strip's figure in world space, as the field's guide draws
    /// it (`FlockOrganicShaders.organicKnot`, `organicMobius`) with the showing's proportions,
    /// the warp left out: the knot's curve with a ring a tenth of a radius round it, the
    /// strip's surface across its width. Nil for another shape.
    static func figure(_ step: FlockUniforms) -> [SIMD3<Float>]? {
        let kind = ShapeKind(rawValue: Int(step.shapeKinds.x + 0.5))
        let r = step.shapeWeights.z
        let form = step.shapeForm
        let (a, b, c) = ShapeLegibilityTests.frame(step)
        let stand = r * SIMD3(step.organicF.x, step.organicF.y, step.organicF.z)
        func world(_ local: SIMD3<Float>) -> SIMD3<Float> {
            let at = local + stand
            return at.x * a + at.y * b + at.z * c
        }
        var points: [SIMD3<Float>] = []
        switch kind {
        case .torusKnot:
            let knots: [SIMD2<Float>] = [[2, 3], [3, 2], [2, 5], [3, 4], [3, 5]]
            let knot = knots[min(max(Int(step.shapeKinds.y + 0.5), 0), 4)]
            let core = 0.5 * r * (1 + form.x)
            let reach = ShapeProportions.reach * r
            let tube = min(0.22 * r * (1 + form.y), 0.85 * core, reach - core)
            func at(_ t: Float) -> SIMD3<Float> {
                let s = knot.y * t
                let rho = core + tube * cos(s)
                let turn = knot.x * t + step.shapeParams.w
                return SIMD3(tube * sin(s), rho * cos(turn), rho * sin(turn))
            }
            for index in 0..<4000 {
                let t = 2 * Float.pi * Float(index) / 4000
                let here = at(t)
                let slope = simd_normalize(at(t + 1e-3) - here)
                let side = simd_normalize(simd_cross(slope, simd_normalize(here)))
                let up = simd_cross(slope, side)
                for ring in 0..<8 {
                    let angle = 2 * Float.pi * Float(ring) / 8
                    points.append(world(here + 0.1 * r * (cos(angle) * side + sin(angle) * up)))
                }
            }
        case .mobius:
            let ring = 0.55 * r * (1 + form.x)
            let edge = min(0.2 * r * (1 + form.y), 0.9 * ring, ShapeProportions.reach * r - ring)
            for index in 0..<1440 {
                let angle = 2 * Float.pi * Float(index) / 1440
                let round = SIMD2(cos(angle), sin(angle))
                let across = SIMD3(
                    sin(angle / 2), cos(angle / 2) * round.x, cos(angle / 2) * round.y)
                for step in 0...20 {
                    let share = Float(step) / 10 - 1
                    points.append(
                        world(SIMD3(0, ring * round.x, ring * round.y) + share * edge * across))
                }
            }
        default:
            return nil
        }
        return points
    }

    /// What a still shows of the knot's or the strip's figure (`figure`), on the frame
    /// reduced to 320 by 180 by its brightest channel: `framed` the share of the figure's
    /// points in the frame, `inside` the frame's light on its silhouette, `filled` its
    /// silhouette's pixels lit, `lit` the frame's pixels lit (`ShapeLegibilityTests.lit`),
    /// the fog figure, and the camera's distance from where the form stands in its radii.
    static func framed(_ step: FlockUniforms, _ pixels: [Float]) -> String? {
        guard let points = figure(step) else { return nil }
        let (width, height, scale) = (320, 180, 6)
        var light = [Float](repeating: 0, count: width * height)
        for y in 0..<(height * scale) {
            for x in 0..<(width * scale) {
                let index = 4 * (y * width * scale + x)
                light[(y / scale) * width + x / scale] +=
                    max(pixels[index], pixels[index + 1], pixels[index + 2])
                    / Float(scale * scale)
            }
        }
        let vp = step.viewProjection
        let inFrame = points.filter {
            ShapeLegibilityTests.pixel($0, vp, width: width, height: height) != nil
        }
        let shape = ShapeLegibilityTests.mask(points, vp, grow: 1, width: width, height: height)
        var (total, inside, pixelsOn, filled, lit) = (Float(0), Float(0), 0, 0, 0)
        for (index, value) in light.enumerated() {
            total += value
            if value >= ShapeLegibilityTests.lit { lit += 1 }
            guard shape[index] else { continue }
            inside += value
            pixelsOn += 1
            if value >= ShapeLegibilityTests.lit { filled += 1 }
        }
        let eye = vp.inverse * SIMD4<Float>(0, 0, 1, 0)
        let (a, b, c) = ShapeLegibilityTests.frame(step)
        let r = step.shapeWeights.z
        let stand = r * (step.organicF.x * a + step.organicF.y * b + step.organicF.z * c)
        let away = simd_distance(SIMD3(eye.x, eye.y, eye.z) / eye.w, stand) / r
        return String(
            format: "framed %.2f inside %.2f filled %.2f lit %.3f fog %.3f camera %.2f radii",
            Float(inFrame.count) / Float(points.count), inside / max(total, 1e-6),
            Float(filled) / Float(max(pixelsOn, 1)), Float(lit) / Float(width * height),
            Fog.of(pixels: pixels, width: width * scale, height: height * scale), away)
    }

    /// The shares of the flock within a tenth and a quarter of a shape radius of a rebuilt
    /// field form's guide, the warp left out, every 64th particle; nil for another kind.
    static func nearGuide(_ step: FlockUniforms, _ positions: [SIMD4<Float>]) -> SIMD2<Float>? {
        let kind = Int(step.shapeKinds.x + 0.5)
        guard [12, 15, 16, 17, 18].contains(kind) else { return nil }
        let (a, b, c) = ShapeLegibilityTests.frame(step)
        let radius = step.shapeWeights.z
        let form = step.shapeForm
        let spin = step.shapeParams.w
        let travel = step.organicD.y
        func guide(_ q: SIMD3<Float>) -> SIMD3<Float> {
            switch kind {
            case 12:
                let core = 0.4 * radius * (1 + step.nova.x)
                return simd_normalize(q) * core
            case 15:
                let lean = 0.7 * (1 + form.x)
                let tilt = SIMD2(cos(lean), sin(lean))
                let side = SIMD3<Float>(0, cos(spin), sin(spin))
                let line = SIMD3<Float>(0, -sin(spin), cos(spin))
                let lengthwise = tilt.x * q.x
                let sideways = tilt.y * simd_dot(q, side)
                let k: Float = abs(lengthwise + sideways) <= abs(lengthwise - sideways) ? 1 : -1
                let n = SIMD3<Float>(tilt.x, 0, 0) + k * tilt.y * side
                let across = SIMD3<Float>(tilt.y, 0, 0) - k * tilt.x * side
                var at = SIMD2(simd_dot(q, across), simd_dot(q, line))
                at *= min(1, 1.1 * radius / max(simd_length(at), 1e-4 * radius))
                let bow =
                    0.12 * radius * (1 + form.y)
                    * sin(2.2 * at.x / radius + travel + 1.05 * (1 - k))
                return at.x * across + at.y * line + bow * n
            case 16:
                let bend = 0.3 * (1 + form.x)
                let radius = 0.45 * radius * (1 + form.y)
                let x = min(max(q.x, -1.3 * radius), 1.3 * radius)
                let phase = SIMD2<Float>(1.3, 0.9) * (x / radius) + SIMD2(0, 1.9)
                let center = radius * bend * SIMD2(sin(phase.x), 0.7 * sin(phase.y))
                let across = SIMD2(q.y, q.z) - center
                let out = simd_length(across) > 1e-4 * radius ? simd_normalize(across) : SIMD2(1, 0)
                let on = center + radius * out
                return SIMD3(x, on.x, on.y)
            case 17:
                var best = Float.infinity
                var nearest = SIMD3<Float>.zero
                let scatter = 1 + form.x
                for i in 0..<3 {
                    let k = Float(i)
                    let angle = 2.39996 * k + spin
                    let fraction = (0.618034 * k + 0.3).truncatingRemainder(dividingBy: 1)
                    let out =
                        1.2 * radius * ((k + 0.5) / 3).squareRoot()
                        * (1 + 0.25 * scatter * (fraction - 0.5))
                    let reach =
                        1.4 * radius
                        * (0.8 + 0.2 * (0.754878 * k + 0.2).truncatingRemainder(dividingBy: 1))
                    let x = min(max(q.x, -reach), reach)
                    let phase = 1.6 * x / radius + 1.7 * k + travel
                    let center =
                        out * SIMD2(cos(angle), sin(angle))
                        + 0.1 * radius * scatter * SIMD2(sin(phase), cos(1.3 * phase))
                    let point = SIMD3(x, center.x, center.y)
                    let far = simd_distance_squared(point, q)
                    if far < best { (best, nearest) = (far, point) }
                }
                return nearest
            default:
                var best = Float.infinity
                var nearest = SIMD3<Float>.zero
                for i in 0..<4 {
                    let k = Float(i)
                    let large = i < 2
                    let around = 2.39996 * k + spin
                    let tilt = (0.45 + 0.3 * k) * (1 + form.x)
                    let n = SIMD3(cos(tilt), sin(tilt) * cos(around), sin(tilt) * sin(around))
                    let away = simd_normalize(
                        SIMD3(sin(1.9 * k + 0.5), cos(around + 2), sin(around + 2)))
                    let center = radius * (large ? 0.2 : 0.6) * away
                    let ref: SIMD3<Float> = abs(n.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)
                    let e1 = simd_normalize(simd_cross(n, ref))
                    let e2 = simd_cross(n, e1)
                    let v = q - center
                    let flat = v - simd_dot(v, n) * n
                    let out = simd_length(flat) > 1e-4 * radius ? simd_normalize(flat) : e1
                    let theta = atan2(simd_dot(out, e2), simd_dot(out, e1))
                    let r =
                        radius * (large ? 0.8 : 0.4) * (1 + form.y)
                        * (1 + 0.1 * sin(3 * theta + travel + 2.1 * k))
                    let point = center + r * out
                    let far = simd_distance_squared(point, q)
                    if far < best { (best, nearest) = (far, point) }
                }
                return nearest
            }
        }
        var (tenth, quarter, count) = (0, 0, 0)
        for index in stride(from: 0, to: positions.count, by: 64) {
            let p = SIMD3(positions[index].x, positions[index].y, positions[index].z)
            let from = p - SIMD3(step.thrown.x, step.thrown.y, step.thrown.z)
            let q =
                SIMD3(simd_dot(from, a), simd_dot(from, b), simd_dot(from, c))
                - radius * SIMD3(step.organicF.x, step.organicF.y, step.organicF.z)
            let d = simd_distance(q, guide(q))
            if d < 0.1 * radius { tenth += 1 }
            if d < 0.25 * radius { quarter += 1 }
            count += 1
        }
        return SIMD2(Float(tenth), Float(quarter)) / Float(max(count, 1))
    }

    /// `sheet-<track>.png`: a row for each of the lattice's and the columns' shots on `track`
    /// at each structure.
    func writeStructureSheet(_ track: String, in folder: URL) throws {
        var rows: [[DropStills.Still]] = []
        for shot in Self.structured where shot.track == track {
            for structure in Self.structures {
                var row: [DropStills.Still] = []
                for seconds in shot.seconds {
                    let name = Self.file(shot, seconds, structure: structure)
                    let label = String(
                        format: "%@%@ %g s", shot.name, Self.tag(structure), seconds)
                    if let image = try Self.read(folder.appendingPathComponent(name)) {
                        row.append(DropStills.Still(label: label, image: image))
                    }
                }
                if !row.isEmpty { rows.append(row) }
            }
        }
        guard !rows.isEmpty else { return }
        try StillImage.writePNG(
            try DropStills().sheet(rows, title: "Note 17: the lattice and the columns on \(track)"),
            to: folder.appendingPathComponent("sheet-\(track).png", isDirectory: false))
    }

    /// `sheet-survey.png`: a row a formation of the survey, its calm frames then its hard ones.
    func writeSurveySheet(in folder: URL) throws {
        var rows: [[DropStills.Still]] = []
        for formation in Formation.allCases {
            var row: [DropStills.Still] = []
            for shot in Self.survey where shot.formation == formation {
                for seconds in shot.seconds {
                    let label = String(format: "%@ %g s", shot.name, seconds)
                    if let image = try Self.read(
                        folder.appendingPathComponent(Self.file(shot, seconds)))
                    {
                        row.append(DropStills.Still(label: label, image: image))
                    }
                }
            }
            if !row.isEmpty { rows.append(row) }
        }
        guard !rows.isEmpty else { return }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows, title: "Every formation on \(Self.calm) and \(Self.hard), 12 and 30 s"),
            to: folder.appendingPathComponent("sheet-survey.png", isDirectory: false))
    }

    /// `sheet.png`: a row a shot, each frame of the earlier run beside this run's.
    func writeSheet(in folder: URL) throws {
        let befores = (Self.environment["VISUALIZER_NOTE17_BEFORE"] ?? "")
            .split(separator: ",").map { URL(fileURLWithPath: String($0), isDirectory: true) }
        var rows: [[DropStills.Still]] = []
        // The pinned bends share a row.
        var pinnedRow: Int?
        for shot in Self.shots
        where !(Self.structured + Self.survey).contains(where: { $0.name == shot.name }) {
            var row: [DropStills.Still] = []
            for seconds in shot.seconds {
                let name = Self.file(shot, seconds)
                let label = String(format: "%@ %g s", shot.name, seconds)
                for before in befores {
                    if let image = try Self.read(before.appendingPathComponent(name)) {
                        row.append(
                            DropStills.Still(
                                label: before.lastPathComponent + " " + label, image: image))
                    }
                }
                if let image = try Self.read(folder.appendingPathComponent(name)) {
                    row.append(
                        DropStills.Still(
                            label: folder.lastPathComponent + " " + label, image: image))
                }
            }
            if row.isEmpty { continue }
            if shot.pin != nil, let index = pinnedRow {
                rows[index] += row
            } else {
                if shot.pin != nil { pinnedRow = rows.count }
                rows.append(row)
            }
        }
        guard !rows.isEmpty else { return }
        try StillImage.writePNG(
            try DropStills().sheet(
                rows,
                title: "Note 17: jet and wave terrain on \(Self.calm) and \(Self.hard)"
                    + ", the helix on \(Self.hard); the terrain's bends pinned"),
            to: folder.appendingPathComponent("sheet.png", isDirectory: false))
    }

    /// `line` added to the end of `url`, which starts with a header if it is new.
    static func append(
        _ line: String, to url: URL,
        header: String = "frame\tfog\twhite\tluma white\tlit\tpastel\texposure\n"
    ) throws {
        if !FileManager.default.fileExists(atPath: url.path) {
            try header.write(to: url, atomically: true, encoding: .utf8)
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(line.utf8))
    }

    /// The PNG at `url`, scaled for a sheet, or nil if there is none.
    static func read(_ url: URL) throws -> CGImage? {
        guard FileManager.default.fileExists(atPath: url.path),
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        return try StillImage.scaled(image, longEdge: DropStills.edge)
    }
}
