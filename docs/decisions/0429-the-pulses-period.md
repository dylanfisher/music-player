# 0429. The pulse's period

- **Date:** 2026-12-17
- **Status:** accepted; amends [0380](0380-the-breath-folded-on-a-fast-clock.md) and
  [0286](0286-the-kick-as-a-wave-through-the-flock.md)'s grid pulse

## Context

Phase 99, item 23, part 2. On a snapshot of Vapourspace's "Sweep" at 3:04 (2026-12-16, the
vortex, 136 BPM) the owner wrote: "i don't love how much the background pixels pulse, it most
songs there is a consistent throbbing kind of look. in some scenes, this is great, but in
otheres, it should slow down", and after: "i want it to be slower, i mean just some division
of the tempo, and in many cases slower, like a subtle background pulsing matching every N
loops".

What throbbed on every beat in that frame, from its directed values and the code: the clock
was locked on the map's grid (`reading.isLocked`), the drums tracker heard no kick (the breath
was at 0.79, which it is only with none heard), and the intensity on the map's range was 0.10.
So two things beat once a beat, both from the clock, neither from a hit:

- **The breath** (ADR 0357): the whole body swelled 2.9% out from its centre and settled, each
  beat (size 0.79, at 0.44 s a beat 0.73 of its 5%).
- **The director's low pulse on the grid** (ADR 0286): where no kick is heard, the locked clock's
  beat with a low onset near it sets the low onset the renderer follows to 1. That pulse drives
  the low orb's strength and radius (`onsetStrength`, `onsetSwell`) and its shell's push
  (`onsetKick`) at their whole size whatever the intensity, the light pump (`beatPulse`, here
  3.4% of the light at the top of each beat, the director's `kick` being 0.04), the thump and
  the camera's punch.

On music where the tracker hears kicks, the breath stands down and the low pulse fires on each
heard kick: that is the hit's answer. Of it, only the light pump is the whole frame at once.

## Decision

**One directed value, the pulse's period, in beats: 1, 2, 4, 8, 16 or 32** (`PulsePeriod`,
Choreography). It is drawn when the look changes (`LookDirector.changes`) and at no other time,
from a stream of its own (the track's seed, a salt and the look's count), so no other pick
moves. The new period is shown from the first beat that starts both it and the one before,
where both swells are at rest; unlocked, at once.

The draw's weights mix three rows by the music as the director reads it at the change: `calm`
(the shown calm) and `driving` (hardness × (1 − calm) × drive), the rest the middle row:

| beats | 1 | 2 | 4 | 8 | 16 | 32 |
|---|---|---|---|---|---|---|
| calm | 0.03 | 0.05 | 0.12 | 0.20 | 0.32 | 0.28 |
| middle | 0.10 | 0.15 | 0.30 | 0.25 | 0.15 | 0.05 |
| driving | 0.35 | 0.15 | 0.25 | 0.15 | 0.07 | 0.03 |

So most looks get a bar or longer, calm music 4 to 8 bars, and a beat is likely only on hard
music played hard. On generated music, over 300 seeds at three moments: calm, a beat 4%, a bar
or longer 88%, 4 bars or longer 55%; hard, a beat 27%, a bar or longer 60%.

**What follows it**, the background pulse only:

- **The breath** takes one swell a period, its phase the clock's count over the period
  (`Director.breath`), so a swell over a bar starts on a bar line and one over 8 bars on a
  phrase's, the grid's count being the map's bars. ADR 0380's fold (a beat under 0.4 s breathes
  over 2) is the period's floor, not a second mechanism: the breath's period is the larger of
  the two. `Direction.breath` gains w, the period's depth against the fold.
- **The director's low pulse on the grid**, where no kick is heard, fires only on a beat that
  starts a period, at the period's depth, and fades slower.
- **The light pump on a heard kick**: whole only on a kick within half a beat of a period's
  downbeat, at the period's depth, and none on the others (`Direction.pumpGate`, which the
  renderer multiplies the pump by). The heard kick's low pulse, its wave, its thump and the
  camera's punch stay on every kick, as does the snare's throw: those answer a hit where it is.
  The kick wave on a grid pulse still starts on every beat that would have pulsed: it is the
  kick's event, and the brief keeps events.

**Depth and shape follow the period.** A pulse over `n` times its floor (a beat, or the fold
for the breath) is `n^(-1/3)` as deep: a bar 0.63, 8 beats a half, 8 bars 0.31. The grid
pulse's fade is `n^(1/3)` times longer (0.15 s at a beat, 0.30 s at 8). The breath's swell
rises over half the period, smoothstepped, so a longer one is smoother as well as shallower.
The light a pump gives a beat, depth × fade over the period, falls as `n^(-1)`, and the
swell's travel a second as `n^(-4/3)`: neither rises with the period.

**Pulse Period** (tuning panel, events, 0–4 ×, default 1) multiplies the drawn period, to the
nearest of the six; at 0 every pulse is on every beat, the director bit for bit as before
(the period 1 makes every factor exactly 1, and its stream is apart).

