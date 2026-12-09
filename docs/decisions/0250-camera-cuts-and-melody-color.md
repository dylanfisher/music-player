# 0250. Camera cuts and melody to color

- **Date:** 2026-12-09
- **Status:** accepted

## Context

Phase 99j. The owner wants the camera to cut, as a film does, beside its slow drift, and some
of the color to follow the tune: "just one parameter that is sometimes in play, not all the
time". Before this the camera only orbited, pushed and drifted, every move eased, and the hue
followed the orbs and a slow wander, never the music's notes.

## Decision

### Camera cuts

`CameraCuts`, a part of the director, gives the renderer an angle added to the orbit, a share
of the way to looking down, a factor on the camera's distance, and whether the camera cut this
frame.

- **Who cuts.** Music the looks already cut for on phrases (hardness past the middle of
  `LookDirector.hardCuts`) and that isn't calm. Calm and moderate music never cuts; it swings
  in and out by 12% over 90 s instead. The weight between the two eases over 10 s as the
  character changes, and a cut's height and distance ease back once it stops cutting.
- **Where.** Only on a phrase's downbeat or the start of the map's section, in one frame, to
  another side (a third to two thirds of the way around), most often level and sometimes up to
  0.6 of the way to above, at 0.7 to 1.3 times the directed distance. With the map, a section's
  start cuts at Camera Cuts' chance (0.5 by default) and a phrase inside one at half that, so
  sections are preferred. Between cuts the camera closes in by a quarter over 30 s, eased out.
- **Bursts.** A burst already moves the picture: its scatter, a new look and, for a drop, the
  beat punch on the kick. A cut beside it would read as two events in one frame, so no cut lands
  on a frame that bursts, within 8 beats after a burst, or while the flock gathers for a planned
  event (its preparation over 0.05), which also drops a drop's first beat. The beat's camera
  punch, a narrowing of the field of view on the kick, is untouched: a cut changes the distance
  and side, never the field of view, so the two don't stack into a zoom.
- **Size.** A particle is drawn as a one-pixel line, or a sprite, whose width comes from the
  panel's values alone (ADR 0247); a cut changes the view only, so no particle is drawn larger
  or softer. The scene's running trail and the slow trails were drawn from the old camera, so
  both start over on a cut, or the old picture would fade through the new one.
- **Its own randomness.** The cuts draw from a generator seeded by the track, apart from the
  director's, so turning them on or off doesn't change which looks a track gets.
- **One parameter**, Camera Cuts, 0 to 1: the chance a section's start cuts. 0 turns the cuts
  and the pushes off, leaving the drift alone.

### Melody to color

- **The note.** The live analysis already makes a 1024-point spectrum each hop; it now also
  folds the spectrum's peaks from 200 Hz to 2 kHz into the 12 pitch classes, each class its
  share, smoothed as the bands are (`LiveFeatures.pitchClasses`). No second FFT. At 44.1 kHz a
  bin is 43 Hz, wider than a semitone below about 700 Hz, so each peak's frequency is placed by
  a parabola through its log power and its neighbors', and its power split between the two
  classes it falls between. Only peaks count, so noise spreads evenly. The audio thread is
  untouched: the analysis runs on the display's thread.
- **The confidence** is how far the strongest class stands over the mean of the other eleven:
  0 at 2.5 times, whole at 6, eased over 0.5 s. A held sine reads far over 6, white noise about
  1.5 to 2.5.
- **The hue** glides to the note's over 0.3 s, along the shorter way around the wheel, and
  follows only a note at least 0.2 clear, so noise leaves it where it was.
- **The palette** is a new one, `melody`: mono's black and white, its few saturated particles
  in the note's hue, and their streaks drawn long as mono's tracers are. The black-and-white
  majority is untouched. The director never picks it at random (its weight is 0); `Melody`
  brings it in once the confidence has held over 0.5 for 4 s, and no sooner after the last time
  than Melody Color allows (6 an hour by default, 0 never), and takes it out, back to the
  palette it replaced, once the confidence has stayed under 0.3 for 2 s or after 60 s. A palette
  the panel fixes keeps it out.
- **The order.** Both orders were tried on "Breathe". Its confident notes were C most of the
  time (703 of 969 tenths of a second over 0.5), then D sharp, C sharp and F: a held tone
  and the notes a semitone or two beside it, not a tune moving around the wheel. By fifths C
  and C sharp sit opposite, so the wavering would swing the hue across the wheel; by
  semitones they stay in one family. Semitones is the default; fifths stays a choice, Melody
  Hue Order, since it costs a line.
- **Off by default.** The hue follows the strongest held tone, which on "Breathe" is a drone
  more than its tune, and on "Powder Fog" the confidence stayed over 0.5 for 76% of the time,
  its pads. It is built and tuned, but Melody Color defaults to 0; at 6 an hour the palette
  was in use 3% of "Breathe" (once), 1.7% of the Liebing track (once), 8.1% of "Powder Fog"
  (three times) and 0.4% of "untitled12" (once).
- **Cuts and comets.** A comet moves the picture as a burst does, so a cut never lands on
  one either; the first Liebing run had a cut on its 0:21.1 comet.

## Consequences

- With Camera Cuts at 0.5 the Liebing track cut 14 times in 8 minutes, none on its bursts at
  0:16.8 and 5:08.3; "Breathe", "Powder Fog" and "untitled12" never cut. Liebing's bursts and
  "Breathe"'s top speed (p50 0.47) are as before.
- Cuts were judged from the timeline and the charts, not watched: how a cut reads at 120 fps
  on the owner's screen is still to be seen.
- A pitch class from a 1024-point spectrum is coarse below about 400 Hz; a melody to follow
  would want a longer window, which the live analysis doesn't have.
