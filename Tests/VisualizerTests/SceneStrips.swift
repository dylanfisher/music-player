import CoreGraphics
import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Whole changes of look, and strands under a synth line, as strips (ADRs 0553 and 0554), opt-in:
/// `VISUALIZER_SCENES=<folder> VISUALIZER_SCENES_MAP=<a song map's plist> ./scripts/test --filter
/// '^VisualizerTests\.SceneStrips/'`, 2M particles, the director on, its own camera. A stand-in for
/// the track's sound is made from its map, with a line on its register's course that swells with
/// its intensity. `_AT=<start>:<seconds>;...` names passages, `_EVERY` the seconds between stills,
/// `_SEED` the play's seed, `_TUNE` levers as `name=value,...`, `_NAME` the sheets' name. With
/// `_STANDS` the camera stands. Each still says the change's reason and share, the camera's turn,
/// the light, and the swell. `_COST=1` times the steps instead (`theCost`). `_LEAD=<0 to 1>` has a
/// line lead by as much wherever the register is heard, in phrases with bends, held notes and
/// rests (ADR 0557), since these maps hold no such course. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_SCENES"] != nil),
    .serialized, .largeStack)
struct SceneStrips {
    static let environment = ProcessInfo.processInfo.environment
    static func value(_ name: String) -> String? { environment["VISUALIZER_SCENES_\(name)"] }
    static let fps = 60.0
    static let (width, height) = (1280, 720)

    /// Two phrases of a lead over 8 s, a rest after each: when a note starts and ends, its key
    /// from the register's, and how far under it is bent from.
    static let phrases: [(from: Double, to: Double, key: Float, bend: Float)] = [
        (0, 0.3, -3, 0), (0.3, 0.6, 0, 0), (0.6, 1.5, 4, 2), (1.6, 1.85, 2, 0), (1.85, 2.1, 0, 0),
        (2.1, 3.2, 2, 1), (4, 4.25, 4, 0), (4.25, 4.5, 7, 0), (4.5, 5.9, 9, 2), (6, 6.3, 7, 0),
        (6.3, 7.2, 4, 1),
    ]

    /// The lead's pitch from the register's at `seconds`, nil in a rest.
    static func lead(_ seconds: Double) -> Float? {
        let at = seconds.truncatingRemainder(dividingBy: 8)
        return phrases.first { $0.from <= at && at < $0.to }.map { note in
            let since = Float(at - note.from)
            let vibrato: Float = since > 0.35 ? 0.25 * sin(2 * .pi * 5.5 * since) : 0
            return note.key - note.bend * max(0, 1 - since / 0.25) + vibrato
        }
    }

    /// `map` with a line that leads by `lead` wherever its register is heard.
    static func leading(_ map: SongMap, by lead: Float) throws -> SongMap {
        var map = map
        let register = try #require(map.deep?.register)
        let seconds = 0..<register.values.count
        map.deep?.lead = Course(
            values: seconds.map { _ in lead },
            heard: seconds.map { register.isPresent(at: Double($0)) }, heldSeconds: 4,
            durationSeconds: map.durationSeconds)
        return map
    }

    static func music(_ map: SongMap, _ seconds: Double) -> LiveFeatures {
        var features = LocalTimeStrips.music(map, seconds)
        let frame = map.frame(at: seconds)
        // The mids and highs swell with the intensity, which the map's level leaves flat.
        for band in SynthSwell.firstMidBand..<16 {
            features.bands[band] = frame.level * (0.25 + 0.6 * frame.intensity)
        }
        guard let register = map.deep?.register?.value(at: seconds) else { return features }
        let keys = NoteCourses.keys
        features.melody = MelodyReading(
            key: keys.lowerBound + (keys.upperBound - keys.lowerBound) * register,
            confidence: 0.8)
        if map.deep?.lead?.isPresent(at: seconds) == true, let register = map.deep?.register {
            let own = lead(seconds)
            let middle = keys.lowerBound + (keys.upperBound - keys.lowerBound) * register.middle
            features.melody =
                own.map { MelodyReading(key: middle + $0, confidence: 0.8) } ?? .none
        }
        return features
    }

