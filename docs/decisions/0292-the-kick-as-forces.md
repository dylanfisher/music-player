# 0292. The kick's wave and thump as forces

- **Date:** 2026-12-12
- **Status:** accepted

## Context

Phase 99, item 10, slice 1b. ADR 0286 moved where the flock is drawn on a kick: its wave shifted
each particle in the draw passes (`waveShift`) and its thump scaled the whole drawn flock out from
the center (`u.draw.w`, capped so no particle reached the near plane). The owner compared the
drawn wave with the piano's notes, which push the particles in the steer pass: the notes read as
physics, the wave as a lens. A spike that pushed the particles themselves "is much better", and
the owner made it a rule.

**Rule 17, only forces move a particle** (docs/plan.md, section 99): a particle is drawn where the
simulation has it. Anything that moves the flock is a force in the steer pass, which the flock's
own forces answer. No offset or scale of positions in a draw pass, and no warp of the picture
round a point (a lens, a ripple, a bulge) in any pass. Only the owner breaks it.

## Decision

**The wave is a force.** `FlockWaveShaders.wavePush`, in the steer pass, carries what a front
passes outward at a speed `K · exp(-x²)`, x the distance from the front in widths and
`K = D · pace / √π`, where D is how far the wave carries a particle in all (`waveDepth` times the
size, 0.2 radii at size 1) and pace the front's speed over its width. The acceleration is that
speed's change as the front passes, `2 K · pace · x · exp(-x²)`: out ahead of the front, back in
behind it. A free particle ends D farther out at the speed it had, and the flock's forces bring it
back. The push rises from 0 as the front leaves its start, as the drawn move did. Kick Wave Push
scales it.

**The thump is a force.** `KickPush` turns the thump's share (Thump times the kick weight and the
low orb's eased onset, as before) into an acceleration out from the center in proportion to the
distance, by the share's change a second times Thump Push times `thumpPace` (4 distances a second
at a share of 1): out as the share rises, back as it falls. The near-plane cap goes with the drawn
scale: a particle the push carries past the near plane is clipped there like any other
(`nearW`), and the steer pass's grid edge holds every particle inside the grid.

**The speed limit.** Each push raises the particle's top speed by the speed it adds, times Kick
Speed Allowance, only while it acts: 0 keeps the hard clamp, which takes most of the push; 1 lets
all of it through. No hit is kept, so the raised limit ends with the push.

**Deleted:** `waveShift` and its calls in `streakOf`, `spriteVertex` and `spriteLine`, the drawn
thump (`u.draw.w`, whose lane is now unused) and `thumpShare`'s near-plane cap, the fold cap on the
wave's amplitude (`FlockEvents.waveFold`, which kept the drawn move from folding) and `wavePeak`,
and the spike's Physical Kick toggle. The forces are the only version. The band's glow
(`waveGlow`) stays as ADR 0286 has it.

**The Lens goes.** The Lens diagnostic (Lens, Lens Strength, Reach and Twist) bent the picture
round each orb in the last pass, which rule 17 forbids. It is removed with its uniform; an orb's
drawn reach is capped at `orbDrawnRadii` directly.

**Directed values** (rule 7), each with its panel row, help, marker and ADR 0267 row, moved by
`ParameterOrchestrator` like its neighbours (specs appended last, so every older value keeps its
seeded phase):

| value | range | default | calm | hard | lifts |
|---|---|---|---|---|---|
| Kick Wave Push | 0–4× | 1 | 0.6–1.1× | 0.85–1.55× | build +0.15, drop +0.3, break −0.2 |
| Thump Push | 0–4× | 1 | 0.5–1.15× | 0.82–1.6× | build +0.12, drop +0.28, break −0.18 |
| Kick Speed Allowance | 0–1 | 1 | 0.6–1× | 0.85–1× | break −0.2 |

The defaults are the spike's: one push scale of 1 for both, and the whole added speed let through.

**Kick Wave Speed and Width stay fixed.** The push grows with the front's speed over its width
(its velocity is `D · pace / √π`), so directing either would move how hard the wave pushes as
well as its shape, while hard techno's rings already frame 0.288 against their bound of 0.3. One
round of stills shows the push as a fuller, brighter core and softened rings, not a band that can
be followed from frame to frame, so they give no reason to vary the shape. Item 10's retune
(slice 6) can set them from clips.

**No form needed its push scaled by its hold:** none passed its bound (below).

## Consequences

- At Kick Wave 0 no wave starts, every slot of `kickWaves` is 0, and the push and glow add
  exactly 0. At Kick Wave Push 0 the flock moves bit for bit as with no wave, and at Thump Push 0
  as at Thump 0 (`FlockEventsTests`).
- The wave and thump now change simulated positions, so a seed-pinned test that reads positions
  after a kick may move; the director's draws are unchanged.
- Hard techno's rings (`FlockRendererTests.hardTechnoStaysTightWithoutCollapsing`, 250k, 150 s)
  frame 0.288 with 345 waves started, under the bound of 0.3 (0.293 with the drawn wave, 0.284
  with none, 0.291 on the spike).
- Fog (`MusicLegibilityTests`, bound 0.2): every shape 0.000 on hard music; on calm, wave terrain
  0.093 and landscape 0.139. The sphere, unbounded, reads 0.223 hard and 0.277 calm.
- `HitStills` at 300k, all levers on: kick 0.45, off-beat kick 0.00, snare 0.78, null 0.29 (0.71,
  0.43, 0.81, 0.31 with the drawn versions); the thump alone reads 0.31 (0.45 drawn) and the wave
  alone 0.21. A push builds speed over frames where a drawn shift showed at once, and
  `MotionCurve`'s window ends 100 ms after the hit, so the measure counts less of it; the
  quiet's median rises to 0.0045 (0.0022 all off), since the flock keeps moving after each kick.
  Waves still fire on 41 of 42 kicks (13 off-beat) and 12 snares.
- Stills (12 frames from the kick, on, on with both pushes at 0, and off; 06-caspa-louder and
  25-kaito-release-your-body, the sphere and the rings): with the pushes the core is fuller and
  brighter and the rings softer than with them at 0, but no band can be followed outward across
  the 12 frames at sheet size.
- The steer kernel and the draw paths changed: the soak runs on `mbp2021` before landing.
