# 0471. The reverb and the crash, read and answered

- **Date:** 2026-12-20
- **Status:** accepted
- **Default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture.

## Context

Plan entry 17 queued two new readings of the sound, each behind a lever at 0: space over time
(start by wiring the reverb to how long trails and afterglow last) and more drum kinds (the
crash and the cymbal swell first). Nothing outside `Analysis` read the deep map's
`reverbSeconds`, and nothing read a crash: the trackers hear a kick, a snare and the hats.

## Decision

**Space Answer** (default 0). `DeepMap.reverbSeconds` and its confidence become `package`.
`SpaceAnswer` reads the reverb as wetness, -1 to 1: 0 at 0.8 s, whole wet at 2.5 s, whole dry
at 0.3 s, by octaves, times the confidence's smooth step over 0.2 to 0.6. Times the lever, eased
over a bar, it scales the streaks' length, the slow trails' length and the speed trails end
at by up to 0.7 octaves each way, each clamped to its range. The map holds the reverb once per
track, so the answer is per track: a dry verse opening into a wet chorus doesn't show yet.
Since 2026-12-22 the map holds its course too and the answer reads the part
([ADR 0506](0506-echoes-sweeps-and-the-reverb-by-part.md)).

**Crash Answer** (default 0). No tracker read a cymbal, so `CymbalReading` reads one from the
live bands, before the director eases them. A crash: the highs (3.3 kHz up) at least 0.25 and
the mids at least 0.1 over their resting level, which sits under the hits, and at 0.35 s the
highs' lowest since the peak still holds 0.6 of the rise; the map's `cymbal` score at that
second moves the 0.6 by up to 0.15 either way. It rings while the highs hold a tenth of the
rise, its level following them down. A swell: the highs' floor climbing 0.04 to 0.5 a second,
whole after 3 s. `CrashAnswer` lifts the light up to 1.6 times and the whiteness by 0.25 and
throws the body out through the build's release (`BuildRise.release`, each particle its own
strength, never one sheet), at a quarter of a drop's, the larger of it and a drop's; a swell
raises the hats' sparkle's light up to 2.5 times. No camera move.

## Alternatives considered

- **A reverb per section stored in the map** — rejected for now: stored maps have one shape,
  and a new field remakes every map.
- **A live reverb from the bands' fall after a hit** — not tried: the analyzer's 0.3 s release
  hides any tail under about 0.7 s, so it would only tell wet from very wet.
- **The hits' own afterglow** (the sparkle's and the wave's fades) — left: they are the
  renderer's constants, and this slice stays in `Choreography`.
- **A crash from the hat tracker's hits** — rejected: a hat and a crash both rise in the highs;
  only the decay tells them apart, and the bands carry it.
- **A force on the outer shell alone** — not built: a new steer pass and a GPU proof; the
  release's per-particle throw was already there.

## Consequences

- On a hard track the streaks often sit at their longest already, so a wet one lengthens
  them little there; the slow trails and the dry side show more.
- A crash is answered 0.35 s after it strikes, so the light comes late on a drop's hit;
  the drop's own burst covers that hit.
- A swell under 16th hats may not read: the floor follows the troughs between them.
- Toms and the clap are left for later. The constants are set on generated maps and
  features only; unchecked on real tracks.

## Amendment, 2026-12-22: a cymbal swell winds the body up (plan entry 4a)

The swell answered by light alone. It now raises the orbs' spin up to 1.8 times, a force that
falls off with a particle's distance from an orb, so the body winds up unevenly, and the
streaks up to 1.6 times, which give way to a build's own. The sparkle's gain falls from 2.5 to
1.75 times and the whiteness from 0.15 to 0.05. The crash is as it was: its release throws the
body out, and Drum Verbs decides whether it keeps its light. The constants are guesses.

## Amendment, 2026-12-22: a crash on a section's first beat (plan entry 18)

A crash within half a beat of a section's first beat in the map marks an arrival: its release is
half a drop's instead of a quarter, coming in from the quarter over 0.1 s and following the
crash's ring down. Its light and white are the same, as the owner wants fewer flashes. A crash
anywhere else, and every crash with no map, is as it was. The half and the 0.1 s are guesses.

**Not done: the outer particles thrown more than the core.** The shaders take the release as one
number, and the throw gives each particle its strength by its own number and place, not by how
far out it is. The build's rise pulls the outer ones in the harder, the opposite; the escaping
strands take the outer ones alone but are a look's slow showing, not an answer. It needs the
throw's free lane (`FlockUniforms.release.z`) and a line in `releaseThrow`.

## Amendment, 2026-12-22: a crash while an earlier one rings (plan entry 18)

A ringing crash hid the next for up to 8 s, so one in the bar before a section hid the section's
own. The highs' level under the hits is now followed while a crash rings, and an onset 0.12 over
it is judged as at rest: mids too, and 0.6 of its rise still held at 0.35 s, with the peak at
least 0.7 of the ringing crash's rise. A ride's hits leave the level so high that the next barely
rises, or have fallen back by 0.35 s; a hat raises no mids. A section's own crash then marks the
arrival as any does.

So a run of crashes is no run of flashes, a crash over another takes half its light and white, or
as much as the ringing one still had, and its release whole; Answer Budget still sizes both. A
crash's level now only falls until another is judged: before, each hat or snare over it lifted
the light again. The 0.12, the 0.7 and the half are guesses.

## Amendment, 2026-12-22: a crash throws the outer shell (plan entry 18)

The release went through the whole body, so a crash swelled it a little and read as a small
drop. A release now has a reach, `Direction.releaseReach`: 1 for the whole body, which is every
other release's and bit for bit the old one, and 0.2 of the radius for a crash's, on Drum Verbs'
throw too. `release.z` holds the distance from the bound's centre the shell starts at, off the
body's measured reach, and a pass of its own after the steer (`ReleaseShell`) throws the shell
while such a release runs, the steer only letting it past the top speed. Scaling the throw in
the steer was tried first and moved the rounding of a whole body's release. The shell eases in
with depth, moved in and out by three low waves round the body and by each particle's own
number, and is pushed 3.4 times as hard as a whole body at the same release, since the bound
holds the skin where the core has room. The crash's release now comes in over 0.05 s.

Where two releases meet, the larger decides the reach (`Direction.letOut`), and it deepens as
the other comes near, so one passing the other never jumps it. The pass took 0.16 to 0.2 ms at
2M on the primary Mac, only while a crash rings. On stills the spray shows from 0.3 s and hangs
past 1.6 s, plainly on the cells, and faintly on a dim sphere, whose thrown particles are few
and dark. The 0.2, the push, the waves and the 0.05 s are guesses.

Amended 2026-12-23, again: a mix that starts at once out of silence, its highs staying up, read
as a crash for up to 8 s, which the shell made plain. A crash struck out of silence (both
levels under 0.1, which takes in a very quiet break) now fades
between 0.5 and 1.5 s.
