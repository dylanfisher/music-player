# 0322. The stereo sides as a force

- **Date:** 2026-12-13
- **Status:** accepted

## Context

ADR 0320 put the stereo image on the picture through the orbs' lean and the spread; its stills
showed the analysis reading the hats' side but no lean the eye could see: one orb in four
carries the high group, and it leans a third of its path. Rule 17 has a particle move only by
a force in the steer pass.

## Decision

**Each band group's particles are pushed toward its pan, along the screen.** `FlockStereoShaders`
puts each particle, by its own number, in one of the three band groups the analysis reads a pan
of, a third each, and pushes it along the camera's right by 14 flock radii a second squared
times its group's pan: against the formation's pull at its default, 40/s², about a third of a
radius at a hard pan. A mix wider than a usual master's (width over 0.15) pulls the flock's two
sides apart along the same line, each particle away from the middle by a push that levels off a radius out
(`tanh` of its distance along the camera's right over the sphere's radius), twice the width
over 0.15 times the pan's push, at most the pan's push. Both through the steer pass; nothing is
drawn or offset.

**`StereoVisuals` eases the image, the lever scales it there.** Each group's pan eased over
0.5 s and the width over 2 s, as the lean and the spread are, faded in with the track, times
the panel's Stereo pulls the sides (`stereoSides`, 0 to 1, default 0, below), on
`Direction.stereoSides`; the renderer leaves the two uniform lanes, `stereoSides` and
`stereoPan`, at 0 when it is 0, and the steer pass then skips the force, so a mono mix, or the
lever at 0, is the old frame to the bit.

**Stills** (`.build/item16/round2/stereo-*.png`, on above off). On the widest mix read
(Ed Rush's Mystery Machine, 23: width 0.3 to 0.65 over its first 40 s, the high group panned
−0.7) the frame on goes nearly black at 20 and 36 s while the frame off shows its sparse field:
the force empties the picture. The first version pulled the sides apart by a spring that grew
with the distance, which runs away where no formation holds the flock; the push that levels off
(above, in `fixed/`) still leaves the frames nearly black. On the most mono read (Caspa's
Louder, 06: width 0.01 from 55 s, 0.17 at 30 s with the low group at −0.46) on and off look the
same at 30 and 70 s. So the force doesn't read where it should and harms the picture where it
acts, and is left at 0 by default, not tuned: one round of stills (rule of the phase). The
picture at 0 is the old one to the bit. Why a wide mix's frame darkens (the field's light per
cell falling as it thins, or the flock leaving the camera's framing) isn't read here.

## Consequences

- Test: `StereoVisualsTests.theSidesPullTheFlockTowardThePanAndAt0ChangeNothing` (on the GPU,
  through the director: a wide mix panned left moves the flock left along the camera's right;
  at 0 every particle is where a mono mix puts it, to the bit); fails with the force left out of
  the steer pass. `theStereoImageReachesTheOrbsAndTheSpread` sets the new lever to 0 with the
  other two, as its claim (the levers at 0 give the mono frame) asks.
- The uniforms grow by two lanes.
