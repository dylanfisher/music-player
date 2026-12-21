# 0493. Escape strands emerge from a field

- **Date:** 2026-12-20
- **Status:** accepted

## Context

ADR 0490 built Escape Strands as two or three drawn curves on one side of the body, at
Ikebana's lengths of 1, 3/4 and 9/16, each holding 2% of the particles by number and springing
them to a place on its curve. The owner, live, on that build: "should not be limited to two or
three. instead, its a emergent property where any number can extend any length. right now, it
looks too forced and not natural/organic/emergent enough (it looks like 2 or 3 random lines
extend out)". The earlier notes still hold: "unique asymmetrical forms", Ikebana, and the camera
frames the body, not the strands. Round 9 asked for more: 2 Towers 1:40, "shoot out far, much
farther ... while still maintaining the majority of the form where it is"; (Equation) 2:28,
"extend pass the frame sometimes"; peakgabber 3:25, "a few whisps" off a compact body; Lucky
Star 4:10, a cellular form "extending far off the page".

## Decision

**A field, not curves.** A showing turns on an escape field over the ways out of the body: the
snare part's two-octave value noise (`SnarePartMask.partNoise`) on the unit way at a drawn
scale, drifting slowly. The drawn share of the ways sets the threshold through the noise's own
quantiles (`SnarePartMask.pieceThreshold`); it rises by up to 0.2 away from a drawn side, so
most strands leave one side, loosely. A particle past half the body's reach (so cells and other
compact forms inside it have strands too) whose way's field stands over its threshold, raised
by up to 0.06 by its own number, is let go: the weight gives back that share of the bound's
spring and the grid's brake, it skips the band, the outline pass and the guard, and it is
pushed out. How far over the threshold the field stands sets the push and the strand's end, up
to the drawn reach at a peak 0.4 of the way to the noise's top; past the end the push fades
and a soft spring holds. So there are as many strands as peaks, none to many, each its own
length, thinning toward its tip. A particle the field moves on from, still past 1.3 of the
reach, stays off the band and the guard and the spring brings it back. A sideways push turned
by a second noise and the flock's own steering bend them.

**The director** (`EscapeStrands`), per change of look from the seeded stream and the part's
suit: 15 to 35% of showings, then the side, the share (0.4% to 8% of the ways), the reach (1 to
6 radii past the edge, so some showings reach well past the frame), both even in their
logarithm, the scale (2.5 to 5 cells per unit way) and the drift (0.015 to 0.05 radians a
second). One course grows, holds and falls back as 0490's did; a new draw waits for the last
to fall back, so no drawn value changes while the weight is above 0. The lever scales the
chance, the reach and the weight.

The uniforms reuse `FlockUniforms.strands`' six lanes (three unused), so the struct keeps its
size. With the weight 0 the steer pass and the outline pass skip it all, bit for bit.

## Alternatives considered

- **More drawn curves** — rejected: still a count of lines placed by hand.
- **A fixed share of the particles by number** — rejected: a particle takes part by where it is
  and what the field there is; its own number only raises its threshold, which caps how much
  of the body leaves without fixing who.
- **A new noise for the field** — rejected: the snare part's value noise and its measured
  quantiles turn a share of the ways into a threshold directly.

## Consequences

- The field's noise is sampled per particle past half the reach in the steer pass, its band
  and guard, and the outline pass, while a field is out; none when it isn't.
- Left: round 9's swimmers among the strands, a later slice; a form smaller than half the
  reach has none. Unjudged live; the edge, lean, jitter, push, bend and spring are guesses.