    @Test(.enabled(if: value("COST") == nil)) func drawThePassages() throws {
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_SCENES"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let path = URL(fileURLWithPath: try #require(Self.value("MAP")))
        var map = try PropertyListDecoder().decode(SongMap.self, from: Data(contentsOf: path))
        if let lead = Self.value("LEAD").flatMap(Float.init) {
            map = try Self.leading(map, by: lead)
        }
        let every = Self.value("EVERY").flatMap(Double.init) ?? 1
        let passages = (Self.value("AT") ?? "118:20").split(separator: ";").compactMap {
            let parts = $0.split(separator: ":").compactMap { Double($0) }
            return parts.count == 2 ? (at: parts[0], seconds: parts[1]) : nil
        }
        let tuning = try SnapshotMoment.tuned(TuningValues(), Self.value("TUNE") ?? "")
        let render = try CorpusRender(
            particles: Self.value("PARTICLES").flatMap(Int.init) ?? 2_000_000,
            track: VisualizedTrack(title: "Strip", artist: "Test", genre: "Techno"),
            seed: Self.value("SEED").flatMap(UInt32.init) ?? 1, map: map, width: Self.width,
            height: Self.height, tuning: tuning)
        let made = render.renderer
        made.halfSteer.tick = Float(1 / Self.fps)
        if Self.value("STANDS") != nil { made.pinnedPose = ChainStrips.pose(at: 2.3, from: .zero) }
        let step = max(Int((every * Self.fps).rounded()), 1)
        func passage(_ frame: Int) -> Int? {
            passages.firstIndex {
                let since = frame - Int($0.at * Self.fps)
                return since >= 0 && Double(since) <= $0.seconds * Self.fps && since % step == 0
            }
        }
        var sheets: [Int: [(CGImage, String)]] = [:]
        let last = Int(passages.map { ($0.at + $0.seconds) * Self.fps }.max() ?? 0)
        _ = try render.run(
            features: (0...last).map { Self.music(map, Double($0) / Self.fps) },
            framesPerSecond: Self.fps, last: last, draws: { passage($0) != nil },
            holds: { passage($0) != nil },
            onHeld: { held, seconds in
                let image = try StillImage.image(
                    try render.pixels(), width: Self.width, height: Self.height)
                let speeds = try LocalTimeStrips.speeds(made)
                let direction = try #require(made.direction)
                let looks = made.director.looks
                sheets[try #require(passage(held)), default: []].append(
                    (
                        image,
                        String(
                            format:
                                "%.1f %@>%@ %.2f%@ cam %.1f light %.2f swell %.2f v %.2f lead %.2f %+.2f",
                            seconds, looks.from.formation.rawValue, looks.look.formation.rawValue,
                            looks.eased, looks.mingles ? "m" : "", direction.camera.angle,
                            direction.light, made.director.synthSwell.order, speeds.middle,
                            direction.leadPart.hold, direction.leadPart.lifts[4])
                    ))
            })
        for line in made.director.log.lines { print("scene log \(line)") }
        let name = Self.value("NAME") ?? path.deletingPathExtension().lastPathComponent
        for (index, stills) in sheets {
            try DetonationStrips.write(
                stills,
                to: out.appendingPathComponent("\(name)-\(Int(passages[index].at)).png"))
        }
    }

