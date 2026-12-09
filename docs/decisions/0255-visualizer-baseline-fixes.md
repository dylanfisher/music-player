# 0255. Visualizer baseline fixes: frame-rate drop, timing, SDR, classical and idle

- **Date:** 2026-12-09
- **Status:** accepted

## Context

Phase 99p. Before adding larger visualizer features (phases 99q–99y), five baseline issues
from the owner's 2026-12-09 listening notes needed fixing:

1. Heavy drops (such as Caspa's "Louder") dropped frame rate between bursts, comets, and camera
   or takeover transitions.
2. Big visual transitions (drops, section look changes, and camera cuts) sometimes fired ahead
   of the musical change.
3. Quiet classical and wide-dynamic-range passages (such as Beethoven's Op. 74 string quartet)
   dimmed near black, and abrupt fortissimo transients out of quiet music barely moved the
   picture.
4. On SDR screens (`headroom == 1.0`), ordinary particles compressed against the upper tone
   shoulder alongside bright hits and orb cores, flattening highlight contrast.
5. Track changes stayed in the previous track's formation until the next section or drift hold,
   tracks always rested in tight clumps, and pausing a hard track left fast motion running.

## Decision

### Heavy-hit GPU spikes

**Root causes measured in `FlockPerfTests.measureHeavyHits`.** At 2M particles and 5120×2880,
heavy dubstep drops trigger a takeover morph (`0 < takeover < 1`) alongside burst and comet
velocities. Three bottlenecks stacked together:

1. `spritePipeline` drew hardware square point primitives (`pointSize = streak + 2 * radius + 1`,
   up to 48×48 = 2,304 pixels per particle) for a 4.4 px wide capsule, wasting ~90% of fragment
   work on empty corners and blending zero-falloff pixels into the 5K `rgba16Float` target.
2. During a takeover crossfade (`0 < takeover < 1`), `FlockRenderer` ran both `lineTiles` (2M
   lines) and `spritePipeline` (2M sprites), drawing 4M primitives in one frame.
3. `streakOf` shortened streaks past `largestSprite` in world space (`mix(stored.xyz, back, ...)`),
   which perspective projection stretches back to hundreds of pixels when one end sits near
   `nearW = 0.05`.

**Fixes:**

- Replace hardware square point sprites with instanced 4-vertex oriented capsule quads
  (`drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount:)`)
  tightly bounding each streak (`pad = radius`), culling dark or off-screen quads in
  `spriteVertex`, and discarding corner fragments past `d² >= 1` in `spriteFragment`.
- Partition the randomly ordered particles between sprites (`0..<spriteCount`) and tiled lines
  (`spriteCount..<particleCount`, via `range.x` in `tileLines`) during a takeover morph so the
  frame always draws `particleCount` primitives total.
- Shorten long streaks in NDC clip space inside `streakOf` so near-plane lines stay within
  `largestSprite` pixels on screen.

### Transitions land on the change, not early

**Root causes:**

1. `SongPlan.firstBeat` used `BeatGrid.nearestBeat(to:)`, which rounded section starts falling
   between beats backward by up to half a beat ahead of the change.
2. `SongPlan.advance` emitted `step.entered` at raw unaligned `section.startSeconds` instead of
   the section's first beat, firing section look changes and section camera cuts mid-beat.
3. `Director` applied `gridNudge` (learned from live low onsets against audio output latency)
   to `BeatClock` only, not to `SongPlan`'s position, so planned drops and section entries
   fired `gridNudge * beatSeconds` ahead of the audible hit.

**Fixes:**

- Replace `nearestBeat` with `SongPlan.beatOnOrAfter(_:in:)` for both planned events and
  per-section aligned starts (`sectionStarts`), so every section entry and planned drop fires
  on or after its boundary beat, never backward.
- Feed the single `gridNudge`-adjusted `mappedPosition` into `SongPlan.advance`, `holdsBack`,
  `allowsLiveBurst`, `opensSection`, `sectionStarts`, `windDown`, and `BeatClock` alike.

### Classical quiet visibility and relative-contrast surges

`DynamicContrast` tracks a slow baseline level (`4 s`), a pre-transient floor (`1.2 s` down,
`6 s` up), and a fast level follower (`0.06 s` rise, `0.6 s` fall) from the raw audio level:

- **Quiet-passage visibility floor:** Below level `0.48` (well under electronic breakdowns at
  `0.60`), an eased visibility floor lifts light up to `2.2` stops (capped by
  `calmLightCeiling`) and suppresses negative `intensityLight` dimming, keeping pianissimo
  passages detailed whether tagged classical or untagged.
- **Relative-contrast surge:** When `fastLevel - recentFloor` jumps sharply out of a quiet
  passage (`recentFloor < 0.55`, after `3 s` armed so track starts never fire falsely),
  `DynamicContrast` emits a proportional surge (`0...1`) that raises light (`+1.2` stops),
  speed (`+1.6` stops), streak length (`+0.8` stops), contracts clamped spread (`-0.50`),
  fires an unattenuated shock, and triggers a fresh look on strong jumps (`>= 0.65`).

### SDR screen headroom compensation

In `toneFragment`, when `headroom` drops below `sdrHeadroomEnd` (`1.5`), a smooth,
hue-preserving gain curve (`mix(0.50, 1.0, smoothstep(0.0, 1.8, brightest))`) pulls down base
and mid particle exposure while letting bright highlights, hits, and orb cores (`>= 1.8`) reach
full peak brightness into the shoulder. EDR displays (`headroom >= 1.5`) stay bit-for-bit
untouched, and `LightCeiling`'s near-white settling loop remains steady.

### Track changes, varied resting spread, and living idle sleep

- **Forced look transitions:** `Director.startTrack` schedules `LookDirector.Reason.track`,
  which eases smoothly over two bars into a genuinely new formation (avoiding the current,
  previous, and `.takeover`) and fresh axes without snapping any value.
- **Track-change dissolve and varied resting spread:** `IdleSleep` runs a 5-second sine haze
  dissolve on track changes and picks a per-seed resting spread (`restingSpread(for:)`),
  splitting tracks between loose structure (`0.20...0.45`) and wide sand/haze pixel spread
  (`0.68...0.95`).
- **Living idle/paused sleep:** When `Director.isIdle` is true, `IdleSleep` eases over 4 s into
  slow breathing drift (`0.28x` pace on a 14 s breath cycle, gentle haze currents, soft sway,
  light floor `1.35`, zero kick/whiteness) and wakes smoothly over `0.8 s` on the first note.

## Consequences

- **GPU frame time at 5120×2880, 2M particles** (`FlockPerfTests.measureHeavyHits`, burst + two
  comets + takeover morph):
  - `morph-5K-2M-60`: 33.47 ms mean / 43.48 ms worst -> **4.82 ms mean / 5.61 ms worst** (7.8×).
  - `takeover-5K-2M-60`: 17.71 ms mean / 22.12 ms worst -> **8.30 ms mean / 9.85 ms worst**.
  - `morph-5K-2M-120`: **4.21 ms mean / 4.49 ms worst** (under 8.33 ms).
  - `takeover-5K-2M-120`: 11.42 ms mean / 13.89 ms worst -> **7.96 ms mean / 8.31 ms worst**
    (under 8.33 ms).
  - `lines-5K-2M-120`: **4.21 ms mean / 4.67 ms worst**, tile list at 5.3M / 16M (no overflows).
- `Director.swift` stays under 1,000 lines by isolating `DynamicContrast` and `IdleSleep`.
- `FlockPerfTests.measureHeavyHits` guards the per-FPS GPU budget and tile-list capacity;
  always-on unit and GPU readback tests cover every item in `VisualizerTests`.
