# 0509. A body that divides into pieces and swimmers

- **Date:** 2026-12-22
- **Status:** accepted

## Context

Plan entries 4e and 4l, round 9. The owner, on peakgabber at 2:57: a large cell that could "split
up slowly/naturally into multiple cells ... potentially subdividing back into the small swimmers";
on Eastman at 2:29, liked: "one form decaying and turning into another slowly and in patches".
The steer pass is at its limit (ADR 0505), so a split may not add to a frame without one.

## Decision

**The director draws a split** (`CellSplit`, Cell split, default 1). On a change of look that has a
compact body (the cells, the sphere, the shells at 0.7, or a mingle out of the cells), from the
track's seed and the count of changes, 20 to 70% by how soft the part is (0.4), how long its
section (0.3, standing in for repetition, which nothing reads) and how long the mingle (0.3). It
runs 8 to 32 bars, more on faster music: a cut across the body's long axis (Bound Outline's), then
one to three across the pieces, each begun before the last is done and none through a middle.

**A pass of its own moves the particles** (`splitParticles`), after the steer and only during a
split, with its lanes in a buffer of its own, so `FlockUniforms` and the steer kernels are
unchanged. All of it is forces (rule 17):

- A cut is the zero of a coordinate bent by three low waves and a noise of place. Particles beside
  it are pushed away from it, less with distance, each by a number of its own, and speed back
  through it is bled. The cut opens as a dissolve over the noise, so it advances in patches.
- Each piece holds itself: its thin outskirts climb the density gradient averaged over a piece's
  size (`SelfHeldField`, made only while needed). A gathering split widens that
  look to the body, which draws the pieces together.
- The last one or two pieces cut are the smallest. The particles next in the swimmers' order
  (`Swimmers.pick`) drift into them and the others out, so when the share rises those pieces are
  what goes.

**The swimmers' share keeps one owner.** The split gives `SwimmerShowing` the share it hands over,
20 to 45% of the cloud, and the showing lays it on the swimmers and the framing.

At 0 nothing is drawn, no field is made and no pass runs.

## Alternatives considered

- **The cells look's own scale, falling in patches** rejected: its values are one number for the
  whole flock, and making them vary by place needs a term in the steer kernel.
- **The bound's parts** (`FormBody.Frame.apart`) rejected: they assign particles by number, so the
  body fades into two instead of dividing, at an even size.
- **A noise potential the flock runs down** rejected: many small clumps at once, no one division.
- **A term in the lean kernels' idle groups** rejected: a split's frame would take the whole kernel.

## Consequences

- At 2M on the M5 Max a step costs 0.27 ms more during a split (the steer's encoder 1.44 to 1.68
  ms, the held field 0.03) and nothing outside one. Not measured on the second Mac.
- A split makes a cells frame wider, so the two tests of one whole tight body hold it at 0.
- Far from a narrow cut the distance over its width is large, and Metal's fast `tanh` overflows to
  NaN there, so it is clamped first (`theFlockStaysFiniteThroughASplit`).
- A change of look can end a split early: the cells hold 20 to 45 s and a split takes 25 to 60.
  Its forces then ease out over 4 s, and the swimmers go home at 5% of the flock a second.
- Guessed, unjudged live: the chances, the offsets, the pushes and the share handed over.
