# 0299. The beat clock's eased handover

- **Date:** 2026-12-12
- **Status:** accepted
- **Amends:** ADR 0274 (99v0b), ADR 0249 (the director following the map's grid)

## Context

Phase 99, build-order item 14, 99v0b. Rule 4 says everything eases, a track change included.
Every value the director takes from the song's map already eased when the map arrived (the
intensity's range over `Intensity.settleSeconds`, the character over
`TrackCharacter.mappedSeconds`) except the beat clock. `BeatClock.follow` wrote the grid's count,
phase and beat length at once. A map that comes after the live clock has counted beats, the usual
case for a track mapped on the spot, and a deep map whose grid differs from the first part's,
moved the phase by up to half a beat in one frame: a beat came early, late or twice, and every
value timed by the beat (the kick, the accents, the comeback) moved with it.

It was worse than the clock alone: a new plan's first step reports `sought`, since it has no
position before, so the director told the clock the music had jumped when it hadn't.

## Decision

**The clock hands over.** Following a grid, `follow` now takes the step's seconds. It hands
over when it takes a grid after counting beats of its own, or a grid whose beat differs by more
than 1% or whose count moved more than a quarter of a beat past what the step explains (another
map's grid). The count takes the grid's numbers at once: that moves no beat on screen, and the
bars and phrases have to be the grid's. The phase is where it would have been had nothing
changed, and the difference from the grid's phase, wrapped to under half a beat, eases out over
`handoverBeats`, 4 of the grid's beats, by a smoothstep; the beat length eases from the old to
the grid's in the same way. A phase off by half a beat then runs at most 0.19 of a beat a beat
fast or slow, so no beat begins twice and none is skipped.

**What still jumps.** A seek, since the music did. A clock that has begun no beat, since it has
shown nothing to ease from: a stored map at the track's first frame is taken at once. The
plan's first step is no longer a seek to the clock (`SongPlan.Step.first`); it still is to the
plan, which has no position to carry.

**The other way.** Leaving a grid for its own count (the map turned off in the panel, a position
gone), the clock counts on from the phase and beat length the grid left, as it did before; a
test now holds that.

## Alternatives considered

- **A separate shown phase beside the clock's.** Every reader of the clock (the count, the bars,
  the trackers, the readout) would have had to choose one; the handover inside the clock keeps
  one beat for all of them.
- **Easing over time rather than the grid's beats.** The grid's beats are what the handover is
  measured in, and they keep it the same length in bars at any tempo.
- **Easing the count too.** Sliding the count by whole beats over the handover would begin or
  skip a beat for each, the very jump this removes.

## Consequences

- `BeatClockTests`: a grid taken from the live count and from another grid moves the phase less
  than 0.01 of a beat a frame past its beat (120 fps) and the beat length less than 1 ms a frame;
  a seek and a fresh clock take the grid at once; leaving a grid carries the phase and tempo on.
  `SongPlanTests.aMapArrivingMidSongEasesTheBeatIn` holds the same through the director, with
  the map handed over 6 s in.
- For a bar after a map arrives mid-track the clock's beats sit between the live ones and the
  grid's. The kick nudge (`gridNudge`) still works on the grid's beat underneath.
- No stored data changes.
