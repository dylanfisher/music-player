# 0246. The visualizer's events, and the director

- **Date:** 2026-12-08
- **Status:** accepted

## Context

On 2026-12-08 the owner sent the settings they liked with the tuning panel (ADR 0245): no
trails, a close camera (distance 1.5, field of view 1.221), joined lines, the hard speed clamp.
They asked for the beat to show without the lens, for something to break the flock up when it
clumps, for the particles to fill the whole picture sometimes "like a field of sand", for
"something like a comet … that smashes into it periodically … and spreads the particles far",
and for the pixels not to stretch at the screen's sides. Their screenshots showed wide bands of
vertical stripes reaching the window's top or bottom edge.

## Decision

### 99e: events the flock can't ignore, and the look the owner tuned

**The smear was the lens.** Rendered with the owner's values, the clip showed the stripes at
the top and bottom; with only the lens switched off they were gone. The last pass bent its
sample past the scene's edge, and the clamped sampler repeated the edge's pixels across the
picture. A sample off the scene is now black. Separately, an orb closer than the near plane got
its radius from a depth clamped to 0.001, so a huge one; it now has no place on the target, and
the last pass neither draws nor bends around it. The line and sprite draws were already safe
near the camera: the hardware clips lines against the near plane, and sprites skip a particle
or tail behind it.

**The owner's values are the defaults** for the flock, the orbs, the particles, the color, the
camera's distance and field of view and the knee, with trails, the lens and the orbs' drawing
off and the hard clamp on. The particle tier, the scene cap, halving and the slow camera orbit
keep their defaults, since they guard a slower Mac.

**Events live in `FlockEvents`**, a value type with no Metal or AppKit, which the renderer owns
as `events`. Its starts are plain methods: `startShock(at:size:)`, `startBurst(size:)`,
`startComet(size:)`; `scatter` reads a burst's loosening. The counts are fixed (6 shocks, 2
comets), so the steer pass's cost per particle is too; a full array replaces the shock with the
least left (its size times the share of its life to come) and the oldest comet. Places and
directions come from a hash of a counter, so a run repeats. The shaders read them as arrays of
float4 structs, written in place each frame so a frame allocates nothing.

- **A shock** is a shell that leaves a point at its speed and widens to its reach, then ends.
  The acceleration at the shell is scaled so its passage adds its kick, in u/s, fading
  linearly with its age. Each rise of an onset (the analysis sets an onset to 1 and decays it,
  so any rise is a new one) starts one at each of its orbs, sized by the rise; the mid and high
  onsets' are scaled by the minor share. A step of zero only notes the onsets, so a pause keeps
  no backlog of beats. S fires one from the low orb by hand.
- **A hit.** The particle keeps the strongest hit it took, fading over the hit time, in the
  spare alpha of its light buffer. A hit raises that particle's top speed (up to 8 times) and
  its light, and whitens it. Raising the limit per particle is what lets an event throw
  particles far under the hard clamp, which would otherwise cut every kick to the top speed in
  the same step, and the limit easing back is what brings them in. Whitening shows a hit where
  the flock is already as bright as SDR goes, where more light changes nothing.
- **The beat** also brightens the picture by the beat pulse and narrows the field of view by
  the camera punch, both on the low orb's onset eased over its attack, so they follow the kick
  without a one-frame jump.
- **A burst** (B) is a shock from a point near the center that reaches across the whole grid,
  with a scatter, 1 at the start and easing to 0 over the scatter time, that acts as spread for
  as long as it lasts and raises the top speed. A first version only removed cohesion, the
  centering pull and the orbs' attraction: with nothing holding the flock and the speed limit
  raised it flew out of the sphere and the occupancy fell to 4%. As a temporary spread it fills
  the sphere instead.
- **A comet** (C) crosses from outside the grid on one side to outside it on the other in its
  crossing time, through a point near the center. Its head and a wake behind it (fading to its
  end) push particles away from its path and drag them along it. Head-only, it passed a point
  in a fifth of a second and its channel didn't show in a still; the wake keeps pushing, so the
  channel opens.

**Spread** (0 to 1) takes cohesion, alignment, the orbs' attraction and spin, the centering
pull and the lowest speed down to 0, and moves the settling density to 1 (the mean of a full
sphere), separation up 3 times, the flow's scale up 3 times and its speed down to a fifth. At 1
the occupancy after 10 s is 89% against 21% at 0. A director, or a person with the panel, sets
it as `tuning[.spread]`.

**Occupancy** is the share of the grid's cells inside the sphere whose density is at least a
quarter of the full sphere's mean. A compute pass counts them with one atomic add per occupied
cell into a shared buffer, after the splat, every 0.5 s of simulated time; the command buffer's
completion handler reads it on a Metal thread into `OccupancyCount`, behind a lock, and only
one count is on the GPU at a time. Reading `renderer.occupancy` never waits on the GPU. The
panel shows it, and Copy Settings writes it.

**Lines are capped at 48 pixels**, the size sprites were already capped at. Particles that hits
let fly faster drew long lines, and the clip's GPU time rose from 6.6 to 9.2 ms; capped, it is
6.8 ms. The light per pixel is divided by the capped length, so a line adds the same light.

**The test pattern** runs in phrases of 32 beats; the last 8 are a breakdown, with no kick and
the low bands and level down, and the first beat of each phrase is the drop, louder.

## Alternatives considered

- **Sampling with `clamp_to_zero`** — rejected: a filtered sample at the scene's edge would mix
  in black whenever the scene is scaled up, darkening the edge row with no lens at all. The
  explicit bounds check leaves samples inside the scene alone.
- **Raising the global top speed during an event** instead of each hit particle's — rejected:
  it would let the whole flock speed up, not what the event struck.
- **A drawn comet body** in the last pass — not done: the owner turned the orbs' drawing off,
  and what they asked for is the particles thrown. The comet shows through what it moves and
  lights.
- **Counting the occupancy on the CPU from read-back positions** — rejected: a million
  positions read back twice a second, where the atlas already holds the counts.
- **SIMD-group reductions for the count** — rejected: the Mac1 family (the 2015 MacBook Pro)
  doesn't have them; one atomic per occupied cell, about 33,000 at most, twice a second, costs
  too little to measure.

## Consequences

GPU time for the clip at 1,000,000 particles and 1920×1080 on the M1 Max: 6.63 ms a frame
before with the owner's values (6.89 with the lens on), 6.42 ms after with the same values and
6.81 ms at the new defaults (the slow camera orbit on), with shocks on every onset. The steer pass's six shocks and two comets cost about 0.4 ms of that
before the line cap; the cap paid back the rest. The event strengths were tuned from stills at
SDR headroom; on the owner's EDR screen the hit light has headroom to show as well, so it may
read stronger there. Every event parameter is a `Tune` case, so the owner can turn any of them
down, or to 0, in the panel.
