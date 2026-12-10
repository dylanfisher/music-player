# 0258. Color expansion, element-layered palettes and chain lightning

- **Date:** 2026-12-09
- **Status:** accepted (amended 2026-12-10: ADR 0266 replaced the tone-pass `bolt` polyline arcs with particle-grid chain lightning)

## Context

Phase 99s. The picture washed to white where it should have gone to color: the heat of a
crowded fast particle and a hit mixed straight to white, aging slow trails faded all three
channels alike into gray, and stacked bright pixels summed to white. The hues came from the
orbs alone, with no relation to the music's key or timbre, and every track with a kick had the
same color whether the kick played alone or with a full arrangement. Nothing marked a drop but
the burst.

## Decision

### Heat to color, depth hue and the density ramp

Three panel values read in the shaders (`FlockUniforms.tint`):

- Heat to Color (0.6): the share of the heat's wash, and of a hit's, that turns to the hue
  with its lowest channel taken out and the light raised by that share, where it was washed to
  white. The director's whiteness and the calm haze's white stay white. At 0 the shaders give
  what they did. The raised light never takes the brightest channel past what the plain wash
  gives, so the turn adds no near-white; the lift shows in the other channels. A struck
  particle's own lift stays, for the hit's light is what it adds. The default
  0.6 changes a first run: hot particles read as saturated hues where they read as white.
- Depth Hue Shift (0.3): along the existing depth fade, near particles take up to 45% more red
  and less blue, far ones the reverse.
- Density Color Ramp (0.3): in the tone pass, a pixel past the knee loses its lowest channel
  by up to 85% and is blended, by up to 40%, toward a ramp from violet to orange by how far
  past the knee it is (a smoothstep over one unit of light). The ceiling's white count reads
  the picture after it.

### Color-shifting trail fades (`TrailCooling`)

The light's three channels each fade on their own clock, `exp(-dt / (fade * scale))`, so a
second of trail fades the same at any frame rate; the dark trails' plane keeps the fade
itself. The scales run from embers (red 1.8, blue 0.25 at full amount) for warm music to
violet (blue 1.8, green 0.3, red 0.5) for cool, by `Colorist.Frame.warmth`, then divided by
the largest, so the channel that lasts keeps the panel's fade time and the others cool
sooner: the white ceiling's operating point and the track-change flush (0.3 s) are the same
at any shift. Trails Cool in Color (0.5) is the amount. `FlockUniforms.fadeKeep` replaces
`raster.z` in the trails' tile kernel, and the texture path sets the blend color per
channel. The trails stop being lit after ten fade times of the slowest channel.

### Palettes, key and chord hue, timbre (`KeyHue`, `Colorist`)

`Palette` gains complement, triad and shadows (cool blue for the slow and uncrowded, warm
orange for the fast and crowded) at the end of its order, so the indices the shader reads for
the others stay. `LookDirector` gives them occasional picks.

`KeyHue` averages the analysis's 12 pitch classes over 12 seconds, takes the best of the 24
Krumhansl-Kessler major and minor profiles by correlation, and gives its tonic's hue on the
circle of fifths; a minor key takes its relative major's hue, so relative keys share one. A
1.2-second average matched against the 24 triads gives the chord, whose root's hue, a minor
chord's relative major's like a minor key's, bends the palettes' hue by up to a quarter of
its distance from the key's. Timbre warmth is the bands' energy centroid, smoothed over 3
seconds, mapped from fully warm at a quarter of the bands to fully cool at 65%, plus or
minus 0.15 for the key's mode. `Colorist.Frame.pulled` moves the director's base hue toward
the key's (Key and Chord Hue, up to 50%) and toward the warm or cool hue (Timbre Warmth, up
to 35%) by the sine of the gap, so a hue crossing the far side of the wheel never jumps. The
pulls come in over the first 8 seconds heard, so a track starts from the panel's hue.
Nothing in `Analysis` was added for them; they read `pitchClasses` and `bands`.

### Element layers (`ElementLayers`)

Four layers, each in once heard for 1.5 seconds and out once gone for 4, their presence eased:
the kick (three low onsets in 2.5 seconds), hats (the hi-hat tracker's rate from 2 hits a
second), the bass (the low bands' mean from 0.5 with the floor it keeps between kicks from
0.4), and synths and mids (the synth tracker's motif or acid confidence, or a held melodic
note, from 0.5). `AccentFeatures` and `SynthFeatures`, and the fields read, are public for it.
Layered Color (0.6) scales two effects, both only where a kick is present, so music without
one keeps its color: a kick on its own loses up to 85% of its saturation and keeps one hue,
and each other element recolors up to 12% of the particles, by their own number, in its hue
(hats the complement, bass 0.12 of the wheel back, synths a third on). The track change and
a seek start it over.

### Chain lightning (`ChainLightning`)

