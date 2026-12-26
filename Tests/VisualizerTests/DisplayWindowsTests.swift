import AppKit
import Metal
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// One flock drawn for several displays (ADR 0533).
@Suite(.serialized, .largeStack) struct DisplayViewTests {
    static let (width, height) = (240, 160)

    /// Of a count the density grid takes whole: a sample goes by places in memory, which a sort
    /// leaves otherwise from run to run.
    static func renderer(count: Int = FlockRenderer.largestSplat) throws -> FlockRenderer {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: count)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.accentMargin] = 1
        return renderer
    }

    /// Draws `frames` frames, each on `others` too, and returns the first display's last.
    static func run(
        _ renderer: FlockRenderer, frames: Int = 30, headroom: Float = 1,
        others: [(part: ViewPart, targets: ViewTargets, target: MTLTexture)] = []
    ) throws -> [Float] {
        let target = try renderer.makeTarget(width: width, height: height)
        for _ in 0..<frames {
            let commands = try #require(renderer.makeCommandBuffer())
            let tone = try #require(
                renderer.encodeScene(
                    width: width, height: height, features: FlockRendererTests.loud,
                    dt: 1.0 / 60, headroom: headroom, on: commands))
            renderer.encodeTone(tone, into: target, on: commands)
            for other in others {
                renderer.encodeView(
                    of: tone, other.part, headroom: headroom, dt: 1.0 / 60,
                    targets: other.targets, into: other.target, on: commands)
            }
            commands.commit()
            commands.waitUntilCompleted()
            #expect(commands.error == nil)
        }
        return try renderer.pixels(of: target)
    }

    /// A second display of the first's size shows the first's picture to the bit, and changes
    /// nothing of it. Fails if a view reads or leaves behind any of the other's state.
    @Test func aSecondDisplayShowsTheSamePictureAndChangesNothing() throws {
        let alone = try Self.run(Self.renderer())
        let renderer = try Self.renderer()
        let second = try renderer.makeTarget(width: Self.width, height: Self.height)
        let small = try renderer.makeTarget(width: 100, height: 150)
        let first = try Self.run(
            renderer,
            others: [
                (ViewPart(width: Self.width, height: Self.height), ViewTargets(), second),
                (ViewPart(width: 100, height: 150), ViewTargets(), small),
            ])
        #expect(first == alone)
        #expect(try renderer.pixels(of: second) == alone)
        #expect(try renderer.pixels(of: small).contains { $0 > 0.05 && $0 < 1 })
    }

    /// The same with slow trails laid down and then fading, whose empty tiles each display
    /// skips by its own (ADR 0530). Fails if one display's empty tiles are read for another's.
    @Test func aSecondDisplayKeepsItsOwnTrails() throws {
        func trailing() throws -> FlockRenderer {
            let made = try LightCeilingTests.trailing(count: 2048)
            made.ambience.trailSeconds = 0.5
            return made
        }
        let (one, two) = (try trailing(), try trailing())
        let second = try two.makeTarget(width: Self.width, height: Self.height)
        let small = try two.makeTarget(width: 100, height: 150)
        let others = [
            (ViewPart(width: 100, height: 150), ViewTargets(), small),
            (ViewPart(width: Self.width, height: Self.height), ViewTargets(), second),
        ]
        for share in [Float(0.05), 0] {
            for made in [one, two] { made.ambience.trailShare = share }
            let alone = try Self.run(one)
            #expect(try one.readSlowTrails().contains { $0 > 0 }, "no trails at \(share)")
            #expect(try Self.run(two, others: others) == alone, "at \(share)")
            #expect(try two.pixels(of: second) == alone, "at \(share)")
        }
    }

    /// Two halves of one picture, side by side, are the picture drawn whole.
    @Test func thePartsOfASpanJoin() throws {
        let renderer = try Self.renderer()
        let whole = SIMD2(Float(2 * Self.width), Float(Self.height))
        let size = SIMD2(Float(Self.width), Float(Self.height))
        let right = ViewPart(canvas: whole, origin: SIMD2(size.x, 0), size: size)
        renderer.views.part = ViewPart(canvas: whole, origin: .zero, size: size)
        let rightTarget = try renderer.makeTarget(width: Self.width, height: Self.height)
        let wholeTarget = try renderer.makeTarget(width: 2 * Self.width, height: Self.height)
        let left = try Self.run(
            renderer,
            others: [
                (right, ViewTargets(), rightTarget),
                (ViewPart(width: 2 * Self.width, height: Self.height), ViewTargets(), wholeTarget),
            ])
        let halves = try [left, renderer.pixels(of: rightTarget)]
        let drawn = try renderer.pixels(of: wholeTarget)
        var (off, light) = (Float(0), Float(0))
        for y in 0..<Self.height {
            for x in 0..<2 * Self.width {
                for channel in 0..<3 {
                    let half = halves[x / Self.width][
                        4 * (y * Self.width + x % Self.width) + channel]
                    let one = drawn[4 * (y * 2 * Self.width + x) + channel]
                    off += abs(half - one)
                    light += one
                }
            }
        }
        #expect(light > 0 && off / light < 0.02, "\(off / light) of the light is off")
    }

    /// No more than two of a layer's drawables wait at once, and those a covered window never
    /// showed are forgotten.
    @Test func aThirdDrawableIsNeverWaitedFor() {
        let shown = ShownDrawables()
        let old = shown.presenting()
        _ = shown.presenting()
        #expect(!shown.hasRoom)
        shown.forget()
        shown.presented(old)
        let new = shown.presenting()
        #expect(shown.hasRoom)
        _ = shown.presenting()
        #expect(!shown.hasRoom)
        shown.presented(new)
        #expect(shown.hasRoom)
    }
}

