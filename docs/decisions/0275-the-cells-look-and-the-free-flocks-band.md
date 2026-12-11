# 0275. The cells look and the band on the free flock's time

- **Date:** 2026-12-10
- **Status:** accepted

## Context

The free flock, with no shape and no force of its own, used to gather into cells: dense clumps
that stream off with tails, which the owner calls sperm-like. In moderation they were the
flock's best emergent form; overwhelming, a frame of nothing else, they were its worst. By
phase 99 they were gone: a free look showed an even haze.

Bisected with renders of one calm track under a fixed shells look, the cells last show at
a913bfa1 and are gone at a399375f. Between them 934a7703 made the swarm's noise a turning
heading at 14 top speeds a second, and a399375f made the director's swarm values the markers
(ADR 0259). With the calm mood's noise of 1.6 the free flock sits past the order to disorder
transition, so no clump lives long enough to stream. The noise is deliberate, and with Swarm
Jitter at 0.15 the cells come back at once.

The free looks' time was also unbounded. Over the corpus's 25 tracks the free looks took 12.7%
of the time, but none at all of seven tracks, and 88% of one whose phrase cuts never change
the formation, with a single stretch of 394 s.

## Decision

### The cells look

`Formation.cells` is a free look like the shells or the field: no shape, no force. What it sets
is the conditions the cells come from (`CellsLook`): the settling density, the swarm's escaping
cells, its alignment, its noise, the Speed Spread and the streaks' frames. Each is a range,
not a value. Each showing draws a place on two axes from the director's seed and wanders round
it over half a minute: size, from many small cells to few large ones, sets the settling density
and the trail; form, from barely forming to streaming, sets the escape and the alignment up and
the noise and the Speed Spread down. Each value the look holds (`CellsLook.shown`) moves at
most a tenth of its range a second, and the look's own weight comes in at a tenth a second.
What it lays over the frame is the frame's value mixed toward the look's by that weight, so it
moves faster than either, up to about a fifth of the range a second where the frame's value
lies inside the range: the orchestrated densities, which must never jump (ADR 0267), still
don't. It is picked three times as often in a calm part or a breakdown, where its slow cells
belong most. Picked in the panel, it draws its showing on the step it comes in, as the
director's pick does.

Nothing in the app reads Reduce Motion for the flock, in any look: the cells look does as the
others do.

### The band

`FreeTime` counts each track's time in the free looks, the cells among them, and in the cells.
Time a macro-event or a field takeover hides (`Director.takenOver`) counts toward no share and
no stretch, since the look isn't what shows: a stretch that a takeover hides half of goes on
for as long again after it.
The free looks keep to 15 to 35% of a track, with no stretch over 60 s; the cells look to 5 to
15%, with none over 45 s. A change waits for a phrase's downbeat, and a share moves on while it
waits, so the director steers for a narrower aim inside each band, 18 to 32% and 7 to 12%. It
works through the mechanisms the looks already have, not beside them:

- **The picks.** A share under its aim leaves only the looks that raise it, one over it only the
  others; the cells weigh four times as much under their aim, and at least as much as all the
  other looks of the pick together, since four times their weight among twenty formations was
  one pick in seven. While the cells' share is under its aim, the other free looks leave it its
  room: past the free looks' aim less the cells', 25%, they aren't picked, where they had
  filled the aim and kept the cells out with it. A showing must fit: where the track's length
  is known and a showing of 20 s would take the cells past 12% of it, as on a track under
  about three minutes, the cells aren't picked and no change is forced for their share. Where
  the band would leave no choice at all, the picks go without it.
- **A change of its own.** A stretch that would pass its cap before the next phrase, or a share
  out of its aim once the look has held 20 s, changes the formation on a phrase's downbeat, after
  the hold floor and before a section's planned change. The next phrase is taken to run as long
  as the last did, or the phrase's beats at the clock's tempo if longer: a clock that hasn't
  locked keeps 120 BPM while it counts beats more slowly. A phrase can still run longer than
  the last, so on any beat a stretch within two beats of its cap changes too. It never picks a takeover, which
  belongs to a drop. A takeover ends on its own, and a formation the panel fixes is never
  changed.
- **The calm drift.** On a calm track a share out of its aim waits for the drift instead of
  cutting in, so the calm look's slow fades keep; the drift then comes as soon as the last fade
  allows and changes the formation. With a formation the panel fixes, no share is out of its
  aim: the drift keeps its hold and changes the other axes, where forcing it to a formation
  the panel then held changed nothing every fade.

### The lattice of knots

A dense, slow free flock packed itself into a lattice of knots, one a grid cell, which the cells
look would have made common. The density grid moves a fraction of a cell each step to undo it
(ADR 0277).

## Consequences

- Over the 30 tracks' timelines (`./scripts/visualizer-corpus timeline`), counting only the
  time no macro-event or field takeover hides (taken from the director's log, so a takeover's
  fade-out counts as shown), the free looks, the cells among them, take 24.1% of the time,
  every track between 17 and 34%; before the band, 12.7% of all the time, from none to 88%.
  The cells look took 7.0%: 19 tracks between 5 and 15%, three short ones over it (17, 18
  and 26%), three under it (0.6 to 4.6%) and four with none. The four had none because the
  cells were a pick in seven where the free looks' share was in its aim, and none at all
  where it was over, which the other free looks filled first: on track 14 three picks
  limited to the free looks all came up ribbons, and the free share then stayed over its aim.
  The three over it are 100 to 137 s long, where any showing is over 15%. With the picks
  above it takes 7.8%: 25 tracks between 5 and 15% (one at 15.3% by the log's count of hidden
  time, which counts a takeover's fade-out as shown), the three short ones none, and track 15
  at 4.98%. The free looks take 24.7%, every track between 18.5 and 35.6%. No cells stretch
  passes 45 s (the longest 40 s); the longest free stretch is 60.5 s by the log's count.
- On generated calm, hard, sectioned and dropping tracks the band holds on both seeds tried:
  free 19 to 31%, cells 0 to 13%, the longest free stretch 42 s and cells stretch 42 s.
- The frame's contrast in a cells showing is a little over a free look's, 1.90 to 1.72 at the
  median for 65,536 particles held on calm music, and 1.7 to 2.0 at 300k on a calm track:
  the 2.5 the brief asked for is not reached, and the moderate reference still the cells
  look aims for measures 1.4. The contrast counts clumps across a coarse grid of the frame and
  doesn't tell a cell's head and tail from a patch of haze.

- The section physics test fixes the shells, since the cells look sets the swarm's noise in
  place of the breakdown's.
- The cells look's ranges were set by renders of one calm track at 300k particles; the corpus's
  stills under `.build/emergent/cells/` are the check against the moderate reference.
