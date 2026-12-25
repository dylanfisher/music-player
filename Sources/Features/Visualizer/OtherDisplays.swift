import Choreography
import Foundation
import Metal
import QuartzCore

/// A display that shows the flock besides the one that drives it (ADR 0533): its layer, the part
/// of the picture it shows, and what the renderer keeps in its pixels. Made on main and handed
/// to the frames, which alone touch it from then on.
final class OtherDisplay {
    /// What main says of one after it's handed over.
    struct State: Equatable, Sendable {
        var id: UInt32
        /// The brightest value its screen shows now, 1 on SDR.
        var headroom: Float
        /// Whether any of its window can be seen.
        var isSeen: Bool
    }

    let id: UInt32
    let part: ViewPart
    private let layer: CAMetalLayer
    private let shown = ShownDrawables()
    private var pace: ViewPace
    private var follow = HeadroomFollow()
    fileprivate var state: State {
        didSet {
            // A covered window's drawables may never be heard of again.
            if state.isSeen, !oldValue.isSeen { shown.forget() }
        }
    }
    private let targets = ViewTargets()
    /// The frames drawn to its layer, for a test.
    private(set) var framesDrawn = 0

    init(id: UInt32, layer: CAMetalLayer, part: ViewPart, refresh: Double, headroom: Float) {
        (self.id, self.layer, self.part) = (id, layer, part)
        pace = ViewPace(refresh: refresh)
        state = State(id: id, headroom: headroom, isSeen: true)
    }

    /// The headroom its next frame is drawn for, eased as the window's is.
    fileprivate func ease(seconds: Double) -> Float {
        follow.step(toward: state.headroom, seconds: seconds)
    }

    /// Its headroom as last drawn.
    fileprivate var shownHeadroom: Float { follow.value ?? state.headroom }

    /// Draws the frame `tone` is of where the display is due one and has a drawable free; else
    /// only its slow trails move on. It waits for nothing: a slow display's frames would hold
    /// the fast one's.
    fileprivate func draw(
        _ tone: FlockRenderer.Tone, with renderer: FlockRenderer, dt: Float, now: Double,
        tick: Double, seconds: Double, times: GPUTimes, commit: (MTLCommandBuffer) -> Void
    ) {
        guard state.isSeen, let commands = renderer.makeCommandBuffer() else { return }
        let headroom = ease(seconds: seconds)
        let isDue = pace.isDue(now: now, tick: tick)
        let drawable = isDue && shown.hasRoom ? layer.nextDrawable() : nil
        renderer.encodeView(
            of: tone, part, headroom: headroom, dt: dt, targets: targets,
            into: drawable?.texture, on: commands)
        if let drawable {
            let turn = shown.presenting()
            let shown = shown
            drawable.addPresentedHandler { _ in shown.presented(turn) }
            commands.present(drawable)
            framesDrawn += 1
        }
        commands.addCompletedHandler { done in
            times.recordOther(
                start: done.gpuStartTime, end: done.gpuEndTime,
                error: done.status == .error ? done.error : nil)
        }
        commit(commands)
    }
}

/// The displays that show the flock besides the window's, touched only by the frames.
final class OtherDisplays {
    var displays: [OtherDisplay] = []

    func take(_ states: [OtherDisplay.State]) {
        for state in states { displays.first { $0.id == state.id }?.state = state }
    }

    /// The highest headroom of theirs and the window's `own`; nil with none, when nothing but the
    /// window's counts.
    func mostHeadroom(besides own: Float) -> Float? {
        displays.isEmpty ? nil : displays.reduce(own) { max($0, $1.shownHeadroom) }
    }

    func draw(
        _ tone: FlockRenderer.Tone, with renderer: FlockRenderer, dt: Float, now: Double,
        tick: Double, seconds: Double, times: GPUTimes, commit: (MTLCommandBuffer) -> Void
    ) {
        for display in displays {
            display.draw(
                tone, with: renderer, dt: dt, now: now, tick: tick, seconds: seconds, times: times,
                commit: commit)
        }
    }
}

/// How many of a layer's drawables wait to be shown. With one on screen and one waiting, a
/// layer's third is free, and `nextDrawable` gives it at once; with two waiting it would block
/// for up to a second. `lock` guards the count, which Metal's handlers lower.
final class ShownDrawables: @unchecked Sendable {
    /// The layer's three, less the one on screen.
    static let most = 2
    private let lock = NSLock()
    private var waiting = 0
    /// Counts the calls of `forget`, so a drawable from before one isn't counted off after it.
    private var turn = 0

    var hasRoom: Bool { lock.withLock { waiting < Self.most } }

    /// Counts a drawable about to be presented, and returns what `presented` takes it off by.
    func presenting() -> Int {
        lock.withLock {
            waiting += 1
            return turn
        }
    }

    func presented(_ turn: Int) { lock.withLock { if turn == self.turn { waiting -= 1 } } }

    func forget() {
        lock.withLock {
            waiting = 0
            turn += 1
        }
    }
}
