# 0483. The new levers default to 1

- **Date:** 2026-12-20
- **Status:** accepted

## Context

Seventeen levers landed at 0 for the owner to try (rule 2): Flash Travel, Bound Outline,
Swimmers Join, Form Variety, Flock Order, Density Drag, and the director's Pulse, Acid Rise,
Swell, Space, Crash, Moment, Rhythm, Turn, Tom and Clap, Arc and Entrance answers. He ran them
all at 1 through the tuning panel's Raise the New Levers action, took round 7's snapshots so
(plan entry 4), and on 2026-12-20 said: "lets set levers to 1 as the default, and we will
continue refining the behavior as we move forward."

## Decision

Each of the seventeen defaults to 1, the top of its range. At 0 each still gives the old
picture exactly (rule 2), so tests that pin the old picture or a lever's 0 set it to 0
themselves, and a test of another feature that measures it alone holds them at 0 in its own
setup. Tests that guard what the default picture must keep (no collapse, no fog, no white
core, the clump line, legibility, the frame's passes) run at the new defaults unchanged. The
Raise the New Levers action is removed: the defaults do what it did.

Flash Travel's level and Swimmers Join's strength now ease toward the director's aim at a
third of `Director.fastestSpans` a second: at 1 their wander's phase, drawn anew per track,
stepped them at a change of track, and they jumped from none on the director's first frame
(rule 4; `aNewTrackSnapsNoValue`, `theDirectorStartsFromThePanelsValues`). At 0 each is still
none at once.

Staying off: Populations (on hold, the owner, 2026-12-19), Local Order (Flock Order moves it),
`VoiceHold.onTheMix` and `SpectrumSplit.inTheMap` (deleted on 2026-12-23, ADR 0463).

## Alternatives considered

- **Keep them at 0 and the action** — rejected: the owner runs them at 1 and wants that as the
  first-run look; the fixes round 7 asks for are the director's (plan entry 4), not lower
  defaults.
- **Lower a lever that makes a guard fail** — not done: the start's jump scaled with the lever
  and passed only under 0.03, so the two levers ease instead.

## Consequences

Every lever sits at 1. At the new defaults the cell-wall foam a busy main part broke (ADR 0470)
is back: `aBusyMainPartBreaksTheCellFoam` reads 0.37 against 0.08, 0.36 from Flock Order alone
and 0.16 from Density Drag alone; it is left failing for the owner's refining. So is `theBeatComingBackLiftsThePictureWithinABeat`
(the kick lifts 0.27, not 0.3), which passes with Answer Budget (ADR 0482) at 0. Tests of other
steer terms hold Density Drag and Flock Order at 0 (`holdFlockLevers`, in `silenceSwarm`).
The default frame now encodes the flash's field, the bound's outline, the forms' variety and
the swimmers' join every frame, which costs frame time at 2,000,000 particles. The director's
moved rows grow by the levers that it moves only when they are over 0.
