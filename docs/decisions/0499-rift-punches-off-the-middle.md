# 0499. Rift punches off the middle

- **Date:** 2026-12-21
- **Status:** accepted; a piano alone moves its notes' own places instead, [ADR 0593](0593-what-the-music-has-little-else-of-leads.md)

## Context

Phase 99, plan entry 4m, round 9. The owner, at peakgabber 2:05: "the driving synth sound just
punches holes through the middle of the frame, and i don't like that. hole punching should be
done in interesting ways where its not just the middle - like breaking up various parts of the
structure, creating big holes in areas that drift apart, hitting and exciting particles in such
... unique rifts, not just consistent circles"; at Eastman 2:08, "the piano holes are punched in
the middle".

What punches them is the piano's notes in the steer (`PianoFormShaders.pianoNotes`), which a
synth lead reaches too: its notes glint while one voice carries the track (ADR 0432) or the
piano detector hears it. A note's place is its key's on `PitchMap`'s diagonal, moved a little
(ADR 0450), on the plane through the flock's centre facing the camera, so a middle key sits at
the frame's middle. The glint pushes every particle away from the line of sight through that
place, along the whole depth of the body: a round tunnel through the middle. The punch answer
(ADR 0441) throws a plume out along the normal round the same line, a round crater. The other
forces centred on a point are the kick's thump and waves, from the body's centre (a drum, not a
note), and an orb's onset kick and shell, round each orb on its path (ADR 0244), round but not
the middle; they are left as they are.

## Decision

**Rift Punches** (the director group, 0 to 1, default 1). At 1 the steer drops the glint's and
the punch's pushes, behind a branch on `FlockUniforms.riftPunch.x`; their light stays. Each note
that would glint or punch opens a rift instead (`RiftPunches`, a stream of the track's seed
`^ 0x0499A1F7`):

- **Its place**: 0.35 to 0.85 body radii from the centre across the frame (drawn as a square
  root, so most lie far out), up to half a radius toward or away from the eye, turned at least
  60° round the frame's middle from the last rift. A note within 0.12 s of the last strengthens
  that rift instead.
- **Its shape**: a spine, a line of half length 0.2 to 0.5 radii on a drawn axis, bent at its
  middle by 0.15 to 0.6 of that; particles within a width of 0.07 to 0.13 radii are pushed away
  from it. A pass after the steer (`RiftPunchShaders`) tears the width and the push with a
  noise of place (0.4 to 1.6 of the width), leaves out 0.7 of the push along each particle's
  own flow, so the opening stretches along the flow, and gives each particle 0.6 to 1.4 of it by
  its number. What the punch reaches is struck a little (0.5), so its top speed lifts.
- **Its course**: the push rises over 0.08 s and eases out over 0.3 to 0.6 s. A rift drifts
  apart with a chance of 0.1 after a quick note to 0.5 after a gap of 1.5 s, two at most at
  once: it keeps 0.1 to 0.25 of the push, easing away over 2 to 6 bars, while its width eases to
  2.5 times.

At 0 the director steps nothing, the lane and the rifts are 0, the branch keeps the old pushes
and the pass doesn't run: the steer is the tip's (`LeverZeroPassesTests`, the pinned hash).

## Alternatives considered

- **Move the note's place off the middle and keep the glint** — rejected: still a round tunnel
  through the whole body along the line of sight, a consistent circle.
- **A rift on every mid onset (the synth's attack)** — rejected: on hard music every snare and
  stab would open a new hole where there was none. The rifts replace the notes' punches one for
  one.
- **The rift inside the steer** — rejected: new arithmetic there moved its rounding even by
  exactly 1 (ADR 0378); a pass of its own leaves the steer whole.
- **Change the orbs' onset kick** — left: its holes are round but at the orbs, not the middle,
  and the owner named the notes.

## Consequences

The glint's lit place on the frame stays where the key puts it while the hole opens elsewhere;
since 2026-12-22, with Flash Travel over 0, the note's light is a chain from the rift's edge
instead ([ADR 0460](0460-a-flash-that-travels.md)).
The constants are guesses; judge stills on peakgabber 2:05 and Eastman 2:08. Swimmers keep a
glint's push of their own (ADR 0440).
