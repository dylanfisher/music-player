# 0298. The older formations' light

- **Date:** 2026-12-13
- **Status:** accepted

## Context

Item 3 of phase 99: "on hard music all four [lattice, sheets, rings, columns] are a blown-out
blob at either lever setting." The owner's reference is the helix, galaxy and sphere under form
and field: masses with depth, light playing off them, hue kept, no white-out.

Stills of 61eb5606, after dense light (ADR 0285) and the structure (ADR 0291), with
`Note17Stills`' shots of the four on 06-caspa-louder at 12 and 30 s and on
25-kaito-release-your-body at 40 s (`.build/item3/before/`, figures in its `stats.tsv`). No
frame is a white plateau any more: the luma white share is at most 0.0004 and the light
ceiling's exposure stays 1. What is left is gray. On 06 at 12 s the lower, nearer half of the
sheets, rings and lattice is a pale gray-white mass (washed-out share 0.090, 0.083 and 0.024,
against the helix's 0.017 at the same moment); on 25 all four are gray, the lattice a pale core.

Measured, with the light's terms switched off one at a time in a probe build:

- On 06 at 12 s the gray is the layers' color (ADR 0258): with only the kick in, `tint.w` is
  0.49, so half of every particle's color goes to one hue nearly gray. With it off the sheets'
  washed-out share falls from 0.087 to 0.002.
- On 25 the palette is the complement, two hues opposite on the wheel, a particle each by its
  own number. On a dense line green and magenta particles add up on the same pixels to gray.
  The hits' wash whitens what is left: with no hit the lattice's white share falls from 0.005 to
  0.
- The heat's wash is small at both moments (`look.z` 0.11 and 0.39, the director's whiteness 0
  and 0.04): turning it off moved neither picture.

The field forms see the same layers and palettes and keep their hue, because `organicLight`
tones each held particle warm on its side toward the light and cool on the other, dims it off a
focus plane and caps a crowded stretch's light. The older formations have none of it, and every
particle of theirs is lit on an element, so the mixed hues add up over the whole frame.

## Decision

**A Formation Light value** (`Tune.formationLight`, the Look group, 0 to 1, default 0.8),
moved by `ParameterOrchestrator` like the other look values: the character sets its range in
full, 1 to 1.25 times the panel's value on hard music (so 0.8 to 1) and 0.25 to 0.5 times on
calm music, whose rings the owner likes as they are, wandering over 150 s. It travels in the
spare lane `shapeLight.w`, so `FlockUniforms` keeps its size.

By it, `formationLit` relights each particle of the older formations under the Form and Field
lever:

- **Toned** as `organicLight` tones a held particle: 0.65 of its color goes to warm toward the
  light (`shapeLight`, off the camera's axis) or cool away, at its own luma. The side comes from
  where the particle lies across the flock, not from its element's face: across a thin line
  the face flips from one particle to the next, and the two tones then add up to gray again,
  the very fault. So neighbours share a hue and a dense element keeps it.
- **Dimmed off a focus plane** through the flock's center, half at a sphere radius off it, so
  the near and far layers part.
- **Capped where it crowds**: its light tops out past 1.5 times the settling density.

At the value's whole the formation is lit as the reference forms are; at 0 the light is the old
one to the bit.

**A pass of its own.** `lightFormations` runs after the steer in the same encoder, only when
the value, the Form and Field lever and a formation's pull are all over 0
(`FlockOneBodyShaders.relights`). Written into the steer kernel behind a uniform test, the code
moved the compiler's rounding of the sheets' light at a value of 0 (the light digests of the
sheets on the synthetic hard and calm music parted from the tree before; positions did not).
Gated by the value alone or with the crowd taken out it still did. In a pass of its own the
steer kernel compiles as before, so the particles' steps are untouched at any value, and its
lights are the tree before's at 0. A struck particle is relit too, after its hit: its flash
keeps its light and takes the tone.

## Alternatives considered

- **Each element's face as the side,** as the field forms' normals are: it flips across a thin
  line and its two tones add up to gray.
- **Turning the layers' gray or the complement off for the formations:** the palettes and the
  layers are the director's color (ADR 0258); changing them for one family of shapes would make
  the formations ignore the music's color the others follow.
- **Per-element hue for the complement and the triad:** it keeps those palettes' hues but
  leaves the layers' gray and gives no depth.
- **In the steer kernel:** the rounding above. A function constant for it would double the 16
  steer kernels the app compiles at launch (ADR 0284).
- **Lower exposure or a softer curve:** the frames are already under the cap; the fault is hue,
  not level.

## Consequences

- Stills before and after, same shots: `.build/item3/before/` and `.build/item3/after/`
  (`sheet.png` puts them side by side, `stats.tsv` holds the figures). On 06 at 12 s the
  washed-out share falls from 0.090 to 0.029 (sheets), 0.083 to 0.027 (rings) and 0.024 to
  0.005 (lattice); the gray masses turn warm on one side and blue on the other. On 25 the sheets'
  and columns' gray turns peach and blue; the rings' core is still pale (washed-out 0.040 before,
  0.052 after, its lit share 0.43 to 0.47: the luma-kept tone raises the brightest channel), and
  the lattice's core still reads pale blue-gray, dimmer. On 06 at 30 s, where the palette was
  already vivid, the tone takes 0.65 of it at the value's whole, so the greens and violets are
  duller and the far side darker.
- On hard music the lattice's, the sheets', the rings' and the columns' particles step bit for
  bit the same at any value (the stepping never reads the lights), so the soak's tightness
  figures do not move: `hardTechnoStaysTightWithoutCollapsing` read rings 0.2876, lattice
  0.2706, sheets 0.2347 and columns 0.2221 against 0.3. With the director drawing frames, the
  ceiling, the occupancy and the focus figure read the new light, so a drawn run can part from
  the old one after the first frames.
- In a look mingle with a formation on one side, the other side's particles are toned too: the
  pass reads `u.form`, not a particle's own share of it.
- One more dispatch over the drawn particles when the formations show; not timed.
