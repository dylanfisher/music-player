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
  is the next step: `FlockPipelines` is built whole on the queue, and that step splits it
  (below).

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

## Draw sooner: two stages

With the window open at once, the 2015 Mac still showed the preparing line for about 33 s, 30 of
them the 16 steer specializations. The flock draws its first frames with none of them but the
plain one, so the compile is split in two.

**Stage one** is everything a frame can reach before the director has chosen anything: the
library, the render pipelines, the small compute ones (gradient, count, seed, sort, splat,
swarm, line tiles), and the plain steer kernel. The first look is the ribbons, a free look, and a
mingle or a shape comes only from a choice, so stage one is enough to draw. `FlockPipelines`
compiles it before its init returns, and `Cache.built(_:)` resolves then, so the window attaches
and draws after stage one.

**Stage two** is the other 15 steer kernels: the plain one's mingle twin and the seven other
variants with their twins (`SteerKernel`). The init's last step starts them through Metal's
asynchronous calls, `makeFunction(name:constantValues:completionHandler:)` and then
`makeComputePipelineState(function:completionHandler:)` (macOS 10.12 and 10.11), which hand
them to the system's compiler service, several at once, off every thread of the app.
Each fills a lock-guarded slot in `FlockSteerPipelines` when it is done. They start in the order
that unlocks the most likely picks first (`SteerKernel.ordered`): the plain twin, which a mingle
between two free looks needs, then wave 1's shapes of places, the field forms alone, a field
form beside a shape of places, the audio-reactive shapes, and those beside a field form, each
variant with its twin.

**A frame never waits.** `FlockPipelines.steer(for:)` returns the kernel for the uniforms or nil
while it compiles; the renderer steps with `steerOrPlain(for:)`, the plain kernel in its place.
Only a look the panel fixes can ask for one still compiling, since the director's picks wait for
their kernels; its frames step as a free flock until the kernel is ready. Nothing in the frame
path fails on a missing kernel.

**The director picks only what is ready.** Each frame the renderer copies the set of ready
kernels into `Director.steerReady`, beside `speciesAllowed`, and `changeLook` hands it to
`LookDirector.steerReady`. The choreography side has no Metal: `SteerKernel` is plain data, and
the classification of the uniforms' shapes into a variant moved from `FlockPipelines` into it, so
both sides use the same one. A formation is offered only if every kernel a change from the shapes
now to its shape may need is ready (`SteerKernel.needed`): each pair of the kinds involved, in
either slot, at any weight (a slot of no kind only at 0, since `ShapeMix` drops such entries),
with the field forms' prominence on or off, so no blend, mingle or organic treatment along the way
reaches a kernel not yet there. A free look needs only the plain kernel, and its twin to mingle.
A field form needs the shapes' kernel too, for its frames with the prominence at 0. On a change that mingles, the
twins are needed too; a change that would mingle without its twins ready (one that keeps the
formation, a recall, or a formation the panel fixes) is a plain change over the same seconds. A
recalled formation whose kernels still compile is not recalled; the look keeps its own. With
nothing ready left to offer, the formation stays. A kernel that becomes ready is offered from the
next choice, so nothing jumps.

**A kernel that fails** is logged as an error once, marked failed, and stays out of the ready
set for good, so the director never picks what needs it; it is never compiled again. This is how
the HDR accents fail (ADR 0257). An error line in the window would replace a flock that still
draws everything else.

**The synchronous path** (`forDevice`, for tests and tools) compiles all 16 before it returns and
throws if one fails. Its sets have a cache of their own (2026-12-25): with
the window's, a test whose kernels came from a set still compiling them stepped some frames with
other ones, and two flocks that should match to the bit didn't.

**Determinism.** With no renderer (the director's own tests, corpus runs) `steerReady` is nil
and nothing is filtered. With every kernel ready, the picks and mingles are exactly those of a
director told nothing, for any seed. While kernels compile, a pick depends on which have finished,
which depends on wall-clock compile times, so the picks are not reproducible from the seed: a
formation not yet ready is left out, the draws fall on others, and the director's state (the
current and last formation, the random stream) differs from then on, so the rest of the track's
looks can differ from a run that started with everything ready. On a Mac whose stage two ends
before the director's first choice of formation, the picks are those of before this change.

Rejected: waiting for the twins before the first mingle by compiling them in stage one (2 s on
the 2015 Mac for the plain twin alone, before anything draws); one superset kernel as the
fallback instead of the plain one (it is the slowest, and it would draw a shape the director
did not ask for).

**Proof.** `VisualizerWindowTests.theFlockDrawsWithOnlyThePlainSteerKernel`: pipelines whose
stage two never finishes attach to the window, and a frame with the panel's helix steps with the
plain kernel, the director told only the plain kernel is ready (fails with the renderer not
passing the ready set). `aSteerKernelThatFailsIsReportedOnceAndNeverReady`: a kernel whose
compile fails is reported once, compiled once, and stays out of the ready set however often it
is asked for (fails with a failed kernel counted ready).
`DirectorTests.theDirectorPicksOnlyWhatsCompiled`: with the plain kernel alone, 20 changes of
every kind move among more than two free looks a seed, and pick no shape and mingle none; with
the shapes of places' kernels ready from the next change, those come up and no field form or
audio-reactive shape does (fails with the formations not filtered, and with `needed` counting
a slot of no kind as up, which leaves only the takeover at stage one).
`aFailedShapesKernelLeavesTheLooksThatDontNeedIt`: with the shapes' kernel and its twin failed,
the free looks and the audio-reactive shapes are still picked, and no shape of places or field
form (fails with `needed` counting a slot of no kind as up, which leaves no audio-reactive
shape). `withEveryKernelReadyThePicksAreUnchanged`: on 20 seeds, picks and
mingles with every kernel ready equal those with none told (fails with the sphere's kernels
missing from `SteerKernel.ordered`). The 2015 Mac's time to the first frame wasn't measured
when this landed: the owner measures it, after a new build and again after a relaunch.
