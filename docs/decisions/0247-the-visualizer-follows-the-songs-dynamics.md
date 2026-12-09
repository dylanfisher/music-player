# 0247. The visualizer follows the song's dynamics, and bursts only when it means it

- **Date:** 2026-12-08
- **Status:** accepted

## Context

On 2026-12-08 the owner played real music through the director (ADR 0246): Vapourspace's
"Breathe", which builds and swells over a wide range; a hard Chris Liebing techno remix; TMA3's
ambient "Incandescent Powder Fog". The swells should show far more; bursts came at moments that
made no sense, in quiet and ambient parts too; a burst should be kept for a plain change in the
song and leave the picture in another mode; when the beat comes back the picture must follow
at once; hard techno's kick didn't hit hard enough. They asked for the panel to log what the
director does, explain each parameter and show the values it moves; for up to 5 million
particles and more than four orbs. Later the same day: a long, very ambient track whose tags
say nothing should move "quite a bit slower", and a different particle count must not change a
particle's size, since they like particles that look like one crisp pixel.

Read from the code, a burst fired from four places: one phrase downbeat in six by chance, a
drop, sound after silence, and every 4 s the occupancy stayed under 10%. The last is what burst
an ambient track over and over: ambient music leaves the flock in its ribbons. Intensity moved
only the light, by ±1 stop, and whiteness, and its 3 s smoothing made a returning beat lag.

## Decision

**A burst is earned.** Only two things fire one, and only into intense music, at most once in
32 beats, counted in seconds at the beat's length, since a drop moves the clock's count to a
phrase's downbeat and an unlocked clock counts onsets:

- **A drop**, which by construction ends a breakdown, decided on the frame of its low onset,
  from what is known then: the music before the breakdown was intense (the swell's peak
  outside a breakdown, falling over 16 s and held in one, reached Bursts from Intensity, 0.6),
  on the track's own measure and not in its first 2 s; it had a steady kick, at least 0.4 low
  onsets a beat over the 16 s before the breakdown, so the drop brings back a kick that was
  there; and the track isn't calm (under 0.6). The onset itself has no size to judge, since
  the analysis gives each as 1. A drop that isn't, or comes too soon, is a shock at 0.3 of a
  burst, and the log says so. A phrase's downbeat on or just after a drop's burst has it as
  its event.
- **An entrance**: the fast intensity's mix rising over its trough by Entrance Rise (0.15)
  within about two beats (the trough follows it down at once and up over a beat), into music
  over the same threshold: the beat coming back. Not in the director's or the track's first
  2 s, since switched on mid-song the rise from nothing isn't one, and a track is judged on its
  own measure: its first sound is where the trough starts, so a change of track is no
  entrance.

A phrase's downbeat no longer picks a burst, and picks a comet only over Comets from Intensity
(0.5); so does a surge. Sound after silence is logged and starts the intensity over, but fires
nothing itself. A clumped flock is loosened by a spread of 0.6 that eases in over a second,
holds 6 s and eases out, or when the music is intense by a comet, never a burst. Every burst
names its reason in the log.

**After a burst the picture is usually another one:** the mood changes, never to this one or
the last, with a jump of hue, eased over the burst's scatter time; a change of mood, a burst's
or a section's, counts as the section's change, so a section's downbeat within 32 beats of one
keeps the mood. A mood that changed within the last 4 beats, by a section's downbeat that came
with the burst or just before it, isn't changed again: the burst only stretches that change's
ease to the scatter time, and the hue still jumps.

**Intensity has a fast side** (`Intensity`). Beside the 3 s `value`, `swell` follows the mix
over 1 s and `fast` rises over 0.15 s and falls over 2 s. The dynamics read the swell, and
after a comeback (an entrance or a drop) the fast one, handing back over 4 beats; a mood's ease
then runs in two beats, no faster, so no value moves more than 3 of its spans a second. With the panel's 0.3 s audio smoothing, the fast side is at 0.6 or more
half a beat after the pattern's drop.

