# 0278. Drawing the flock off the main thread

- **Date:** 2026-12-11
- **Status:** accepted

## Context

The owner: searching for a track, ⌘K, ⌘P or type-select in a track list slowed the visualizer
and made it stutter. `VisualizerView` drew from `MTKView`'s own display link, on the main
thread, so each keystroke's 10 to 30 ms of AppKit work (layout, a table's selection and
scroll, a commit) held back a frame of 8.3 ms at 120 Hz. The draw held the main thread too:
585 of 625 sampled ms were spent in `currentDrawable`, waiting for the GPU, so the whole app
was sluggish while the visualizer ran. The goal is 120 frames a second at 120 Hz, full screen,
in HDR (ADR 0251).

Everything the draw read was on the main thread: `TuningPanelModel`, the screen's headroom,
`FlockAudio`'s output closure, the `track` closure, `SongFollower`, and the view's drawable;
and the panel, the stats line and the keys read and called the renderer there.

## Decision

**What drives frames.** `DisplayTicks` wraps a `CVDisplayLink` on the window's screen; its
callback, on the link's own thread, only asks `RenderLoop` for a frame. Ticks that come while a
frame is queued or drawing are dropped, so a slow frame skips a refresh instead of queueing
behind it. One path for macOS 12 to 26: `CVDisplayLink` is deprecated from macOS 15, which
warns only once the deployment target reaches 15. `CAMetalDisplayLink`, from macOS 14, hands
over the drawable with the tick, which would take the drawable wait off the render thread
too; that gain doesn't pay for a second path while the GPU, not the wait, sets the rate.
`MTKView` stays for its layer setup and its drawable resizing, always paused.

**Who owns what.** `FlockFrames` holds the renderer, `FlockAudio` and its analysis, the
director (in the renderer), the frame model (`VisualizerModel`), the audio shaping and the
played position, and draws a frame: it takes a drawable from the view's `CAMetalLayer`
(`nextDrawable` may be called from any thread), encodes, presents and commits. It touches no
AppKit. `RenderLoop` runs it only in blocks on one serial dispatch queue at user-interactive
quality of service: a frame is one block, and so is each batch of inputs from main. The view,
window, keys, tuning panel, menus, `TuningPanelModel` and `SongFollower` stay on main.

**What crosses, and how.** Main to the render queue: after each frame it hears of, the view
reads the tuning values, pause and step, the track, the output in use, the screen's headroom
and frame rate, and the played position's reports, and sends what changed as one block. A
track change, its seed and the position's restart travel together, so the next frame takes all
of them or none. Keys (shock, burst, comet, next look) and the director's notes are blocks of
their own. The window's state (open, visible, miniaturized) goes the same way. The played
position runs on both sides from the same reports: `SongFollower` on main polls the app and
keeps it for M, and `FlockFrames` keeps a `PlayPosition` fed the same reports, read each frame.
Back to main: each frame leaves a `FrameReport` (the frame model, features, counts, sizes,
headroom, the director's log, direction and readout, a refused particle count) in a
lock-guarded slot, and asks main to read it, once until main has; a busy main reads only the
latest. The stats line, the panel's readouts and chart and the feed above run from it. The GPU
time stays in `GPUTimes`, already lock-guarded.

**Lifecycle.** Opening the window turns the tap on in a block run synchronously on the render
queue, then starts the ticks. A hidden, covered or miniaturized window stops the ticks and
closes the loop's gate, so no frame starts after; a frame already drawing finishes into the
still-live layer. Ticks don't wait on the queue, so a covered window, whose drawables may not
come back for up to a second, never holds main. Pause (P) keeps drawing, with a step of zero. A resize, full screen or a
move to another screen changes the layer's drawable size on main; the renderer sizes its
targets from each drawable's texture, so a frame never mixes sizes. A screen change moves the
link to the new display and sends its rate and headroom. Closing the window stops the ticks,
closes the gate, then runs a block synchronously that turns the tap off and lets go of the
layer: it waits for a frame in flight, at most one frame in practice (the layer is still on
screen; `CAMetalLayer`'s 1 s drawable timeout bounds it), and after it nothing touches the
renderer or the layer; the view, on main, holds the layer's last reference. Quitting needs nothing: no frame writes a file.

**Tests and offline renderers** keep driving `FlockRenderer` synchronously, as before: the
corpus tool, the clips and `VisualizerTests` never make a view. The snapshot's still steps the
flock in a synchronous block on the render queue. `RenderLoop`'s tests drive it with a timer's
ticks in place of the display link.

**Unchecked concurrency.** One site. `RenderLoop` is `@unchecked Sendable`: its body, which
isn't Sendable, is touched only in blocks on its serial queue (and once before any, on main,
for the first report), and its gate and report slot are guarded by a lock that no Metal call
or drawable wait runs under. The body's `CAMetalLayer` is handed over in a synchronous block
and used there only for `nextDrawable`. `DisplayTicks`'s callback captures only a `@Sendable`
closure, and the inputs and reports that cross are Sendable values the compiler checks.
`FlockAudio` lost its `@MainActor`: one thread at a time uses it, the queue's.

Rejected: an actor with a custom executor on a thread of its own. A custom executor needs
`ExecutorJob` or a `DispatchSerialQueue` executor, both macOS 14, and the display link's
thread would still hop onto it. A dedicated `Thread` with a condition is more to write and
gains nothing measurable over a serial queue, which gives the hop, the order and the
synchronous wait on close.

## Consequences

- Main-thread work can delay only what main sends: a change of track, tuning or key reaches
  the frame after main gets to it. Frames keep their pace.
- The draw no longer blocks the UI while the GPU is behind.
- The render queue's thread now reads the tap; `LiveTap` allows one reader thread at a time,
  and the queue's blocks never overlap.

## Proof

`RenderLoopTests` drive the loop with `TimerTicks` and a body that counts frames, without the
GPU: frames keep coming while main is held for 50 ms (fails with the frames on the main
queue); work sent from main arrives in order and never in the middle of a frame (fails with
`send` on a concurrent queue); no frame starts once the loop closes (fails with `close` leaving
it open). The window's tests check that the tap is on when `show` returns and off when
`close` does. The frame rate while typing in the app wasn't measured when this landed: that
needs the app driven by hand.
