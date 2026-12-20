# 0460. A flash that travels

- **Date:** 2026-12-19
- **Status:** accepted, built off by default (Flash travel 0) for the owner to try live

## Context

Round 5, Dutchwallpaper 1:00: "one point in the particles is excited, and that excitement
(brightness, hue, etc) flows through connected particles organically ... each flash has a
unique emergent lighting that trails off". Round 4 liked a colour pulse on Resist 1:32 that
"starts white in the dense centre and radiates out to each particle naturally". Hits Travel
(ADR 0445) moves the kick's push through the body, not its light, and stays at 0.

## Decision

On each kick and snare the director answers, a light starts at the densest cell near the hit
and passes from cell to cell of the 64³ grid, at 48 cells a second, losing a share at each:
97% in a cell at the occupancy density, less in a thinner one (the density's fourth root), none
in a cell under a tenth of it. A dense, connected body carries it across; thin matter lets it
die, so each flash's shape is the body's. A cell's light fades over 0.25 s once the front has
passed, and a cell holds the flash it had for 0.6 s, so a front never runs back. The kick's
flash starts where its wave does; the snare's half a radius out along its sweep's way. The seed
is found as the chain lightning's is (ADR 0266): an atomic max over the cells near the hit, lit
the next step.

It changes light only: a pass after the steer takes each particle's light toward white (up to
0.8, through Heat to Color as a hit's whitening is) and up to 5 times brighter, from at least
a dim level, so a dark particle the flash reaches shows. Its place, velocity and hit alpha are
untouched; the wiring test holds every position equal at 1 and 0.

**The director** (rule 7): the level is the lever times the music's share, whole on hard music
(hardness past 0.75), 0.6 on medium music, falling to none as the calm rises from 0.35 to
0.85, wandering by a fifth over 47 s from the track's seed. The panel row shows it as a marker.

**Levers:** Flash travel, 0 to 1, events group, default 0.

## Alternatives considered

- **The excitation waves' channel** (ADR 0259): its four channels (wave, rest, slime, bolt)
  are all used, and a front there pushes particles. A light-only flash needs its own state.
- **Light in the steer kernel**: even a branch that never runs there moved the compiler's
  rounding (ADR 0378). A pass of its own after the steer, like Ring Spread's, leaves the steer
  kernel as it was.
- **The travelling kick's field** (ADR 0445): it holds distances, made only while Hits Travel
  runs, and has no decay by density; a flash on every hit would keep it running.

## Consequences

- At 0 neither pass runs and the steer kernel is unchanged: a GPU hash of every particle's
  position and light over 400 frames, director on and off (`PopulationsHash`), matched the
  tip's bit for bit.
- Cost while a flash is lit (up to 2 s after a hit, so most of the time on hard music): two
  512² half-float state atlases and a 64³ grid, 6 MB, made the first time; a kernel over the
  grid's 262,144 cells and one over the particles that reads a position and a light and writes
  a light, about 24 bytes a particle.
- Judged once, on `HitStills`' generated kick track at 300,000 particles (the corpus is out
  of a builder's reach): the flash reads as a faint whitening of the dense strands for about
  100 ms after the kick, subtle against the kick's own light. In the 16,384-particle wiring
  test it lights 837 particles more and raises the flock's summed light by 9%, 12 frames on.
- Open: a stronger or longer flash once the owner has seen it live; a hue shift with the
  flash (only brightness and white are built); whether the piano's notes should start one.
