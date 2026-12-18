# 0439. A change of look comes in slowly

- **Date:** 2026-12-17
- **Status:** accepted; the floor's values decided by its builder for the owner to overrule
- **Amends:** [0281](0281-mingling-two-looks-in-one-flock.md) (Look Mingle is unchanged; this eases the changes
  it leaves out)

## Context

Phase 99, item 23. The owner, 2026-12-17, on Kaikki Hyvin at 3:21.3: "when a scene changes
phrases/looks it is often too quickly changed, even with easing on between the looks. in
the first few frames of change the scene looks drsastically different, rather than slowly
easing between". The snapshot's look came at 197.7 s for a section, sheets to nova, triad
to heading, over 2.03 s.

The "easing on between the looks" is Look Mingle (`mingleBars`, 8 bars): it mingles only a
change that marks no boundary. A section, a drop and a burst change over the director's
own ease, 4 beats longer on calm music and half on hard (`Director.lookEase`), on a
smoothstep, which is half done at half time.

Ten changes on four corpus tracks (17, 34, 39, 40; a section, a phrase share, a drop, the
owner's own reproduced from the panel), rendered at 60 fps with the cast off through
`LookEaseRun` (`VISUALIZER_LOOK_EASE`), with every directed value, every uniform and a
coarse 48 by 27 picture each frame, from 2.5 s before to 5 s after. What stepped, largest
first:

1. **A field form's light, at its first frame.** When nova came in, at a weight of 0.003,
   the shader applied the organic treatment's near fade and the field's glow whole: the
   picture's mean light fell from 0.082 to 0.032 in one frame, its coarse step was 23 where
   it runs at 0.7. This is what the owner saw.
2. **The ease's length and start.** On hard music a section's change took 1 s, half of it
   in 0.5 s; the picture's departure 30 frames in was 2 to 4 times its natural one (Higher
   State 125.4: 32 against 9; Kaikki Hyvin 100.8: 33 against 1.8).
3. **A whole figure's framing** (torus knot, Möbius, cymatics, sub-flocks, pillars, hoops):
   its cover and thickness followed the target kind, so they jumped a third to a half of
   their range in a frame when the change left or reached one.
4. **The flow's way along a form**, drawn again at each showing, turned round in a frame.

Values that step at the change but don't step the picture were left: the snare spray's
scheme and size (read when a throw starts), the swimmers' share (read at a shoot), the
section's pulse, the orbs' count and arrangement (which fade over Orb Fade already), the
palette's indices (their share is continuous), the kernel (a specialization of the same
forces) and the swarm's mood (eased).

## Decision

**A floor and a slow start** (`LookEase`). A change of look lasts at least 3 s and 8 beats,
whichever is longer, times the Look Ease lever, and follows a smootherstep, zero in slope
and curvature at its start, so its first fifth moves 6% of the way where smoothstep moved
10%, and its palette with it. Look Ease 0 is the old ease: no floor, smoothstep. 2 doubles
the floor.

**Deliberate cuts stay quick.** `LookEase.keepsLength` exempts a drop's burst
(`.burst`), the drop's move (`.gather` with a cast, from `DropMoves`) and the panel's N
(`.hand`). The comeback's two-beat cap and the camera's planned cuts are untouched; neither
passes through a change of look's length. Everything else is floored: a section, a phrase
cut, a share, a drift, a recall, and the panel's fixed look.

**Light comes in with weight.** The field form's near fade and its glow and organic share
scale with the field's weight (`u.shapeLook.w`), so a form at weight 0.003 is lit as 0.3%
of itself.

**The whole figure's framing and the flow's way ease** in `ShapeOrganic`, the framing over
its view ease, the way over its value ease, from what was shown; with nothing shown before
they start at their aim.

## Consequences

Measured again after, on the same ten changes (coarse step in the first 10 frames; the
departure at 30 frames against the natural 30-frame departure before the change):

| change | step 10, before → after | departure 30, before → after (natural) |
|---|---|---|
| Kaikki Hyvin 197.7, owner's | 2.68 → 0.74 | 24.5 → 5.4 (4.8) |
| Higher State 125.4, section | 1.03 → 0.84 | 32.2 → 14.9 (8.9) |
| Higher State 140.7, section | 0.32 → 0.18 | 8.4 → 2.2 (2.6) |
| Bushido 41.4, share | 2.22 → 2.14 | 10.1 → 6.5 (6.8) |
| Kaikki Hyvin 100.8, section | 0.50 → 0.50 | 32.6 → 27.6 (1.8) |
| Bushido 137.4, drop's burst | 2.89 → 3.48 | 42.5 → 54.8 (2.6), hard on purpose |

The mean light's step in the owner's change fell from 0.050 to 0.0004 a frame. Kaikki
Hyvin 100.8 still departs fast after half a second: the sphere's shape force is strong once
in, and the floor stretches it only from 2 to 4 s. A higher Look Ease slows it further.

Hard music's phrase cuts, quick by design before (half a bar), now take 3 s at least; Look
Ease 0 gives them back. The floor is in seconds and beats both so a slow track's change
isn't shorter than 8 of its beats.

`LookEaseRun` stays as an opt-in measure of a change of look; `LookEaseWiringTests` holds
the light at a field form's first frames.
