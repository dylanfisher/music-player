import Foundation
import Metal
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The passes' times from the counters (`PassCounters`): a small frame's add up to it.
@Suite(.serialized, .largeStack) struct PassTimesAlone {
    /// Draws `frames` frames of `state` into `target`, one counted after each plain one, and
    /// hands `each` the plain frame's GPU seconds, the counted one's, and its passes.
    static func alternate(
        _ renderer: FlockRenderer, state: String, source: (Double) -> LiveFeatures,
        into target: MTLTexture, headroom: Float, frames: Int, counters: PassCounters,
        each: (_ plain: Double, _ counted: Double, _ passes: [PassCounters.Pass]) -> Void
    ) throws {
        var shaping = AudioShaping()
        var time = 20.0
        func draw(_ index: Int, counted: Bool) throws -> Double {
            var features = shaping.features(
                live: source(time), mode: .live, smoothingSeconds: 0, dt: 1 / FlockPerfTests.fps)
            FlockPerfLane.excite(state, frame: index, features: &features, on: renderer)
            time += 1 / FlockPerfTests.fps
            let real = try #require(renderer.makeCommandBuffer())
            renderer.encodeFrame(
                into: target, features: features, dt: Float(1 / FlockPerfTests.fps),
                headroom: headroom, on: counted ? counters.counting(real) : real)
            real.commit()
            real.waitUntilCompleted()
            #expect(real.error == nil)
            return real.gpuEndTime - real.gpuStartTime
        }
        for index in 0..<frames {
            // By turns, so that neither always has the frames that sort.
            let first = index % 2 == 0
            let a = try draw(index, counted: !first)
            let passes = first ? [] : try counters.read()
            let b = try draw(index, counted: first)
            each(first ? a : b, first ? b : a, first ? try counters.read() : passes)
        }
    }

    /// Fails if a pass is left out, timed twice over, or read from a pass that ran nothing. The
    /// picture isn't compared: a kernel's own encoder changes no value. A GPU that can't sample
    /// there has nothing to test. The frame its passes fill best stands for them all: a pass left
    /// out is missing from every frame, while the GPU idles between passes for as much as 2 ms of
    /// some, after other suites' work or where a kernel compiles.
    @Test func thePassesAddUpToTheFrame() throws {
        let device = try FlockRenderer.systemDevice()
        let renderer = try FlockRenderer(device: device, particleCount: 1_000_000)
        guard let counters = try PassCounters(device: device, pipelines: renderer.pipelines) else {
            print("\(device.name) can't sample its counters where an encoder starts and ends")
            return
        }
        let target = try FlockPerfLane.drawable(renderer, width: 1920, height: 1080)
        var shares: [Double] = []
        var names = Set<String>()
        try Self.alternate(
            renderer, state: "hard", source: DirectorTests.hard, into: target, headroom: 1,
            frames: 20, counters: counters
        ) { _, counted, passes in
            shares.append(passes.reduce(0) { $0 + $1.own } / counted)
            names.formUnion(passes.map(\.name))
        }
        let share = try #require(shares.max())
        #expect(share > 0.75 && share <= 1.02, "\(share) of the frame")
        for name in ["steer", "splat add", "particles raster", "render"] {
            #expect(names.contains(name), "no \(name) in \(names.sorted())")
        }
    }
}

/// The table of the passes' times. Runs only with `VISUALIZER_PERF_PASSES` set to a label, alone
/// on the Mac, and writes `.build/visualizer-perf/passes-<label>.txt`. At 5120x2880, headroom 14
/// and thinning 4, for 2M and 4M particles, hard, calm, cymatics, nova and sub-flocks;
/// `FlockPerfTests`' `VISUALIZER_PERF_COUNTS`, `_SIZES`, `_STATES`, `_HEADROOM` and `_THINNING`
/// set others. A counted frame has more encoders than a plain one, so each is drawn beside a
/// plain one, whose time the table has too.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_PERF_PASSES"] != nil),
    .serialized, .largeStack)
struct PassTablePerfTests {
    @Test func tableThePasses() async throws {
        let environment = FlockPerfTests.environment
        let label = try #require(environment["VISUALIZER_PERF_PASSES"])
        try await FlockPipelines.accentsBuilt()
        let counts = FlockPerfTests.list("VISUALIZER_PERF_COUNTS", ["2000000", "4000000"])
            .compactMap(Int.init)
        let sides = FlockPerfTests.list("VISUALIZER_PERF_SIZES", ["5120x2880"])[0]
            .split(separator: "x").compactMap { Int($0) }
        let states = FlockPerfTests.list(
            "VISUALIZER_PERF_STATES", ["hard", "calm", "cymatics", "nova", "subFlocks"])
        let headroom = environment["VISUALIZER_PERF_HEADROOM"].flatMap(Float.init) ?? 14
        var report: [String] = []
        for count in counts {
            for state in states {
                let (renderer, source) = try FlockPerfTests.warmed(state, count: count)
                if environment["VISUALIZER_PERF_THINNING"] == nil { renderer.splatThinning = 4 }
                guard
                    let counters = try PassCounters(
                        device: renderer.device, pipelines: renderer.pipelines)
                else {
                    print("\(renderer.device.name) can't sample its counters at stage boundaries")
                    return
                }
                let target = try FlockPerfLane.drawable(
                    renderer, width: sides[0], height: sides[1])
                var (plain, counted, sums) = ([Double](), [Double](), [Double]())
                var passes: [String: [Double]] = [:]
                var order: [String] = []
                var index = 0
                try PassTimesAlone.alternate(
                    renderer, state: state, source: source, into: target, headroom: headroom,
                    frames: FlockPerfTests.frames / 2 + 10, counters: counters
                ) { a, b, read in
                    index += 1
                    guard index > 10 else { return }
                    plain.append(a)
                    counted.append(b)
                    sums.append(read.reduce(0) { $0 + $1.own })
                    // A kernel that runs twice in a frame is one row.
                    var frame: [String: Double] = [:]
                    for pass in read {
                        if !order.contains(pass.name) { order.append(pass.name) }
                        frame[pass.name, default: 0] += pass.own
                    }
                    for (name, time) in frame { passes[name, default: []].append(time) }
                }
                report += Self.table(
                    "\(state) \(count) \(sides[0])x\(sides[1])", plain: plain, counted: counted,
                    sums: sums, passes: passes, order: order)
            }
        }
        for line in report { print("passes " + line) }
        try FileManager.default.createDirectory(
            at: FlockPerfTests.outputFolder, withIntermediateDirectories: true)
        try report.joined(separator: "\n").write(
            to: FlockPerfTests.outputFolder.appendingPathComponent("passes-\(label).txt"),
            atomically: true, encoding: .utf8)
    }

    /// One state's rows: the frames', then each pass's when it runs, in ms, how many of the
    /// frames ran it, and its share of the mean frame.
    static func table(
        _ title: String, plain: [Double], counted: [Double], sums: [Double],
        passes: [String: [Double]], order: [String]
    ) -> [String] {
        func row(_ name: String, _ values: [Double]) -> String {
            let each = values.reduce(0, +) / Double(plain.count) * 1000
            return String(
                format: "  %@ %@ | %4ld | %5.2f",
                name.padding(toLength: 28, withPad: " ", startingAt: 0),
                FlockPerfTests.spread(values), values.count, each)
        }
        return [
            title, "  pass                           mean    p95  worst | runs | a frame",
            row("the frame, plain", plain), row("the frame, counted", counted),
            row("the passes' sum", sums),
        ] + order.map { row($0, passes[$0] ?? []) } + [""]
    }
}