**The range is the track's so far.** The lowest and highest are of the 3 s mix, from 6 s after
the first sound (the followers start from it, so none climbs from 0), and never forget; a new
track and sound after 1.5 s of silence start it over: the measuring, but not what is shown,
which eases to the new measure over 2 s, so nothing snaps on a change of track. The sound is
what the level reaches over 0.2 within 0.5 s of leaving the silence: the level the view gives
is smoothed, and a level rising out of silence is still silence until then. Quiet music that
stays under 0.2 ends the silence after the 0.5 s with no cue and goes on being measured, so a
crescendo out of it later doesn't start anything over. While the span is under 0.08 the value
leans on the absolute mix. Every value is then capped by the absolute mix: 0.3 at a mix of 0.38
and under (an ambient track with no onsets and little bass), rising to 1 at 0.62 (the test
pattern's loud part). So the loudest part of a quiet track reads about 0.3 and its picture
stays atmospheric; a quiet track's chorus still reads over its verse.

**Dynamics move the motion.** With -1 at the quietest and 1 at the most intense, eased in with
the drift: Quiet Spreads the Flock (1) makes a quiet part a wide, slow field that fills the
picture, and takes spread away when loud: the full spread holds up to a drive of 0.3, where a
quiet track's loudest part reads, and eases to none by 0.6, over two beats; Intensity to Speed
(1.2 stops) and Intensity to Streak Length (0.6 stops) scale those; Quiet Moves the Camera Back
(0 u: at 0.3 the ambient stand-in was a small ball in the middle of the picture; the camera is
already at its nearest); Quiet Weakens Shocks (0.8) scales the mid and high onset shocks to
0.2 at the quietest; Intensity to Brightness rises to 1.5 stops (range to 3) for a loud part,
and a quiet part dims by a third of it, half a stop, since its wide field's occupancy carries
the light. A part under 0.3 gets no bar shocks. A loud part keeps only a fifth of its mood's
shape: at full intensity the mood is blended 0.8 of the way to the ribbons, since the vortex's
and the shells' attraction and spin and weaker flow, with hard kicks, packed hard techno into a
clump (occupancy near 0). The log notes the intensity going into and out of quiet (0.3)
and loud (0.7), with a margin of 0.05.

**The kick hits.** Kick Hardness (1.5) times the intensity to the power 1.5 (all of the
hardness with the director off) scales the low onset's shocks, with the director on capped
at 0.75 times the hardness over its default of 1.5, since harder shocks packed the flock with
the moods' attraction (a cap of 0.75 alone left Kick Hardness no effect on the shocks past a
drive of about 0.63, and none with the director off, which a review found), the beat's light
pulse, the camera punch and a thump: every particle is drawn Kick Thump (0.05) of its distance farther
from the center, on the low orb's eased onset, in both draw vertices, so it shows on the whole
field at once, costs no steering and leaves the simulation alone. It is held short of the
camera: no particle it draws, at the farthest a particle strays (1.2 radii), crosses the near
plane (0.1 u), whatever the hardness, thump and camera distance, so at the nearest camera
(1.5 u) a full thump is 0.17 and not 0.3.

**A calm track moves slower** (`Calm`). An absolute score, not scaled to the track: the onsets
a second against 4 (0.35), no tempo lock (0.2), the level under 0.55 to 0.8 (0.2) and the low
bands under 0.35 to 0.7 (0.25), followed over 20 s. From 0.5 to 0.9 it slows, by Calm Slows
the Motion (0.6), the top and lowest speed, the flow's speed, the orbs' path speed and spin,
the drift's rate and the camera's orbit: a fully calm track moves at 40%. The pace eases down
over 4 s and comes back within a beat as the fast intensity passes 0.4 to 0.7. The measure
holds while nothing plays, since silence says nothing of the music, and starts over with a new
track or sound after silence, the pace easing to what it then gives. The readout shows it and the log notes it crossing 0.6 and back under 0.5. 99h's track character takes the
measure over.

**A new track** reaches the visualizer as a `VisualizedTrack` (title, artist, genre), which the
App tier makes from the now-playing model's row and the view reads each frame, since a feature
imports no other; the renderer tells the director when it changes. The intensity, the cues and
the calm start over and the log says so.

**The log** (`DirectorLog`) is a ring of 300 lines, each with the time into the track and the
beat: the track, tempo lock and unlock, breakdown start and end, drop, entrance, surge, sound
after silence, each burst and comet with its reason, mood changes, phrase events, unclumps, the
intensity's and the calm's crossings, a particle halving and events fired by hand. Bar accents
and onset shocks stay out. A director switched on again carries the log over. The panel shows
it in a 150-point view above the sections, following the end unless scrolled up, with Copy Log.

