# 0245. The visualizer's tuning panel, and smooth motion by default

- **Date:** 2026-12-08
- **Status:** accepted

## Context

On real hardware the owner found the visualizer (ADR 0244) "really glitchy seeming … the
pixels jerk", and asked for controls, a feedback loop and an fps counter so they can help find
the cause and the look, and for "nice smooth flowing particles". Only the owner can see the
picture move: an agent sees stills and GPU times. The look's constants were statics spread over
the renderer, the orbs and the uniforms, so nothing could change while it ran.

Reading the code turned up these suspects for the jerk:

- **The timestep** was the raw gap between draw callbacks, which jitters by a millisecond or
  more while frames present evenly, so even pacing moved the flock unevenly.
- **The streaks** were 1-pixel lines without anti-aliasing in a scene of at most 1920×1200
  scaled up to the screen: a line moving a fraction of a scene pixel snaps a whole row, three
  screen pixels on a 6K display. (A line back along the velocity already met last frame's: the
  step moves a particle by its new velocity times the step, so the "joined" mode draws the same
  lines. It stays as a switch to confirm that on the owner's screen.)
- **The speed clamp** followed the raw level every frame: the top speed was `topSpeed × (1 +
  pace × level)`, a hard clamp most particles sit on, so the whole flock's speed changed with
  each frame's level.
- **The orbs' geometry** jumped with the onset pulse: radius and strength stepped in one frame,
  which rescaled every particle's distance to the orb at once, and the kick was instant.
- **The trail's brightness** used the measured step in its weights, and at 0.08 s it read as
  short strokes rather than a flowing trail.

## Decision

**One registry.** `Tune` has one case per parameter, with its label, group, range or choices,
default and unit; `TuningValues` holds the values that differ from the defaults, clamped and
rounded to about a thousandth of the range. The renderer turns them into uniforms each frame,
so a change shows on the next frame with no shader compile; the particle count rebuilds the
buffers. Nothing else declares a default: the tests read them from the registry too. The
diagnostic switches live in the same registry, each taking one suspect out: the timestep mode,
the streak mode, soft or hard speed limits, the scene cap and upscale filter, trails, lens, the
orbs' forces and drawing, the camera's orbit, halving when late, and the audio source (live,
frozen, none, the 120 BPM `TestPattern` the clip test also uses) with its smoothing.

**The panel is a development tool that ships hidden.** Visualizer Tuning, in the View menu and
the palette and on T in the visualizer window, opens a floating, non-activating `NSPanel`, so
the visualizer keeps drawing and the panel can sit on another screen. Its rows are generated
from the registry. Its top shows fps, the average, worst and spread (standard deviation) of
the frame intervals over 3 s, a 240-frame chart against the screen's interval, GPU time from
the command buffer, the particle count, scene and drawable sizes, headroom, the step in use,
and meters of the 16 bands, the level and the onsets. Text updates four times a second and the
chart fifteen, from the visualizer's own draw callback, with no timer. P pauses, period steps a
frame, and holding D, or the panel's button, shows the defaults until let go. There was no
developer mode or menu to join.

**Pause and the A/B hold.** A paused view still draws a frame each callback, with a step of
zero: no particle moves, the orbs' clocks and easing stand still, and the trail average
restarts from that one frame, so repeated frames neither brighten nor dim, and a slider edit
or a resize shows at once. A pause belongs to the window it was made in: a new window starts
unpaused. Holding D shows the defaults for every parameter except the structural ones, those
marked `isStructural` in the registry (the particle count, the scene cap and its size, the audio
source): changing them rebuilds the particles or resets state, so the hold leaves them at the
tuned values, and its press and release don't reseed the flock. The hold ends on key-up
whatever modifiers are down, and when the view loses first responder, its window loses key, or
the app deactivates, since no key-up follows. Shift and Caps Lock don't stop a shortcut;
Command, Control, Option and Function do, so menu and text-editing chords pass.

**The text both ways.** Copy Settings writes a comment line, each changed value as
`identifier = value` (a number, a choice's identifier, or on or off), and a comment line of the
readouts:

```
# Visualizer tuning: the values that differ from the defaults
streaks = lines
trailSeconds = 0.4
# 119.9 fps, worst 9.10 ms, spread 0.21 ms, GPU 6.12 ms, 1,000,000 particles, scene 1920×1200, drawable 3840×2400, headroom 4.00, timestep fixed, Apple M1 Max, macOS Version 15.2
```

Paste Settings reads it back over the defaults, so a value the text doesn't list returns to its
default, which matches Copy writing only the values that differ. It applies the lines it can
and lists the others in the panel (an unknown identifier, a value out of range, a line given
twice), at most eight and a count. Text with no usable line, such as a URL or prose, is
reported and changes and saves nothing. `--visualizer-settings <file>` and the clip test's `VISUALIZER_SETTINGS` read the
same text, where any bad line is an error, so an agent can render what the owner sent.

**Presets live in `visualizer-tuning.json` in the data folder**, beside the state file:
`{"current": [lines], "presets": {name: [lines]}}`, each set in the same text. It's written when
the panel or the window closes, at quit, and on a preset, paste or reset. Decoding is strict:
an unknown key, an unknown parameter or a value out of range fails the file, which is reported
in the panel and discarded, and the next save replaces it. Values from `--visualizer-settings`
are never saved.

**Smooth by default.**

- The timestep is the screen's frame interval times the whole number of intervals the measured
  gap spans, at least one, so jitter doesn't reach the motion and a dropped frame steps two.
  The halving rule still reads the measured intervals.
- Particles are soft sprites: one point each, sized to cover its streak, shading a capsule
  whose light falls off as (1 − (d/r)²)² over a radius of at least 1 pixel (below that, a particle at a pixel's corner adds no light
and at its center all of it, so sub-pixel motion pops), divided by the capsule's
  integral so a sprite adds what a line did. Quads cost 8 ms at a million (two triangles or
  four instanced vertices a particle); one point costs less than the lines did. Each
  particle's light is worked out once in the steer pass into a half-float buffer instead of at
  each vertex.
- Speed limits are soft: past the top speed a drag grows with the excess (4 per second), and
  below the lowest a push grows with the shortfall, with a hard guard only at four times the
  top. The level and bands are smoothed over 0.3 s, and the level raises the top speed by 0.4
  of itself at full scale instead of 0.8.
- An orb's band energy eases over 0.25 s and its onset pulse over 40 ms for its radius,
  strength and kick; the burst ring reads the raw pulse, so it still lands on the beat.
- Trails last 0.25 s: in the clip they turn short strokes into long filaments.

## Alternatives considered

- **Statics with a debug override map** — rejected: the default would live in two places, and
  the panel's rows would be a hand-kept list.
- **A SwiftUI inspector** — rejected: AppKit everywhere else, and macOS 12.
- **Presets in `config.json`** — rejected: these are a development tool's values, not settings
  the owner edits by hand, and the config file's reload and banner machinery would treat a
  tuning drag as a settings change.
- **Anti-aliased quads for the sprites** — rejected for cost, above. **MSAA on the scene** —
  rejected: the scene keeps its trail between frames, so its samples would have to be stored
  and resolved each frame.
- **Smoothing the measured step** — kept as the third timestep mode, not the default: it still
  follows jitter, only more slowly.

## Consequences

Each frame copies the registry's few dozen values into the uniforms; the cost is too small to
measure. GPU time at 1,000,000 particles and 1920×1080 on the M1 Max: sprites 6.1 ms mean
(7.2 p95), lines 5.9, joined lines 5.9, against 8.3 ms a frame at 120 Hz. The defaults were
chosen from stills and GPU times; only the owner's screen can say whether the motion is smooth,
which is what the panel is for. A parameter added later appears in the panel, the text and the
file by being registered.

## Amended 2026-12-18: narrow, collapsible, searchable

The owner found the panel too wide on a laptop and asked for it to collapse to its title bar.
It opens 330 pt wide: the readouts wrap rather than set the width, and the actions and presets
moved into a pull-down and a section. Collapsed or not, its height before and the sections open
are window state, so they go to `state.json` as `visualizer.tuningPanel` beside the frames, and
the Visualizer module reads the Settings type for it rather than keeping a copy of its own.
Collapsing swaps in an empty content view, since the list's constraints won't shrink to zero.
Rejected: `setFrameAutosaveName` and `UserDefaults`, a second store beside the state file;
miniaturizing, which takes a utility panel off the screen beside the visualizer.
