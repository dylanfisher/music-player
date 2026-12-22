# 0343. The camera's score

- **Date:** 2026-12-13
- **Status:** accepted

## Context

Phase 99, build-order item 15, 99v2e. The score (99v0e, ADRs 0312 to 0314 and 0340) lays the
whole track before it plays: each section's start, its stream, its role in the arc, the section
it returns to, the events and the ending. The camera drew its hard sequences' patterns by their
odds (ADRs 0319, 0342) wherever it was in the track, with the same sizes everywhere, so the
opening cut as busily as the top section and a returning section had nothing of its first
showing.

## Decision

**`CameraPlan` is laid with the score**, in `SongPlan`, from the score alone: one value a map,
the same for the same map, reading and seed. Each section gets a pattern (nil holds: no sequence
starts), the sizes its cuts land on, and whether it ends on a fill. A section's draws come from
its own stream, the score's for the section salted (`CameraPlan.salt`), so a section is laid the
same whatever the sections before it drew.

**From the role, as data** (`CameraPlan.families`): the opening takes every four beats; a section
rising to the top draws among every four beats, jump and ease, and creep; the top among nudge
and flip, stutter and snap, and the fill; a section after the top among jump and ease, creep and
nudge and flip, leaving out the top's own, so a different family follows the peak; the outro
every four beats. A breakdown or a rest holds; a build creeps. The table is keyed on the arc and
the part, not on the rhythm's name: the research's corpus check found rhythm names don't carry it
(`fourOnTheFloor` leads on two tracks).

**Held back, then opened.** Before the top section the cuts land on the full size only; from it
on, on far, full and close (`CameraShot.cutSizes`), as they always did. The medium tier's
rotations draw their shots from the same sizes. A return of a held-back section lands on close.

**Measured, the fix round.** The first version held back to far and full. On Kaito's Release Your
Body (the helix pinned) far read as a dim haze with no form, and the fog figure rose at 34, 38 and
40 s to 0.15, 0.10 and 0.21 against 0 at the tip. Printed at each still, those frames stood at
far or on a creep's arrival easing from far (the move's distance 1.32, 1.10, 1.55; the eye 1.08,
0.90, 1.27), with a sequence running and no hold or let-go push in play: far was the cause. No
measure of a form's share of the frame reaches the cuts at cut time without a new pass, so the
held-back sizes are full alone. After it, the fog figure is 0 at every still but 33 s (0.017).

**A return brings its camera back**: a section the score roots in an earlier one takes that
section's pattern, its sizes a step closer (far to full, full to close).

**Contrast is planned.** A section of 16 bars or more whose next section changes pattern ends on
a fill: a sequence running in its last phrase takes the fill's steps. A breakdown holds, and while
it holds the slow push between cuts (ADR 0256) lets go as it came in, so the camera stands back at
its shot. Measured: with the hold alone the push went on creeping in through the breakdown, and on
`DirectorSurveyTests.theLargestDropIsAnsweredByItsMove` seed 50 lost the cut at 17.4 s that had
put the camera back, so the drop's compression closed to 0.69 of the bar before against the
test's 0.6 (63 of 80 seeds, its bar 64); with the push let go it holds again.

**The ending.** Over a fade the camera pulls out toward far (`CameraShot.Size.far`), as far as
the director has wound down (ADR 0340), eased as that is. After a last chord the camera holds:
no sequence starts.

**What is seeded and what follows the music.** The plan is a function of the score and the seed.
The cuts still follow the music live: the tier (ADR 0317), the cadence's holds (rule 8), the rest
after a sequence and the chance a sequence starts are as before; the plan names only which pattern
a sequence takes, its sizes, a fill or a hold. Each sequence still draws the pattern by its odds
and then takes the plan's, so every other draw is the same as without a plan.

**Without a map** the cuts draw live by the odds, as before.

## Not done

- **The budget for the large moves** (the pass through the flock, the turn over the pole, the roll,
  the lens move, once or twice a song on the top-ranked moments): those moves are rows only
  (`ShotMove`); nothing plays them yet, and the score has no `cameraMove` slots. A budget waits
  on a move to count.
- **A paced move started just before a drop's preparation** can run into the bars before the
  drop: the cuts learn the drop's time only once the preparation starts (`Leads.toDrop`). Not
  seen on the corpus tracks measured below. Fixed 2026-12-22 (ADR 0446's "Done after").
- **The jumps start when the kick enters, the 16ths when the hats do**: the deep map has no layers
  (99v0c).
- **The size of a jump follows the deep map's surprise**: not read, and which size it sets (the
  shot's size, the turn's, or the distance's) is the owner's.
- **A cold stop's hold**: a cut ending lays nothing; a hard track plays to its last beat.
- **Without a map, the same rules live from the section finder**: the live sections have no
  roles.
- **A returning section's mirrored side**: the plan has no opening shot yet; only the size.

## Done after

- **The bar before a drop gets the build's hold**: built by ADR 0365. Hard music's build row
  counts back to the planned drop and holds its last beat, handing the drop's move the frame;
  on other music no move starts once the flock prepares for the drop (rule 8's hold,
  `CameraCuts.preparing`). Measured on 2026-12-19 with `CameraStepsMeasure` on Caspa's Louder
  (drops at 55.0 and 192.4 s) and Daft Punk's One More Time (93.5 s), both medium tier: through
  the two bars before each drop the move layer stands still (no tween, no cut) and the view
  turns only by the look's orbit, 0.018 to 0.027 rad/s mean, p95 0.09 to 0.11.
