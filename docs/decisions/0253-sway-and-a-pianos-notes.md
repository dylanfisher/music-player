# 0253. The picture sways, and a piano's notes

- **Date:** 2026-12-09
- **Status:** accepted; the sway is superseded by rule 17 (plan, phase 99; recorded in
  [0292](0292-the-kick-as-forces.md)): it moved the composed frame, and it was removed on
  2026-12-12 with the sleeping flock's sway that `IdleSleep` added to it. A piano's notes stand.

## Context

Phase 99n. The owner asked for the whole drawing to "sometimes move or sway", if it costs
little, and for something to be done with the piano keys of a solo piano track ("C U Soon").
The slow trails live in screen space (ADR 0248, 0252), in their own texture or the rasterizer's
planes, so a camera move alone would leave them behind.

## Decision

### Sway

- **Where.** The last pass reads each pixel from the composed frame turned, moved and zoomed
  about its center (`Sway.swift`, `FlockUniforms.sway`), the nearest pixel, so a one-pixel line
  stays one pixel and nothing is resampled into the trails' accumulators: the flock, the scene
  and the trails are drawn as before and move as one picture. Rejected: moving what the trail
  planes hold each frame, which resamples them every frame (blurs the lines with a filter, or
  steps them with the nearest pixel) and needs a second accumulator to gather from; and moving
  the camera, which leaves the trails behind.
- **Edges.** The zoom is just enough that every pixel shown comes from inside the frame drawn,
  from the turn and drift of the moment, with the breath on top; a test checks no pixel reads
  past the edge.
- **How much.** `Ambience` drifts up to 2% of the half frame on each axis, turns up to 1.5° and
  breathes in up to 3%, each a sine of its own period (31 to 67 s for calm music). Music that
  isn't calm sways 1.8 times faster and 0.35 as far. A wanderer of its own, not scaled by the
  drift's depth, holds it still for stretches. Sway, 0 to 2, 1 by default; 0 off.
- **Cost.** `FlockPerfTests` at 2M, 3456×2234, M1 Max, mean GPU a frame: calm 7.31 ms without,
  7.29 with (the tone pass 0.75 to 0.76); hard 7.34 to 7.35. Inside noise, far under the 0.3 ms
  allowed.

### A piano's notes

**Measured first.** The live analysis's 1024-point spectrum is 43 Hz a bin, wider than a
semitone under 700 Hz, and "C U Soon" plays mostly in octaves 3 and 4. So `StruckNotes` adds a
4096-point spectrum every 512 samples (vDSP, on the display's thread with the rest of the
analysis, never the audio thread): a note is a spectral peak 9 dB over the same bins 4 hops
before, within 20 dB of the loudest peak, 15 dB over the bins 3 to 6 away (so a drum's shallow
peaks strike nothing), at most 4 a hop. A rise a semitone from, or a partial's step over, a
note just struck is folded into it; two rises that are neighboring partials of a key already
ringing strike that key, since a note an octave or a twelfth over a ringing one barely rises at
its fundamental. Six hops on, once the note fills the window, its key is read again from its
peak; at the rise it is a semitone out about half the time. Each note is followed: its strength
is its level on a 30 dB scale under the loudest recent note, falling as it decays.

- **The notes.** On "C U Soon", 2.24 notes a second. From 30 to 45 s, 26 of 29 notes had a peak
  within 30 cents of their key standing within 20 dB of the strongest in a 16384-point spectrum
  centered 50 ms after them; the three that didn't were C3s at strength 0.25 or under. Notes
  are reported 40 to 80 ms after the strike. This checks that a note found is there, not that
  every note struck was found; a note whose fundamental and partials all ring already from
  earlier notes is missed.
- **The confidence** is the product of three eased gates over the last 6 s: notes a second (in
  from 1 to 2, out from 6 to 10), the share of notes 3 dB down 0.4 s after their peak (0.6 to
  0.8), and how closely their pitches keep one tuning, the length of the mean of their offsets
  from the nearest key as unit vectors (0.3 to 0.6). Over the tracks, per 6 s, with the
  detector before its two last rules (the fundamental read from two partials, and a fundamental
  struck after its partial taking its place), "C U Soon" read 1.5 to 3.6 notes a second, 0.79
  to 0.96 decaying, tuning 0.64 to 0.91; "Breathe" 10 to 19 notes a second; the Liebing track
  tuning 0.06 to 0.32, its drums' "notes" all decaying; "Powder Fog" 0.25 to 0.62 decaying;
  "untitled12" 0.19 notes a second. The gates were set on these same five tracks.
- **Confidence over each track** (p10 / p50 / p90, share over 0.5): "C U Soon" 0.43 / 0.95 /
  1.00, 88%; "Powder Fog" 0 / 0 / 0.03, 0%; "Breathe" 0 / 0 / 0, max 0.40; Liebing 0 / 0 /
  0.04, 1 to 2%, its sparse intro from 0:12 to 0:23; "untitled12" 0 throughout.
- **Cost.** In a release build on the M1 Max, 30.8 ms over 46 s of audio, 0.067% of a core
  (1.5% in a debug build), against the tap's budget of 4%.

**The notes held, so they act.** `PianoKeys`, in the director, takes the analysis's last four
notes once the confidence has held over 0.5 for 2 s, and lets them go once it has stayed under
0.3 for 2 s, easing over 1 s, as the melody palette is gated. Each note is a glint at its key's
place on the frame, low keys left and high right across 85% of it, each key at a height of its
own (a fixed scramble, so a key always glints in one place), unprojected onto the plane through
the flock's center facing the camera. The steer pass makes the particles within about 0.12
units of the line of sight through that place up to 1 + 16 × strength² times as bright and a
little whiter, and pushes them gently away from it, so the flock parts and lights where a key
is struck and the trails carry the light on; it fades as the note decays. A ball around the
place, tried first, lit too few of the particles in a frame lit mostly by slow trails to show;
the column lights everything drawn at that place. No overlay is drawn. The light goes through
the last pass's ceiling on white like any other (ADR 0252). Piano Notes, 0 to 2, 1 by default;
0 off.

## Consequences

- "C U Soon" at 2M, 1920×1080, every frame drawn: 682 notes, glints on 86% of the track, the
  near-white share p50 0.117, p95 0.151, max 0.165, against 0.117 / 0.154 / 0.163 with Piano
  Notes at 0: the ceiling holds. Stills with the notes on and off at the same moments in
  `.build/visualizer-track/c-u-soon` and `c-u-soon-notes-off`: at 33.3 s, 0.17 s after F5, the
  frame around F5's place is about 30% brighter than with the notes off, and the flock is
  parted where A5 was struck 0.44 s before. The rest of the two frames differs too, since every
  push changes the flock's path from then on.
- The glints' GPU cost, at 2M, 3456×2234: the steer pass 0.61 ms before this phase, 0.67 to
  0.71 with the notes' loop and none lit, 0.71 to 0.74 with four lit; the frame's mean 7.28 to
  7.39 ms, inside 8.33.
- Liebing's intro reads as piano-like for about 15 s, and its plucked notes glint there.
- Not seen: how the sway and the glints read in motion on the owner's screen; the stills show
  single frames only.
