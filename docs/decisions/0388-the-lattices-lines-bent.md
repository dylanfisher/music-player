# 0388. The lattice's lines bent

- **Date:** 2026-12-15
- **Status:** accepted

## Context

Quality round 1 confirmed a finding: on hard music the lattice reads as a drawn diagram, a
regular grid of dead-straight coloured bars, nearly frozen (28-edrush-full-force at 58 s,
27-edrush-chubrub at 31 s). The owner's rule is organic, not drawn: no obvious diagram-like
formations.

The one-body lattice (ADR 0282) pulls each particle to the nearest line of a cubic grid of a
fixed spacing. The only bend is the unevenness's wave, at most 0.15 of a spacing
(`oneBodyBunch`) and about a dozen spacings long at a quarter of the time's rate, so a line
never curves much. The structure (ADR 0291) stiffens the pull and damps motion across a line,
so on hard music the lines hold still. Giving hard music the whole structure read as a drawn
grid too and failed the soak's order floor, so the fix is not more or less structure.

## Decision

**Each line bends.** In the lattice's branch of `oneBodyFormation`, and only there, the line a
particle is pulled to moves off its even place by a second wave (`oneBodyLatticeBend`): across
the line only, about eight spacings long along it (`oneBodyBendAlong`, 0.8 radians a
spacing), neighbouring lines bent alike but not the same (`oneBodyBendAcross`, 0.5), and
drifting with time. It is a place the pull goes toward, so the particles reach it through the
steer's forces (rule 17); nothing moves them at draw time. It is eased by `tanh` to at most 0.45 of a spacing
(`oneBodyBendReach`), so a line stays inside its own cell and a particle near the cell's edge is
never pulled across it to a line that has left.

**Per showing.** `FormationMeasures` draws `bend`, 0.3 to 0.5 of a spacing, and `drift`, 0.2 to
0.4 radians a second of the slowest of the wave's three parts, last from the structure's own
stream, so the structure and the drag stay as drawn and no other measure moves. The panel's
formation draws neither.

**One lever, Lattice Bend** (`Tune.latticeBend`, the Look group, 0 to 1, default 1), multiplies
the drawn bend. It reaches the kernel as `formBend` (x the bend in spacings, y the drift), all 0
at the lever's 0, where the kernel skips the bend.

The bend's wave length was chosen by stills, with the director on. Of the lattice on
06-caspa-louder at 12 and 30 s and 25-kaito-release-your-body at 40 s: at 1.2 radians a spacing
along and 0.8 across the lines melted into a sponge, the lattice lost; at 0.5 and 0.5 they arc
as strands; at 0.6 of the drawn bend they read as a bowed grid. Then of round 1's moments, 28
at 58 s and 27 at 31 s: at 0.5 along 27's near side was still a ruled grid; at 0.8 along, with
0.35 or 0.5 across, the lines curve and sway, the three families still plain, and 0.5 across
varies them most.

## Alternatives considered

- **Raising the unevenness's bunch** (`oneBodyBunch`): it also moves the sheets' and the columns'
  lines, and its wave is the one that reads as straight.
- **Warping space before the grid is rounded**: a smooth warp of the whole grid bends every line
  with its neighbours, which reads as a curved grid, still a diagram.
- **Less structure on hard music**: ADR 0291 measured the lattice as haze and streaks under
  0.6, and raising `hardGive` is the drawn grid this finding is about.

## Consequences

- `FlockUniforms` grows by 16 B (`formBend`).
- At the lever's 0 the lattice's particles step as before bit for bit, and its lights all but
  bit for bit. Digests of the performance lane's hard state with the lattice held
  (`FlockPerfPicture`, 2M particles) give the old positions, velocities and previous positions
  exactly; of the 8M light channels 60 differ, each by one step of a half float (at most
  0.00098), so the frames' digests differ. Code in the lattice's branch that never runs at the
  lever's 0 moved the compiler's rounding of the light: an `if` round the bend's call, the
  bend in a function of its own, or the whole bent lattice in a branch of its own moved the
  positions too; taking the bend off the particle's offset, behind an `if`, keeps them. The
  calm state, the panel's lattice, is unchanged in every digest. A pinned kernel or a
  function constant would keep the lights too, at the cost of more kernels; not taken here.
- Hard techno, the lattice held (`hardTechnoStaysTightWithoutCollapsing`, 250,000 particles):
  occupancy 0.197 and order 0.337 at the lever's 0, 0.244 and 0.390 at 1; the floors (0.12,
  0.3) and the band's top (0.75) are unchanged.
- Corpus sheets before and after on 27 and 28, round 1's moments and seed: the lit share rises
  0.162 to 0.167 on 27 and 0.302 to 0.313 on 28, the fog 0.070 to 0.082 on 28, the rest within
  a few hundredths; 27's strip at 31 s moves more (its motion trace's top 0.0150 to 0.0213).
  The director's scorecard lines for both tracks are unchanged.
