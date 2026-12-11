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
callback, on the link's own thread, only asks `RenderLoop` for a frame. A link that can't follow a display,
take its handler or start logs an error through the module's logger, as do a screen with no
display number and a view whose layer isn't a `CAMetalLayer`: each would otherwise mean frames
that never draw, unsaid. A link that can't be made at all still shows its error in the window
in place of the flock, except when no display is active: `CVDisplayLinkCreateWithActiveCGDisplays`
returns `kCVReturnInvalidArgument` (-6661) while every display sleeps, and with nothing to draw
to that isn't an error. The view is then built as usual and draws nothing, `DisplayTicks` logs
once, at notice level, that its ticks wait for a display, and makes the link, and starts it if
the window is drawing, when the screens' parameters change, a display wakes
(`NSWorkspace.screensDidWakeNotification`) or the window changes screen. A display is taken
as missing only if `CGGetActiveDisplayList` counts none after the failure, so one that slept
between the two isn't an error and any other failure is; a link that fails to be made later,
with a display active, logs an error. Each of those notifications also stops and restarts a
link that is ticking and has it follow the window's display again. That is reasoned, not
observed: Apple doesn't document whether a running `CVDisplayLink` resumes by itself after its
display sleeps and wakes, and a link following a display that is gone fails
`CVDisplayLinkSetCurrentCGDisplay`, which logs an error until the window's screen is read
again. A display sleeping or waking also changes the window's occlusion, which stops and
starts the ticks on its own; the restart covers a wake that doesn't. A stop and a start cost
little and do nothing to a link that isn't ticking. No test sleeps a display. Ticks that come while a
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

**What crosses, and how.** Main to the render queue goes on one ordered channel: main posts
`FrameInput`s to a list on the loop, and the list crosses as one block when main flushes it or
at the end of main's turn, so inputs cross in the order main produced them and no frame falls
between inputs of one turn. After each frame it hears of, the view posts what changed of the
tuning values, pause and step, the track, the output in use, the screen's headroom and frame
rate, and whether the tuning panel is open. The played position's reports, a restart of the
track, a map and a failure's note are posted as `SongFollower` hears them and cross at once, so
a restart reaches the director with the reports around it, after the old item's last and before
the new item's first. A key (shock, burst, comet, next look) or a note first posts what changed
of the state, so a key pressed just after a track change acts on the new track's director. The
window's state (open, visible, miniaturized) and the snapshot's still are blocks of their own,
sent after a flush. The played position runs on both sides from the same reports: `SongFollower`
on main polls the app and keeps it for M, and `FlockFrames` keeps a `PlayPosition` fed the same
reports, read each frame. Each report is stamped when main takes it and may reach the frames
after they have asked for a later time; `PlayPosition` carries it forward to that time before
comparing it, so lateness neither holds the position back nor counts as a seek. Back to main:
each frame leaves a `FrameReport` (the stats line's values, the features, the particle count,
the screen's frame interval, and, only while the panel is open, the frame statistics, the last
step, the sizes, the director's log, direction and readout) in a lock-guarded slot, and asks
main to read it, once until main has; a busy main reads only the latest. With the panel closed,
no frame copies the statistics' rings or the log or builds the readout. The stats line, the
panel's readouts and chart and the posts above run from it. The GPU
time stays in `GPUTimes`, already lock-guarded.

**Lifecycle.** Opening the window turns the tap on in a block run synchronously on the render
queue, then starts the ticks. A hidden, covered or miniaturized window stops the ticks and
closes the loop's gate, so no frame starts after; a frame already drawing finishes into the
still-live layer. Ticks don't wait on the queue, so a covered window, whose drawables may not
come back for up to a second, never holds main. Pause (P) keeps drawing, with a step of zero. A resize, full screen or a
move to another screen changes the layer's drawable size on main; the renderer sizes its
targets from each drawable's texture, so a frame never mixes sizes. `CAMetalLayer` doesn't
guard its drawable size against `nextDrawable` on another thread, so the view turns off
`MTKView`'s own resizing, sizes the drawables itself when its frame, bounds or backing scale
change, and does so under an `NSLock` that the frame holds only while it calls `nextDrawable`.
Apple's CVDisplayLink sample holds one lock, on the layer, across the resize and the whole
render; holding it across only the fetch means a resize waits at most for a drawable to come
free, never for a frame's encoding. A screen change moves the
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
for the first report), its gate and report slot are guarded by a lock that no Metal call or
drawable wait runs under, and its list of posted inputs is main-actor isolated. The body's
`CAMetalLayer` is handed over in a synchronous block and used there only for `nextDrawable`,
under the drawable lock. `DisplayTicks`'s callback captures only a `@Sendable`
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
it open); 5 ms frames under 0.5 ms ticks leave at most one frame queued (fails with `tick`
queueing whatever is queued); closing during a 20 ms frame lets it finish and starts none
after (fails with the gate not checked when a queued frame starts); main hears each frame's
report, on main, in order (fails with `deliver` dropping it); and a restart crosses in one
block with the nil report before it and the new item's report after it (fails with the restart
sent on its own, as it first was). `SongFollowerTests` feed reports 30 ms and 350 ms late
against 120 Hz queries: the position stays within 2 ms and counts no seek (the first version
was 25 ms behind at 30 ms late and counted every report a seek at 350 ms). The window's tests
check that the tap is on when `show` returns and off when `close` does, and that the drawables
follow the window's size in pixels with `MTKView`'s resizing off; they pass with the displays
asleep, as checks left running unattended find them, since no test of theirs needs a tick. A
window whose stand-in displays are all asleep shows the flock's view and makes no link; once
the stand-in has a display active and the screens change, the link is made and started, its
tick runs a frame whose report reaches main, and a display waking stops the running link and
starts it again (fails with `DisplayTicks` throwing when no display is active, as it did, with
the wake not observed, and with the stop left out: the stand-in link, like `CoreVideoLink`,
starts nothing when started while it runs). The frame rate while typing in the app wasn't measured when this landed: that
needs the app driven by hand.
