# 0457. Populations with places of their own

- **Date:** 2026-12-19
- **Status:** accepted behind its lever (Populations, 0 by default); the owner decides whether
  it stays
- **Builds on:** [0259](0259-emergent-swarm-physics-and-macro-events.md) (the species),
  [0279](0279-the-maps-voice-drum-and-bass-layers.md) (the map's layers)

## Context

Plan item 28: particles that belong to a part of the sound. Two spikes
(`spike/populations`, `spike/populations-2`) tried it on the three species. The first set
who chases whom from the map's bass, voice and drums over the species' density-slope force:
one cloud in three tints, apart at most 0.30 of the species' spread, because a slope over a
64-cube grid moves a particle a few cells against forces that treat every species alike. The
second gave each population a centre the director moves, and a pull toward it: two or three
bodies wherever two or more layers play, apart 1.0 to 2.4. But gathered hard they read as
neat tinted balls, and a silent population sat where it was (Award Tour: still 1.0 apart 6 s
after the bass and drums left).

## Decision

Build the second spike's places, softened, behind Populations:

- **The music's rules** (`Populations.Places`): the bass's centre turns once in 50 s, 0.5
  from the body's centre; the drums' trails it round the turn at touching distance while both
  play and swings wide without the bass; the voice's stands apart and lifted while it sings;
  one layer alone is one body. A centre follows its aim over 2.5 s at most 0.25 a second, and
  wanders 0.12 about it on slow sines.
- **Soft bodies** (`placePull` in `populationField`): a pull of 4 (was 6) with a soft core of
  0.65 (was 0.45), easing to 40% over the next 1.5 cores, so a body has a loose halo, not a
  rim. The place a cell is drawn to is bent by up to 0.4 by slow sines of the cell's place,
  the grip varies by up to 80% from place to place, and it eases by up to 60% near another
  playing population's centre, so bodies are lobed, edges ragged and particles pass into a
  neighbour.
- **A silent population rejoins**: its centre goes to the playing ones' at up to three times
  a playing centre's speed, and it is drawn there at half the pull times their presence.
- **Light**: a silent population's light 0.7 (was 0.5), the bass's and voice's shares of the
  hits' glow 0.7 and 0.5 (were 0.5 and 0.25).
- **The director** sets every value from the layers' eased presence each frame, and the panel
  row's marker shows the share it gives (the lever given way to a takeover, a macro-event or
  a drop's move). The shape constants (pull, core, bend, grip, lag, turn) are fixed: they are
  the style's temperament, for item 25's genes, not the music's.
- **Weight 0**: the kernel runs only at a share above 0, and the steer pass is untouched but
  for the light's branch, which the spike had. `PopulationsHash` at 0 matches the phase tip
  (580818e4) bit for bit, director off and on.

## Alternatives considered

- **The density chase alone** (first spike): a colour effect, not groups.
- **A per-particle share of belonging**: needs a line in the steer pass's species force, which
  changed the old path's rounding wherever it went; spatial variation in the kernel gives the
  unevenness without it.
- **Per-population shares of the hits' pushes**: not built, for the same reason; only a
  steer-pass variant (a function constant) could keep 0 bit for bit.
- **Giving way to a field form**: the first spike did, and the populations were rarely seen.

## Consequences

Stills on Billie Jean and Award Tour (500k, Formation pinned to Field): where the spike drew
round, hard-edged balls the bodies are folded sheets and lobed clouds with soft halos; one
body pressed against the bound still reads round. Billie Jean's mean lit share is 0.544
against 0.566 at 0 (the spike's 0.531): the fall comes from the bodies gathering, which
covers fewer cells as they part, not from the light. Softer bodies cost parting: bass and
drums alone are 0.12 to 0.19 apart (the spike's 0.74 to 0.89); with three layers 1.6 to 1.7.

The species' own cost (ADR 0259, about +0.96 ms mean at 2M) runs wherever layers play with
the lever up, not only in busy main parts. Left: bass and drums alone part weakly where the
flock is held broad; the per-population pushes; the shape constants as genes (item 25).
