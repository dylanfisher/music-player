# 0396. The free looks take the Formation Light

- **Date:** 2026-12-15
- **Status:** accepted; amends [0298](0298-the-older-formations-light.md)

## Context

Quality round 1 confirmed on 9 to 10 of 30 tracks a flat, evenly lit ball or disc in one
saturated hue, with no inner structure, held for tens of seconds. 8 of its 14 examples were
free looks (ribbons, shells, cells: no formation's pull and no shape), and most of the rest
were older formations or field forms under a vivid palette.

The free looks got none of the light that gives a body depth. `organicLight` tones, dims and
caps only the particles a field form holds; `formationLit` (ADR 0298) does the same for the
older formations, but `lightFormations` ran only with a formation's pull in the look
(`FlockOneBodyShaders.relights`: `u.form != 0`), and its effect was multiplied by
`formationGray`, which is 0 for a vivid palette of one family with no hit: under the hues or the
duotone even the older formations kept their flat light.

## Decision

- **A free look is relit as a formation is.** `relights` also runs the pass while no formation
  pulls and the shapes hold less than all of the flock (`shapeLook.w < 1`). In the kernel,
  `formationLitShare` scales the relight by the share no shape holds, `1 − shapeLook.w`, so a
  field form or shape coming in takes over from it smoothly and a held particle keeps
  `organicLight`'s light alone at full weight. With a formation's pull in, the share is 1, as
  before.
- **`formationGray` has a floor by the music's level**, `oneBodyGrayFloor` (0.5) times
  `oneBody.y`: on loud music a palette of one family takes up to half the tone by side, half
  the focus-plane dimming and half the crowd's cap. The black and white palettes, mono and the
  melody's, get no floor, by their share in a cross-fade. The grayed frames ADR 0298 measured
  are over the floor already and are unchanged; at silence the floor is 0, so a free flock's
  light under the hues, the tracer or the calm haze's white is the old one to the bit.
- The Formation Light at 0, or the Form and Field lever at 0, keeps the old light to the bit:
  the pass doesn't run. The particles' steps never read the lights, so positions are the same
  at any value.

## Alternatives considered

- **The free looks' light in the steer kernel:** ADR 0298 found the compiler's rounding moves in
  it, and `FlockShaders.swift` is at its line limit.
- **A floor of 1, a vivid palette relit in full:** ADR 0298's first round toned every vivid frame
  by 0.65 and turned greens and violets to yellow and teal; half keeps the palette's hue on the
  lit side and still splits the body.
- **A fixed floor, not by the level** (the first try here): the stills were as good, but it
  toned the calm haze's white particles and its few saturated specks (`FlockLookTests
  .aCalmHazeLeansWhiteWithAFewSaturatedSpecks` found 0.0002 of them saturated, against 0.01 to
  0.09), made the tracer's accented particles brighter than its plain ones, and, through the
  crowd's cap on a thinned splat, pulsed the haze's banks (`StrobeTests
  .aThinnedFieldDoesNotPulseTheFrame`, 0.00126 against 0.001). The flat ball is a loud
  music fault; the calm haze is the owner's look.

## Consequences

- Stills, the same moments and seed before and after (`quality-round-1/fix-flat/before/` and
  `after-A/` in the round's scratchpad), each with its `picture-sheets.txt`: the shells' red
  ball on 24 at 35.2 s turns orange on its lit side and pink-violet on the other; the ribbons'
  disc on 06 at 168.5 s goes from an even lilac-gray to peach on one side and blue on the
  other; the cells' pink carpet on 21 at 58 s gains a coral-to-magenta split. The ribbons'
  orange ball on 20 at 64 s keeps a flat orange top: its light is at the tone curve's top there,
  which the relight doesn't reach.
- Sheet figures, before / after, lit share, fog, white share, dark share, entropy:

  | Track | Lit | Fog | White | Dark | Entropy |
  |---|---|---|---|---|---|
  | 06 | 0.368 / 0.375 | 0.114 / 0.115 | 0.037 / 0.038 | 0.482 / 0.475 | 5.93 / 5.97 |
  | 12 | 0.333 / 0.336 | 0 / 0 | 0.055 / 0.053 | 0.539 / 0.533 | 5.27 / 5.30 |
  | 14 | 0.447 / 0.469 | 0.074 / 0.080 | 0.043 / 0.044 | 0.424 / 0.409 | 6.05 / 6.12 |
  | 20 | 0.415 / 0.418 | 0.147 / 0.146 | 0.045 / 0.045 | 0.413 / 0.411 | 6.30 / 6.32 |
  | 21 | 0.429 / 0.439 | 0.022 / 0.036 | 0.082 / 0.075 | 0.431 / 0.419 | 6.28 / 6.33 |
  | 24 | 0.349 / 0.374 | 0.156 / 0.168 | 0.039 / 0.039 | 0.515 / 0.494 | 5.22 / 5.29 |

  No figure leaves its band; the white share on 12 and 21 was out of it before, on the cut-down
  moments, and falls.
- One more dispatch over the drawn particles while a free look shows; not timed.
- Proof: `OrganicShapeTests.theFormationLightReachesAVividFreeLook` runs the shells on hard
  music under the hues with no layers' gray and no hit's wash, and finds the lights moved from
  a run with the Formation Light at 0 and the positions the same. It fails with `relights`
  back to formations only, and with the floor taken out of `formationGray`.
  `ColorShaderTests.theFormationLightTonesAFreeComplementBySide` finds a free flock in the
  complement warmer on the light's side than on the other (fails, a gap of 0.004 against 0.2,
  with `relights` back to formations only).
- `ColorShaderTests.complementAndTriadSplitTheFlockIntoTwoAndThreeHues` pinned the free flock's
  complement and triad as two and three hues under the default Formation Light, which this
  replaces; it now holds the palettes' own split with the Formation Light at 0, and the test
  above pins the toned one.
