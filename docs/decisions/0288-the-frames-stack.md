# 0288. The frames' stack

- **Date:** 2026-12-12
- **Status:** accepted

## Context

A corpus test crashed on 2026-12-12 with a stack overflow (SIGBUS at the stack guard) under
`Director.onBeat`: Swift Testing ran it on a pool thread with a 512 KB stack. The app draws its
frames the same way: `RenderLoop` (ADR 0278) ran them on a serial dispatch queue, whose threads
have 512 KB too, and the owner runs a debug build every day (`scripts/dev`). An overflow there
is a crash with no message, and every slice adds to those frames.

Measured in a debug build by painting the render thread's stack below the caller and finding
the lowest byte a run of frames overwrote (`StackUse` in `RenderLoopTests`): the first frame
takes 416 KB, a director warmed on a kick 468 KB, and a takeover ended on a phrase's downbeat
while two changes of look still ease (`Director.step`, `onBeat`, `changeLook`,
`LookDirector.change`, the look's shape mix, under `makeUniforms`) 492 KB. On the dispatch
queue's thread, whose `pthread_get_stacksize_np` is 536,576 bytes with its guard, that leaves
44 KB. Painting counts only bytes written, so a frame reserved and not written at the bottom of
the chain can read short by part of that frame.

The debug frames, from the prologues of the objects (`sub sp`; the `mov` comment in a
disassembly shows only the low 16 bits): `Director.step` 189,568 bytes, `Director.onBeat`
119,648, `FlockRenderer.makeUniforms` 115,424, `Director.driveShapes` 52,544,
`FlockFrames.panel` 44,640; `LookDirector.change` 23,328, `Tune.spec` 21,456,
`FlockFrames.frame` 20,544, `Director.changeLook` 18,112. Every frame pays for the first three
whichever branch it takes, since a debug build reserves a slot for each temporary of every
branch. The release frames are a fraction of those: `makeUniforms` 32,928 (`Director.step` is
inlined into it), `FlockEvents.startComet` 31,840, `Director.init` 26,880, `FlockFrames.panel`
25,744, `FlockFrames.frame` 15,376; `onBeat` 8,352.

## Decision

**The frames run on a thread of their own with an 8 MB stack**, the main thread's size.
`RenderLoop` keeps its interface and its order: `FrameQueue`, private to it, is a serial queue
on one `Thread` at user-interactive quality of service. Blocks run one at a time in the order
they were queued, each in its own autorelease pool, since the thread never returns to drain
one. `sync` queues its work and waits on a semaphore, so the work runs on the frames' thread
where a dispatch queue's `sync` ran it on the caller's; nothing in it reads which thread it is
on. A `sync` from the frames' own thread fails a precondition where it would wait forever.
`RenderLoop`'s `deinit` stops the thread once the blocks queued before have run; the thread
holds the queue, and the queue holds the thread weakly, so neither outlives the loop. `sync`
takes a typed throw, so a closure that throws nothing needs no `try`, as with `rethrows`.

The stack is reserved, not committed: pages are touched only as deep as the frames go.

**A test holds half the stack free.** `RenderLoopTests.theDeepestFrameLeavesHalfTheStack`
drives the real loop through the takeover's end above and fails if the frames' thread has less
than half its stack left, or if its stack wasn't read on the thread the frames ran on. Half is
room for the paths the test doesn't reach (`Tune.spec`'s getter on another branch, the panel's
report) and for what the slices to come add, and it fails long before a frame could overflow.
It has no time bound.

**Rejected: shrinking the frames.** The three frames every debug frame pays for come to
425 KB, so halving the use means splitting `Director.step`, `onBeat` and `makeUniforms` into
cold functions, files that other slices change every day; and the next slice would grow them
again. A table for `Tune.spec`'s 217-case switch saves 21 KB on a branch the deepest path
doesn't take. Either may still be worth it for the frame time, not for the stack.

**The tests that step a director or draw a frame run on a 64 MB thread too.** Painted the same
way (a trait that ran each job on a thread of its own), the director tests of `ChoreographyTests`,
which skip `makeUniforms`, reached 495,600 bytes of the pool thread's 512 KB, the renderer tests of
`VisualizerTests` 490,384, and `CorpusSheetsTests`, whose stills crashed twice on 2026-12-12 under
`Tune.spec` (the 21 KB frame was the one that went over), 485,224; the median test that draws a
frame takes 170,000. The pool thread's stack can't be set, so `.largeStack`, from `TestSupport`
(a module only the test targets depend on, since it imports `Testing`), is a suite trait that
runs the test's nonisolated work through a task executor whose every job gets a `Thread` with a
64 MB stack. It is on every suite that steps a `Director` or calls `encodeFrame`;
`TestSupportTests` fails if a test with it runs on a smaller stack. A test on the main actor stays
on main (8 MB), and before macOS 15, which has no task executors, a test runs where it would. A
suite that steps a director and lacks the trait is exposed again at about 500 KB: add it.
