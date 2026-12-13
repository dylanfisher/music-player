# 0287. The jet and the terrains framed as field forms

- **Date:** 2026-12-12
- **Status:** accepted

## Context

The owner's seventeenth note, on the running app: the fountain's jet "still doesn't look at
interesting. needs more big and exciting emergent behavior, like the helix. helix results in big
swirling masses of 3 dimensional space that are really interesting, and the light plays off it
in unique ways. this is fountain, too small, stuck in sphere"; the wave terrain "still looks
like a drawing on top of a field of static ... too small in the center of the frame ... take up
the full field of view, or expand across it, like these other shapes do."

The helix, galaxy, sphere and torus are the field forms (`ShapeKind.organicField`, ADR 0276).
That one flag gave them five things the jet (ADR 0283) and the terrains (ADR 0260, 0282) lacked:

1. **The camera stands in the form's radii** (`ShapeOrganic.View.radii`, 0.35 to 1.5), often
   inside the flock, and the camera floor, which frames the flock's whole bounding ball, gives
   way by the treatment's `follow` (`CameraFloor.outside`). The jet and the terrains kept the
   floor: the flock's ball framed whole on black, its bound's hard wall the grey sphere of the
   owner's screenshot. On top of it `CameraFraming.jets(power:)` pulled the camera back by up to
   1.75 times.
2. **The form grows to 1.15 to 1.6 of its radius** and stands 0.25 to 0.5 radii off the center.
3. **The flock's steering eases to the panel's** (`FlockOrganicMotion`), so the whole flock
   streams as one; the jet's and terrains' free flock kept the director's free steering, the
   "static".
4. The field's wide wells and long reach, which are the field forms' own forces.
5. **The treatment's light** (`organicLight`): the free flock dimmed to 0.08, a focus plane,
   warm and cool tone by the normal's side, beads of their own brightness.

## Decision

**A second flag, `ShapeKind.organicFramed`,** true for the field forms and for the fountain, the
wave terrain and the spectrum landscape, with `ShapeMix.organicFramedWeight` beside
`organicFieldWeight`. The treatment's camera, size, stand and steering read it
(`ShapeOrganic.draw` and `advance`, `FlockOrganicMotion.share`); `organicField` stays the
shader's field path (4 above), so no kernel is added and the jet and terrains keep their own
forces. The three take the `.object` character, so a showing draws the treatment's values from
the seed, moved by the music, as a helix's are.

- **Views of their own.** A terrain is never seen down its axis, where it is a flat map: oblique
  0.2, crossing 0.35, inside 0.45. The jet: oblique 0.25, crossing 0.3, along 0.15 (end-on, the
  disc swirling round the core), inside 0.3. Inside stands at the along view's radii until the
  music is calm, as for the field forms.
- **The stand moves the shape.** The terrains' places and their free flock's stream round the
  disc are worked out from where the treatment stands the form (`organicF`), and so is the jet's
  core, which keeps its own 0.3 radii offset on top.
- **The jet's framing keeps its tilt and loses its pull-back.** `CameraFraming.jets` is the 66°
  tilt alone; the camera's distance is the view's.
- **The light's two traps.** `organicLight` dims every particle whose cover (`hold.organic`) is
  0 as the free flock. The terrains' places set none, so under the treatment each place takes
  its slot's share as its cover. The jet dims its far field to 0.04 itself; under the treatment
  that rises to 1 with the prominence, as `organicLight`'s own dimming comes in, so the two don't
  multiply.
