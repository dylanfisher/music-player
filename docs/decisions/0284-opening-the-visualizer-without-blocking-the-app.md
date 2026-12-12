# 0284. Opening the visualizer without blocking the app

- **Date:** 2026-12-12
- **Status:** accepted

## Context

On the owner's 2015 MacBook Pro, Visualizer Tuning took about 30 s to show its window, and the
whole app hung meanwhile: the log has `main thread stalled 33531 ms; last command:
view.visualizerTuning`. `VisualizerWindow.makeContent` built the `FlockRenderer` on the main
actor, and the renderer called `FlockPipelines.forDevice`, which made 58 Metal compiles there.
On the Iris 6100 the library from source takes 0.7 s, the render and small compute pipelines
under 1 s together, and the 16 `steerParticles` specializations (8 variants and their mingle
twins) about 1.85 s each, 30 s together. The HDR accents already compile on a queue of their
own (`FlockAccentPipelines`, ADR 0257).

## Decision

**The window shows at once.** `VisualizerWindow` makes its window and returns with a line,
"Preparing the visualizer…" (`VisualizerWindow.preparing`), where the flock will be, drawn as
the window draws an error. The tuning panel opens beside it as before; it reads the view only
while there is one. The window takes its pipelines from a `FlockPipelineSource`, an async
function of the device, which the app leaves at `FlockPipelines.built(for:)` and a test
replaces with one it finishes itself.

**What runs where.** Main actor: the window, the preparing line, and, once the pipelines are
ready, the renderer's init (buffers, textures, the seed pass, no compiles), the view and its
display link, in one block that replaces the line. A queue at user-initiated quality of service:
all 58 compiles, the swarm grid's two included, which moved from `SwarmGrid`'s init into
`FlockPipelines` so the renderer's init compiles nothing. The window's `opening` task awaits the
source, and everything the view used to be wired with at once (the panel toggle, the frame and
panel hooks) is wired by `attached` when the view arrives.

**One compile a device.** `FlockPipelines.Cache` keeps an entry a device: building, with the
callers waiting on it, or built. `built(_:)` starts the compile on a queue only when there is
no entry, and a second caller while it runs waits on the same compile, so opening the window
again while one is in flight starts no second compile. A compile that fails keeps nothing, so
the next open tries again. The synchronous `forDevice` stays for tests and tools, which drive
renderers on their own threads (ADR 0278): it compiles on the caller's thread when nothing is
built, and while the queue compiles it keeps its own result to itself.

**Closing while it compiles.** Closing the window cancels `opening`. The compile goes on and
fills the cache for the next open; when it ends the cancelled task drops the result, and the
task holds the window weakly, so no view is made and nothing is kept.

**A compile error** replaces the preparing line with the error's text, as before.

**Budget.** Opening the visualizer with no compiled pipelines keeps every main-thread stall
under 100 ms, on both Macs. The owner checks it on the 2015 MacBook Pro with `StallDetector`:
no stall line over 100 ms after Visualizer Tuning.

Rejected: building the renderer on the queue too. It isn't Sendable, and what is left of its
init after the compiles is buffer and texture setup and one seed pass, which the budget can be
checked against; it can move if the 2015 Mac's stall line shows it over budget. Waiting on the
compile with a semaphore on the main thread would keep the hang.

## Consequences

- Playback, the library and the menus keep working while the flock compiles; the window shows
  the preparing line for the 33 s the 2015 Mac's compiles take, and on a Mac with the cache
  warm, for one turn of the main run loop.
- `--snapshot-of visualizer` and `--snapshot-of tuning` wait for the flock to attach after
  their fixed 1 s, then take the still; if it didn't attach they fail with an error, so a
  snapshot never succeeds showing the preparing line.
- Keys pressed while the window shows the preparing line are dropped: there is no view to take
  them yet.
- Drawing sooner, with the plain steer pipeline first and the other 15 compiled alongside it,
  is the next step: `FlockPipelines` is built whole on the queue, and that step splits it.

## Proof

`VisualizerWindowTests` drive the window with a pipeline source the test finishes. A window
whose source hasn't finished comes back with no view and the preparing line, and attaches the
view, as the window's content and first responder, when the source finishes (fails with the
view not put in the window). Closing the window before the source finishes leaves no view
after it does (fails with the close not cancelling `opening`). A source that throws leaves its
error's text in the window (fails with the error not shown). Two callers of `Cache.built`
while its compile is held get the same pipelines from one compile (fails with a caller during
the compile starting its own). The snapshot doesn't finish while the source hasn't, and fails
when it throws (fails with the snapshot not awaiting `opening`). The window's older tests, which need the view, await `opening`
before they read it. The 2015 Mac's stall wasn't measured when this landed: the
owner checks it.