/// The windows on every display, with stand-in displays and nothing shown on a real one.
@MainActor @Suite struct DisplayWindowsTests {
    /// The displays a test says there are, and what was asked of them.
    @MainActor final class StandIn {
        var places: [DisplayPlace] = []
        var shown: Set<ObjectIdentifier> = []
        var front: NSWindow?
        var hidesMenus = false

        var screens: DisplayScreens {
            DisplayScreens(
                read: { [unowned self] in
                    places.map { DisplayScreens.Shown(place: $0, headroom: 1) }
                },
                show: { [unowned self] window, takesKeys in
                    shown.insert(ObjectIdentifier(window))
                    if takesKeys { front = window }
                },
                hide: { [unowned self] in shown.remove(ObjectIdentifier($0)) },
                hasKeys: { [unowned self] in $0 === front },
                hideMenus: { [unowned self] in hidesMenus = $0 })
        }
    }

    static let slow = DisplayPlace(
        id: 101, frame: CGRect(x: 0, y: 0, width: 400, height: 300), scale: 1,
        framesPerSecond: 60)
    static let fast = DisplayPlace(
        id: 102, frame: CGRect(x: 400, y: 0, width: 500, height: 300), scale: 2,
        framesPerSecond: 120)

    /// The flock goes up on both displays with its view on the fast one, follows displays that
    /// leave, come back and are covered, and Escape brings it back to its window. Fails if a
    /// window is left up, the view is left out of the window, or a change of nothing rearranges.
    @Test func theFlockFillsEveryDisplayAndComesBack() async throws {
        let stand = StandIn()
        stand.places = [Self.slow, Self.fast]
        let controller = VisualizerWindow(
            playedAudio: { nil }, track: { nil },
            tuning: TuningPanelModel(overriding: TuningValues()),
            displayLinks: StandInDisplays().make, screens: stand.screens)
        controller.showWindow(nil)
        let window = try #require(controller.window)
        // Asked for before the flock has attached, it waits.
        controller.toggleDisplays(.same)
        #expect(controller.displays == nil)
        await controller.opening?.value
        let view = try #require(controller.view)
        let displays = try #require(controller.displays)
        func fronts() -> [UInt32] { displays.windows.keys.sorted() }
        #expect(fronts() == [101, 102] && displays.driver == 102 && stand.hidesMenus)
        #expect(displays.windows[102]?.contentView === view && stand.front === view.window)
        #expect(displays.windows[101]?.frame == Self.slow.frame)
        // Its layer has the display's pixels, or it would draw the whole picture for its part.
        #expect(
            (view.layer as? CAMetalLayer)?.drawableSize == CGSize(width: 1000, height: 600))
        #expect(displays.windows[101]?.canBecomeKey == false)
        #expect(displays.states.map(\.id) == [101])
        #expect(controller.front === displays.windows[102])
        let output = displays.windows[101]?.contentView
        displays.arrange()
        #expect(displays.windows[101]?.contentView === output)