**Help and live values.** `Tune.help`, in `TuneHelp.swift`, is the one place each parameter is
explained; a row's question mark shows it in a popover and the row's label and button carry
it as a tooltip. A row the director moves shows an orange marker on its slider and the live
value beside its field, refreshed with the readouts; with the director off they're blank. The
panel widens from 440 to 500 points and is 500 by 799 with everything shown, inside 1440 by
900.

**Particles up to 5 million.** Choices of 3, 4 and 5 million; buffers are made for the count
asked, and one the device refuses is reported in the panel and the last count kept, as before.
The count reaches the shaders as a float, exact to 16 million, and vertex and thread indices
are 32-bit, exact to 4 billion. Past a million the splat takes every n-th particle at n times
the weight, at most a million: the grid blends in half floats, where at 5 million a particle's
weight (0.0066 of the mean) is near the precision of a dense cell's sum (steps of 0.004 at a
density of 6), so it would round wrong or vanish. The particle order comes from a hash, so the
sample is fair.

**A particle's drawn size doesn't follow the count.** 99c lengthened streaks where fewer
particles, or more pixels, fill the picture; now the streak length is Streak Length, capped at
Longest Streak, the sprite radius is Sprite Radius and a line is one pixel, at every count.
Only the light per particle follows the count and the scene's size.

**Orbs: 2 to 8**, from the Orbs parameter (4). The low group gets a quarter of them, at least
one; the high group a quarter, at least one from three orbs up; the mid group the rest, with
two orbs taking mid and high together. A group's bands are split evenly over its orbs, so four
orbs follow the groups as before. The corners come from 400 steps of repulsion on the sphere
from a spiral, turned so the first two sit where the tetrahedron's did: opposite for two, a
triangle for three, a tetrahedron for four. The orbs array holds only the active ones.

## Alternatives considered

- **A range that forgets over 60 s** (ADR 0246) — replaced: the plan asked for the track's
  range, and the absolute cap now keeps a quiet track from reading as intense.
- **The range from the swell or fast mix** — rejected: with no forgetting, the first frame's
  kick set the top for the whole track, and it read low thereafter.
- **A burst once the music after the drop reads intense** — what the first version did, and
  rejected: the fast intensity took up to a beat to clear its threshold, so the burst landed up
  to a beat after the kick. The trade of deciding at the drop: a drop into music that then stays
  quiet bursts anyway, if the music before its breakdown was intense and the onset is big. The
  whole-song map of phase 99i will say what follows a drop and make it exact.
- **A 32-bit float atlas** for the splat at 5 million — rejected: blending into 32-bit float
  targets isn't something every GPU family this runs on is known to support, and sampling also
  keeps the splat's cost at a million's.
- **Polling the track in the director** — the director takes no closures; the renderer
  compares and calls `startTrack`.

## Consequences

GPU time a frame of the pattern at 1,920 by 1,080 on the M1 Max, director on: 5.40 ms mean
(7.12 p95) at 1 million, 9.59 (13.60) at 2, 13.89 (20.19) at 3 and 22.48 (33.23) at 5. Past 2
million it no longer fits 8.3 ms at 120 Hz; at 5 million it fits neither 120 nor 60 Hz, so
halving would cut it within seconds. The tier stays at a million.

How crisp a particle looks on the owner's 6016 by 3384 full screen is decided by the scene cap
more than by the count: the default joined lines are one scene pixel wide, and with the cap on
at 2.3 megapixels the scene is about 2022 by 1137, scaled up about 3 times with the linear
filter, so a line covers about three screen pixels, softly. Nearest upscaling makes it a hard
3-pixel block; the cap off draws one screen pixel. The defaults are unchanged.

On the stand-ins, over 140 s, from the 20th second, before and after the looks of 99g's
review: the ambient flock's occupancy went from 0.37 to 0.73, and the mean brightness of its
stills (linear light, the pictures' mean) from 0.023 to 0.067, its quiet still from a ball 35%
of the picture wide to one 68% wide; hard techno's mean occupancy went from 0.14 to 0.15, the
share of samples under 0.05 from 22% to 1%, and its unclump comets from 7 to 1.

The thresholds were tuned on generated stand-ins only: the test pattern, an ambient one (no
onsets, a level of 0.45 to 0.57) and a hard one (138 BPM, a level of 0.85 to 0.95). The real
tracks' mixes may sit elsewhere on the absolute scale, which only the owner's screen and the
log can show; every threshold is a panel parameter.