On a director burst of 1.3 or more (a drop's), or an accent of 0.85 or more with a hi-hat
pulse of 0.6, by the panel's Chain Lightning as a chance drawn once as the accent begins, up
to three arcs strike 0.12 seconds later, from the largest orb to the nearest unstruck one, and
on. Each is a polyline of 8 segments, a line halved three times with a seeded sideways offset,
that takes a new shape every 0.06 seconds for a third of a second, its light falling off
quadratically. A drop's strike then rests 3 seconds and an accent's 6, so it is never drawn on
top of every burst. A change of track ends a strike and its rest. The tone pass draws them as the distance of each pixel to the segments of
an arc whose padded box it is in, from a 32-vector buffer passed by `setFragmentBytes`; the
shader tests `FlockUniforms.bolt.x`, so at weight 0 or between strikes it costs one branch.

New tuning values, saved with the others: `heatColor`, `trailCooling`, `depthHue`,
`densityRamp`, `keyColor`, `timbreColor`, `elementColor`, `chainLightning`.

## Consequences

- At 1920 by 1080, 2M particles, mean GPU ms before and after: hard 3.63 / 3.65, calm 4.09 /
  4.02, burst 3.28 / 3.31; at 1M: 2.25 / 2.28, 2.58 / 2.54, 2.03 / 2.08 (noise is about
  0.1 ms). A frame at 2M with a strike showing measured 3.39 ms against 3.51 without. CPU in
  `encodeFrame` rose about 0.05 ms for the `Colorist`.
- `Director.swift` is 962 lines; `FlockRenderer.swift` 907.
- The pitch classes cover 200 Hz to 2 kHz, so a bass line's notes are not in the key estimate.
- The layers' thresholds are set from the analysis's scales and synthetic signals, and are not
  yet tuned on real tracks.
- The panel's defaults change the picture on its first run: heat shows color, the density ramp
  and trails cool by default. No existing test needed more than the uniforms' new size.
- Tests: `ColorExpansionTests` (key, chord and relative keys, warmth, the pull's continuity,
  the layers' arrivals and departures, trail scales and frame-rate independence, the tile
  kernel's per-channel fade, the lightning's timing, rest, weight 0 and chance) and
  `ColorShaderTests` (two and three hue clusters, shadows by speed, heat to color, depth,
  the density ramp, the layers' richness and accents, the trails cooling on the tile and
  texture paths, the lightning drawn).

## Review fixes (2026-12-10)

- **A seek or a change of track moves no color in a frame.** `Colorist.restart()` measures the
  key again and counts the layers' seconds and kicks again, keeping the warmth, which layers
  are in and their presence; the frames cross over from the last one shown to the new ones
  over `Colorist.restartSeconds` (1 s), the hues around the wheel. Until then a seek gave a new
  `Colorist`, which dropped the key's pull, the chord's bend, the accents and the bare kick's
  richness in one frame.
- **The mode eases.** `KeyHue.minorness` follows the key's mode over `confidenceSeconds`, and
  the warmth's mode term reads it, so a flip between relative keys no longer moves the warmth
  by up to 0.3 at once. The chord's bend is `sin(2π gap) / 2π`, like `KeyHue.pull`, so it never
  flips sign across the far side of the wheel; near the key it is the same.
- **Hits and intensity turn to color.** The director's intensity whiteness takes the heat's
  share of Heat to Color, so a loud part's wash turns to the hue too (the calm's white stays
  white), and a struck particle with no hue gets no brighter for it. A layer's accent is its hue
  at the particle's brightest channel, not at 2, so a dark palette's accents stay dark and add no
  white, and each eases in over the last hundredth of its share.
- **The director moves the color values.** Heat to Color and Density Color Ramp lean up in hard
  music and drops; Depth Hue Shift and Trails Cool in Color lean up in calm music and breakdowns
  (`ParameterOrchestrator` table). Key and Chord Hue, Timbre Warmth and Layered Color stay
  fixed: they are the strength of drivers that 99u2's lead voice will hand the hue between
  (rules 12 and 13), and a wander on them would be the summed driver those rules forbid.
- **Lightning's accent strikes keep to calm and the cadence.** An accent strikes only while
  `Director.lightsAccents` allows it: not in calm music (`LookDirector.calmLooks`), and not
  while the cadence holds (`Director.holdsCadence`: a burst or comet, `afterBurstBeats` after a
  burst, the flock gathering). A drop's strike is unchanged. Each track's seed draws its strikes.
- **The layers on real music.** On PCB's "Delay Offset", the kick, counted as before by a low
  onset rising from under 0.3 to 0.6, was in 6% of the track: a bass keeps the low pulse up
  between kicks. A kick is now a low onset as the director counts one (`FlockEvents.isOnset`),
  and was in 94%. The hats' rate at 120 BPM measured 2.0 at its tenth, at the old line, which
  moves to 1.75, so offbeat hats count down to 105 BPM. Still open, for 99u2: on that track the
  bass and synths read in from the third second, so the bare kick's single hue never shows;
  and on an orchestral track (Dvořák's Fifth, finale) the kick reads in 91% of the time (21%
  with the old count), so its synth accents recolor about 7% of the particles. The run's
  numbers are in `FlockTrackTests`' summary, which now logs the layers, richness, accents, the
  key and its flips, the warmth and the strikes. The key there read D minor or D major on
  "Delay Offset" and F major, the movement's key, most on the Dvořák, with the mode flipping
  about 7 times a minute on both.
- **Calm music isn't layered.** The color follows the kick layer times one less the track's
  calm through `Ambience.calmRange` (`Colorist.kick`), since an orchestra's timpani and basses
  read as a kick to the low onsets, and its synth accents then recolored it. Gates on the
  kick's phase against the beat and on its regularity, tried on the same three tracks, didn't
  separate them (the Dvořák's clock locks 42% of the time). Kick the color follows,
  before and after, with `FlockTrackTests` (the calm the director shows there):

  | Track | Calm | Before | After | Accents p50, before and after |
  |---|---|---|---|---|
  | Dvořák 5, finale | 0.69 | 91% | 0% | 0.07, 0 |
  | PCB, "Delay Offset" | 0.08 | 94% | 94% | 0.14, 0.14 |
  | Liebing remix | 0.03 | 98% | 98% | 0.14, 0.14 |

  An eased factor of the beat clock's lock wasn't added: the calm alone takes the Dvořák to
  none.