        displays.setCovered(102, true)
        #expect(displays.driver == 101 && displays.windows[101]?.contentView === view)
        displays.setCovered(102, false)
        #expect(displays.driver == 102 && displays.windows[102]?.contentView === view)

        controller.toggleDisplays(.spanning)
        #expect(controller.displays?.arrangement == .spanning)
        stand.places = [Self.slow]
        displays.arrange()
        #expect(fronts() == [101] && displays.windows[101]?.contentView === view)
        stand.places = [Self.slow, Self.fast]
        displays.arrange()
        #expect(fronts() == [101, 102] && displays.windows[102]?.contentView === view)

        let escape = try #require(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                windowNumber: 0, context: nil, characters: "\u{1B}",
                charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53))
        view.keyDown(with: escape)
        #expect(controller.displays == nil && window.contentView === view)
        #expect(stand.shown == [ObjectIdentifier(window)] && !stand.hidesMenus)
        window.close()
        #expect(controller.view == nil)
    }
}

/// The GPU time of the highlights' room and of a second display, opt-in, alone on the Mac:
/// `VISUALIZER_VIEWS_PERF=1 ./scripts/test --filter '^VisualizerTests\.DisplayViewPerfTests'`.
/// 2M particles at 2560x1440 and headroom 14, hard and calm. Measures only.
@Suite(
    .enabled(if: ProcessInfo.processInfo.environment["VISUALIZER_VIEWS_PERF"] != nil),
    .serialized, .largeStack)
struct DisplayViewPerfTests {
    @Test func timeTheRoomAndASecondDisplay() async throws {
        try await FlockPipelines.accentsBuilt()
        try Self.time()
    }

    static func time() throws {
        for state in ["hard", "calm"] {
            let (renderer, source) = try FlockPerfTests.warmed(state, count: 2_000_000)
            let (width, height) = (2560, 1440)
            let target = try FlockPerfLane.drawable(renderer, width: width, height: height)
            let other = try FlockPerfLane.drawable(renderer, width: width, height: height)
            let part = ViewPart(width: width, height: height)
            let targets = ViewTargets()
            var times: [String: [Double]] = [:]
            var shaping = AudioShaping()
            var held = 0
            for frame in 0..<260 {
                let time = 20 + Double(frame) / FlockPerfTests.fps
                let features = shaping.features(
                    live: source(time), mode: .live, smoothingSeconds: 0,
                    dt: 1 / FlockPerfTests.fps)
                renderer.tuning[.hdrHighlights] = frame % 2 == 0 ? 1 : 0
                let dt = Float(1 / FlockPerfTests.fps)
                let scene = try #require(renderer.makeCommandBuffer())
                let tone = try #require(
                    renderer.encodeScene(
                        width: width, height: height, features: features, dt: dt, headroom: 14,
                        on: scene))
                // One at a time: buffers that overlap would count each other's time.
                scene.commit()
                scene.waitUntilCompleted()
                // Wide open, whatever the music, so the lever is what differs.
                renderer.lightCeiling.room.step(dt: 100, share: 0, headroom: 14)
                let last = try #require(renderer.makeCommandBuffer())
                renderer.encodeTone(tone, into: target, on: last)
                last.commit()
                last.waitUntilCompleted()
                let before = renderer.device.currentAllocatedSize
                let view = try #require(renderer.makeCommandBuffer())
                renderer.encodeView(
                    of: tone, part, headroom: 14, dt: dt, targets: targets, into: other, on: view)
                held += renderer.device.currentAllocatedSize - before
                view.commit()
                view.waitUntilCompleted()
                guard frame >= 20 else { continue }
                let room = frame % 2 == 0 ? "last pass, lever 1" : "last pass, lever 0"
                for (name, done) in [
                    ("scene", scene), (room, last), ("second display", view),
                ] {
                    times[name, default: []].append(1000 * (done.gpuEndTime - done.gpuStartTime))
                }
            }
            for (name, list) in times.sorted(by: { $0.key < $1.key }) {
                let sorted = list.sorted()
                print(
                    String(
                        format: "views perf %@ %@: mean %.2f ms, p95 %.2f, worst %.2f", state,
                        name, list.reduce(0, +) / Double(list.count),
                        sorted[Int(0.95 * Double(sorted.count - 1))], sorted.last ?? 0))
            }
            print("views perf \(state) memory more \(held / 1_000_000) MB")
        }
    }
}