- **A terrain's free flock is lit as a field form's is** (amended 2026-12-12). The terrain's
  field (`oneBodyAround`, ADR 0282) set each free particle's cover to its nearness to the disc,
  whose tail is long: a particle a radius off the plate had 0.6. Off the treatment that cover
  only keeps the particle out of the calm haze's drift, but under it `organicLight` lights a
  particle by its cover, so the flock filling the ball round the terrain took the places' light,
  the pale haze round the terrain in the note-17 stills, and the fog figure of the spectrum
  landscape on hard music rose past the scorecard's 0.2 (0.215 on the M1 Max, 0.237 here).
  Under the treatment the cover now eases, by the ramp the free flock's dimming comes in on, to
  the one a field form's flock takes round its guide: `oneBodyCover` within `oneBodyLitOut`
  radii of the disc, none past it, so the flock away from the plate is the dark free flock
  (`oneBodyAroundCover`). Its nearness still streams and gathers it. Fog, before and after on
  this Mac: landscape hard 0.237 to 0.069, landscape calm 0.087 to 0.050, wave terrain calm
  0.135 to 0.099. The calm haze's drift now reaches the free flock past `oneBodyLitOut`, which
  is dark.
- **So is the jet's** (amended 2026-12-12). `fountainAround` set the same long nearness
  (`fountainReach`, half at 0.45 radii) as the cover; under the treatment it eases to the
  nearness the jet's own light goes by (`fountainLitReach`, half at 0.12). The fountain's fog on
  calm music, 0.198 with the bound at 0.2, falls to 0.082; its free flock still gains 2.0 of
  the untreated twin's light (2.4 before).
- **What else moved the fog.** On the branch that carries dense light (ADR 0285) and the kick
  wave (ADR 0286) as well, each set to 0 alone, by the test's own measure: on hard music the
  kick wave raises it (sphere 0.171 to 0.222, landscape 0.049 to 0.069, after the fix); on calm
  music, where no wave fires, dense light does (fountain 0.185 to 0.198 before the jet's fix,
  wave terrain 0.093 to 0.099). Neither is changed here.

**Decided for the owner by the orchestrator, 2026-12-12** (phase 99 runs without owner waits):

- **These shapes may leave the frame, as the helix does.** The test that held the whole jet in
  the frame's middle half, `FlockMusicShapeTests.theFountainJetStaysInFrame`, is rewritten as
  `theFountainJetIsFramedAsAFieldForm`: with the treatment on (it ran with it off) and the
  oblique view held, the jet's core stays within the frame's middle three quarters and half the
  flock in the frame (measured 0.14 of the half frame and 0.95), and the tenth of the flock out
  along the axis past 1.2 radii stays (measured 0.43), now from where the form stands. The old
  test's bounds, 0.99 of the flock in the frame and 0.9 in its middle half, described the
  pull-back this record removes.
- **A hard ball edge on an oblique view is acceptable for now.** On the outside views the
  bound's wall can still show; `FormBody.softness` is unchanged.

## Alternatives considered

- **Making the jet and the terrains field forms** (`organicField`): they would get the field's
  wells and the shader's field path, which ignore their places and flows; it adds field kinds to
  the kernel family (ADR 0284) and to the kernel-switch test. Kept as the jet's alternative in
  the research note, for a later slice if its body (entrainment, girth, kink) doesn't read.
- **Softening the ball for these showings:** it hides the wall but leaves the shape small and
  centred, the owner's complaint.
- **Keeping the jet's pull-back with a shorter range:** the frame stays a ball seen whole.

## Consequences

- With the treatment off, or the director off with no showing drawn, every uniform is as before:
  `Frame.legacy`'s stand is 0, its prominence 0, and each new line in the shaders is multiplied by
  or gated on them. The director-off legibility and figure tests run with the treatment off and
  are unchanged.
- On calm music, where the director shows the jet and the wave terrain, the camera now stands
  inside or close, the free flock is dark between the lit structure and the calm trails go out
  with the field forms' share (`organicD.w`). `MusicLegibilityTests.eachShapeHasNoFogAndNoWhiteCore`,
  which runs with the director on, reads it for the fountain, wave terrain and landscape on calm
  music.
- With the director off and the treatment on, as the panel runs, a fixed landscape now draws
  the treatment as a fixed helix does. The perf lane's `landscape` state is such a frame, so its
  picture digest and its timing row move.
- The next slices build on this: the terrain's bending (B1) and the jet's entrainment and body
  (A1).