## Measured

The breath's deepest swell and its travel out and back a second, at Pulse Breath 1 and 120
BPM (`FlockEventsTests.breathSwell`), before (every period was a beat) and after:

| period | deepest swell | travel a second |
|---|---|---|
| 1 beat | 0.0417 | 0.167 |
| 4 beats | 0.0262 | 0.026 |
| 16 beats | 0.0165 | 0.0041 |

The deepest swell at each corpus track's clock (min(beat, 0.6 s) / 0.6 × 5%, times the
period's depth; 05's clock, at 152 BPM, is folded to 2 beats, its floor):

| track | BPM | 1 beat | 4 beats | 16 beats |
|---|---|---|---|---|
| 36 steam | 111 | 0.045 | 0.028 | 0.018 |
| 17 josh wink | 126 | 0.040 | 0.025 | 0.016 |
| 30 ed rush | 106 | 0.047 | 0.030 | 0.019 |
| 05 harry hunt | 152 | 0.033 | 0.026 | 0.016 |
| 15 miles davis | 128 | 0.039 | 0.025 | 0.015 |

The whole frame's light, rendered: `./scripts/visualizer-corpus full` over each track's first
150 s at 2 million particles, before with Pulse Period 0 and after at 1, on this Mac (mbp2021's
GPU lock was held for hours by a test run there). The light's swing at the beat's frequency, at
2 beats and at a bar, each a share of the mean light (Welch, 8 s Hann windows, from 10 s on,
the BPM the clock's median while locked), ADR 0402's frame flicker, and the pump's flashes:

| track | beat rate | 2 beats | a bar | frame flicker | pump flashes |
|---|---|---|---|---|---|
| 36 steam | 0.048 → 0.032 | 0.047 → 0.046 | 0.089 → 0.098 | 0.70 → 0.61 | 11 → 5 |
| 17 josh wink | 0.053 → 0.056 | 0.058 → 0.059 | 0.105 → 0.109 | 1.19 → 1.19 | 69 → 59 |
| 30 ed rush | 0.050 → 0.039 | 0.070 → 0.079 | 0.148 → 0.146 | 2.01 → 1.94 | 69 → 66 |
| 05 harry hunt | 0.0046 → 0.0037 | 0.0099 → 0.0084 | 0.022 → 0.022 | 0.21 → 0.14 | 0 → 0 |
| 15 miles davis | 0.020 → 0.012 | 0.022 → 0.022 | 0.056 → 0.059 | 0.38 → 0.33 | 2 → 1 |

The beat's share of the light falls by a fifth to two fifths on four tracks and the frame
flicker by up to a third; nothing rises past the runs' noise. 17's tracker hears its kick
through the span, so only the pump on the off-period kicks goes (59 flashes against 69), and
its beat-rate light, which the kick's wave and the low orb's answer to each kick carry, stays.
The bar's share does not rise: the slow pulse is shallow enough to sit under the camera's and
the look's own slow changes.

## Tests

`PulsePeriodTests` (Choreography): the period drawn only on a look's change and shown only on a
beat starting both periods, over 150 s of hard music with a lull (mutation: a draw on every
step fails); the grid pulse only on a period's downbeat, over the test pattern on three seeds
(mutation: the pulse on every beat fails); the breath's phase 0 on a period's downbeat and
rising through it (mutation: the phase over the fold fails); the shares above, calm a beat at
most 10%, a bar or longer 75%, 4 bars or longer 30%, hard a beat 10 points over calm (mutation:
the middle weights for all music fails); the depth and the light a beat falling with the period
(mutation: `depthPower` 0 fails); a heard kick off the period's downbeat pumps no light
(mutation: the gate left whole fails). `FlockEventsTests.theLongerThePeriodTheGentlerTheBreath`
(mutation: `breath.w` left out of the swell fails) and `theRendererReadsThePulsesPeriod`, the
wiring: the pump gate in the particles' light and the depth in the breath's lane (mutations:
either left out fails).

Two tests about one beat's pulse pin Pulse Period at 0, their claim unchanged:
`DirectorTests.lockedOnAKickTheFlockKicksOnEachBeat` (a pulse on each beat of the pattern) and
`FlockEventsTests.thePulsesBreathSwellsTheStoredFlock` (one beat's swell in the stored flock).

## Consequences

- The breath and the grid pulse now land on the bar line; a look change mid-period waits up to
  32 beats for its period to show.
- On a hard track whose tracker hears kicks, a period over a beat leaves the pump on the bar's
  or the phrase's downbeat only; the kick's wave and push still mark each kick.
- The breath's swell is no stronger than before at any period, and at a period over a beat
  slower and shallower; ADR 0357's lit-share and occupancy tests pass as written.
- `Director.swift` keeps its 1,000 lines: the breath's ease moved into `PulsePeriod`.