    /// What the line and the assembling patches cost at 2M: the GPU's time for a step of the
    /// rings mingling into the columns with neither, with the patches' leans, and with both, each
    /// kind for a second in turn over one flock.
    @Test(.enabled(if: value("COST") != nil)) func theCost() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try FlockShapeTests.live(.rings, frames: 60, particles: 2_000_000)
        let kinds = ["neither", "leans", "leans and line"]
        nonisolated(unsafe) var kind = 0
        made.steerUniforms = { u in
            u.mingle = SIMD4(0.5, 1, 0.3, -1)
            u.form = SIMD4(0, 0.5, 0.5, 0)
            let lean: Float = kind > 0 ? 1 : 0
            u.minglePatch = (SIMD4(1, 1.2, lean, lean), SIMD4(3.1, 7.4, 1.9, 0))
            u.strandWalk = FlockOneBodyShaders.walk(
                LineStrandsWiringTests.frame(kind > 1 ? 1.5 : 0))
        }
        var times = [[Double]](repeating: [], count: kinds.count)
        for frame in 0..<1800 {
            kind = frame / 60 % kinds.count
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(
                features: DirectorTests.hard(Double(frame) / Self.fps), dt: Float(1 / Self.fps),
                on: commands)
            commands.commit()
            await commands.completed()
            guard frame % 60 >= 5 else { continue }
            times[kind].append((commands.gpuEndTime - commands.gpuStartTime) * 1000)
        }
        Self.tell(kinds, times)
    }

    /// The step's cost at 2M on each look whose strands walk, drawn as a showing: with none off its
    /// place, with all arrived, and with all gliding, in turn over one flock.
    @Test(.enabled(if: value("COST") != nil)) func theWalksCost() async throws {
        try await FlockPipelines.accentsBuilt()
        for form in [Formation.columns, .rings, .lattice] {
            nonisolated(unsafe) var steps: Float = 0
            nonisolated(unsafe) var pull: Float = 0
            let made = try FlockShapeTests.live(form, frames: 60, particles: 2_000_000) {
                $0.tuning[.director] = 1
                $0.follow(track: OrganicStills.track("hard"), seed: 7)
                $0.steerUniforms = {
                    $0.strandWalk = FlockOneBodyShaders.walk(LineStrandsWiringTests.frame(steps))
                    pull = $0.form.sum()
                }
            }
            let kinds = ["none", "arrived", "gliding"].map { "\(form.rawValue) \($0)" }
            var times = [[Double]](repeating: [], count: kinds.count)
            for frame in 0..<1800 {
                let kind = frame / 15 % kinds.count
                steps = [0, 1, 1.5][kind]
                let commands = try #require(made.makeCommandBuffer())
                made.encodeStep(
                    features: DirectorTests.hard(Double(frame) / Self.fps), dt: Float(1 / Self.fps),
                    on: commands)
                commands.commit()
                await commands.completed()
                #expect(pull > 0, "\(form) isn't drawn, so its strands cost nothing")
                guard frame % 15 >= 3 else { continue }
                times[kind].append((commands.gpuEndTime - commands.gpuStartTime) * 1000)
            }
            Self.tell(kinds, times)
        }
    }

    static func tell(_ kinds: [String], _ times: [[Double]]) {
        for (name, all) in zip(kinds, times.map { $0.sorted() }) {
            print(
                String(
                    format: "scene cost, %@: %d steps, mean %.3f ms, p95 %.3f, worst %.3f", name,
                    all.count, all.reduce(0, +) / Double(all.count), all[all.count * 95 / 100],
                    all[all.count - 1]))
        }
    }

    /// What a step at 2,000,000 particles costs without and with a leading line's part at its
    /// largest (ADR 0557), under the director, half a second each in turn over one flock.
    @Test(.enabled(if: value("COST") != nil)) func theLeadsCost() async throws {
        try await FlockPipelines.accentsBuilt()
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 2_000_000)
        for held in [Tune.macroEvents, .fieldTakeovers, .cannon, .directorComet] {
            made.tuning[held] = 0
        }
        made.follow(track: VisualizedTrack(title: "Hard", artist: nil, genre: "Techno"), seed: 7)
        var part = LeadPart.Frame()
        (part.hold, part.before, part.share, part.width) = (1, 1, 1.1, 0.8)
        part.holds = SIMD8(repeating: 1)
        (part.root, part.length, part.strands) = (SIMD3(0.4, 0, 0), 1, 6)
        nonisolated(unsafe) var leads = false
        made.directing = { [part] in $0.leadPart = leads ? part : LeadPart.Frame() }
        var times: [[Double]] = [[], []]
        for frame in 0..<3000 {
            leads = frame / 30 % 2 == 1
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(
                features: DirectorTests.hard(Double(frame) / Self.fps), dt: Float(1 / Self.fps),
                on: commands)
            commands.commit()
            await commands.completed()
            guard frame >= 300, frame % 30 >= 5 else { continue }
            #expect(made.passesAfterSteer(try #require(made.lastStep)).contains(.lead) == leads)
            times[leads ? 1 : 0].append((commands.gpuEndTime - commands.gpuStartTime) * 1000)
        }
        Self.tell(["no lead", "a lead's part"], times)
    }
}
