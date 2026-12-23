# 0423. A frame journal names a long frame's cause

- **Date:** 2026-12-16
- **Status:** accepted

## Context

The owner: "i am seeing some songs have big frame drops for periods of 2-3 seconds at some
points, intermittently. i see this on a variety of songs, and can't tell what the cause is."
The stats line and the tuning panel's chart show that frames were slow, not why, and by the time
the owner opens the panel the stall is over. A snapshot (ADR 0410) records the conditions at one
frame the owner picked, not the seconds before a stall.

## Decision

**The frames keep a journal of their last seconds, and a long frame dumps the last 3 s of it**
(`FrameJournal`, `FrameLog`, in `Sources/Core/Choreography/FrameJournal.swift`; fed by
`FlockFrames`).

- **The ring.** 1,024 entries, about 5 s of frames at 120 a second and the events between them,
  allocated once; a frame costs one store. A frame entry holds the interval since the frame
  before, its CPU time from its start to its commit, its wait for `nextDrawable`, the GPU time
  the last completed handler reported, the density field's thinning, the particle count, the
  headroom and how many times the look had changed. The GPU time is read from the sample the
  frame already takes for `FrameStats`, so the journal adds no lock.
- **The events,** stored as they happen on the frames' thread: a look change, with the look's
  formation and palette; a map or its layers arriving, with the time `useMap`/`useLayers` took;
  a screen change and whether the display link restarted (ADR 0422), posted from main; a
  thinning step; a rebuild for a new particle count; the tile lists growing; a capture; and the
  steer kernels' ready and failed counts when they change, read every 30 frames, since that read
  takes the pipelines' lock.
- **The trigger.** A frame whose interval is longer than 3 of the screen's intervals asks for a
  dump of the entries of the last 3 s, at most once each 5 s, so a stall of 2 to 3 s gives one
  dump from its first long frame and the next from inside it if it runs on. The first frame
  after the window was hidden or closed isn't timed.
- **The dump** is copied out of the ring on the frames' thread, the only allocation, once per
  5 s at most, and written by `FrameLog` on a utility queue: to the unified log at notice,
  public (it holds look names and numbers, no paths or tags), and in a development build, the
  one that keeps snapshots, appended to `visualizer-frames.log` in the development folder,
  beside `visualizer-snapshots/`. The file is opened to append and never rewritten, like the
  marks (ADR 0274); AGENTS.md's Boundaries name it.

The unified log (category `Choreography`) and the file show each dump: a line per entry, its
time before the long frame in seconds, so what came just before the stall is at the bottom.
A frame's line reads `frame <interval> ms, own cpu <ms>, wait <ms>, gpu <ms>, own gpu <ms>,
in flight <n>, thinning <n>, <count> particles, headroom <h>, look <n>`; own cpu is the CPU time
less the drawable wait (amended 2026-12-19: the line printed the CPU time with the wait in it,
which read as a CPU stall when the frame was waiting on the screen or the GPU).

Amended 2026-12-19, again: `gpu`, the span `gpuEndTime - gpuStartTime`, counts the time a frame
sat behind the one before when frames overlap (the app commits without waiting); `own gpu` is
the end less the later of the start and the frame before's end, and `in flight` the frames on
the GPU at its commit, itself among them. Snapshots have them as `gpuOwnMilliseconds` and
`inFlight` in `frame.conditions`.

Amended 2026-12-21: a density count that reads nothing, 0 or not a number while the flock plays,
journals what it read, the last step's seconds, the steer kernel, the mingle's share, the
particles, the thinning and the screen changes, and dumps once at its onset (`EmptyCountWatch`);
a frame's command buffer that ends in an error journals what the GPU said and dumps too, both
under the long frame's 5 s limit (peakgabber 4:58, a black frame with an empty grid).

Amended 2026-12-22: particles that aren't finite after a step, which the splat counts and the
next step puts back where they were (`FiniteFlock`), journal how many and dump at their onset
(`LostWatch`), under the same limit: the repair must not hide the force that lost them. The
repair is a pass of its own, which runs no thread while none is lost, because the same test in
the steer kernel moved the rounding of every particle's step.

Amended 2026-12-22, again: a sound value with no number, NaN or infinite, is replaced by the last
finite frame's where the features enter (`AudioShaping`, `LiveFeatures.mend`), before the
director's or the renderer's followers can keep it for good; a bad drum hit or echo's repeat is
none, not the last one struck again. A frame interval that isn't finite counts as the screen's
(`VisualizerModel.step`); one under 0 was a step of 0 already. Either is journaled by name and
dumped at its onset (`MendedWatch`), under the same limit.

Amended 2026-12-22, a third time: a loss of particles names what it had (`LostSteps`). The
frames keep what the last 8 steps gave the shaders on the CPU (the uniforms, orbs, shocks and
comets), a copy a step, read only at a loss. With the loss the journal records how many of the
drawn were lost, the steer kernel, the last density count's occupancy or that it was not a
number, each lane that wasn't finite by its field's name with its last finite value, or that
every lane was finite, and the seconds since the last rebuild, thinning change, new look, track
change, seek and pause. Track changes, seeks, pauses and resumes are now events of their own,
with no name of anything played. Not covered: the lanes the passes after the steer bind of
their own (split, cannon, hard forms, form variety), and a loss within 5 s of another dump is
in the file only if a later dump reaches it.

Amended 2026-12-23, after the first full review found the lines one frame off:

- **A frame's line is the whole frame.** It is recorded when the next frame starts, so its
  interval runs from its own start and stands beside the CPU and the wait that filled it. What
  happened during it, a map or a look, stands above it. Before, the interval was the time since
  the frame before, and the cause of a long one was a line up.
- **The CPU by part:** the live analysis, the director's step, the uniforms and the encoding, and
  the rest; then the wait, what main posted (`inputs`, a map or its layers among it) and the idle
  time until the next tick. They add up to the interval.
- **When the screen had it.** `addPresentedHandler` gives each drawable's `presentedTime`, which
  "returns 0 if a frame has not been presented or has been skipped" (`MTLDrawable.h`); it is kept
  by `drawableID` in `GPUTimes` and taken under the lock the GPU's sample already takes. A line
  says when its frame was shown, from its start, how long the one before had been up, and
  whether the screen skipped it.
- **The dump waits 0.1 s** after the long frame, so the frames then in flight have reached the
  screen and those that caught up are in it. Frames that stop write it at once.
- **The heading** has the look, the look it eases from, the refresh rate, the slowest an
  adaptive display goes, and whether the window fills the screen.
- **Fewer lines.** Frames within 0.25 s of the long one, after it, or long themselves have a line
  each. The rest share one a second at most, broken by each event: mean and worst of each time,
  how many were late (over 1.5 refreshes) and how many the screen skipped. What they drew with
  is printed when it changes. A dump of 3 s was about 40 KB and is about 9. The file isn't
  rewritten: its older dumps keep the old lines.

The frames' thread stores one entry a frame, as before. It makes one block more, which Metal
needs to call back.

## Consequences

The next time the owner sees a stall, the cause is in the file without a snapshot or a
reproduction: a map taken on the frames' thread, a link restart, a thinning step, a rebuild, a
kernel compiled, or nothing of the frames' own, which points at the GPU (the GPU and CPU times)
or the system (a long drawable wait with short frames).

`FrameJournalTests` covers the ring, the trigger at 3 intervals, the rate limit, the dump's
reach and wording, and the file only growing; each test fails under a named mutation (no rate
limit, a trigger at one interval, a dump of the whole ring, a file opened to truncate).
`FlockFramesTests` holds a frame's drawable back 60 ms and reads the wait on the long line.
