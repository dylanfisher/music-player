# 0641. The map's chords turn the hue

- **Date:** 2026-12-26
- **Status:** accepted, unseen live

## Context

Plan entry 38 B. `KeyHue` averages the live pitch classes over 1.2 s and glides for 0.8 s more, so the hue
turned a second or more after its chord. About half the maps hold each beat's pitch classes, unread.

## Decision

Worked out once, as the plan is laid, in under 1 ms.

**The chords** (`MapChords`): a path through the 24 triads over the map's beats, paying 0.1 of a beat's pitch
classes for a change, which gives about as many changes as the live ear hears. How sure a chord is: the share of
its beats that give its hue by themselves, times how clear the track's pitches are (`chordConfidence`).

**The turn** (Chords Ahead, default 1): `KeyHue` mixes the chord's pitch classes into the live ones by how sure it
is, and reads the chord from the mix, so the hue is always a chord's on the one circle of fifths (rule 14). It
starts as the chord sounds, never before (`HitsOnTime.heard`), and glides over 0.25 s where it is sure.

The live bend was 1 to 3 degrees of hue, too little to see on time or late. Where the map is sure it reaches four
times as far, less while another part's notes lead the hue (rule 12).

| Track, first 200 s | Halfway to the new hue at 0: median, 90% | At 1 | Bend, 90%, at 0 | At 1 |
|---|---|---|---|---|
| "Glob" (7:37) | 1.14, 2.29 s | 0.34, 1.37 s | 2.9° | 10.5° |
| the 3:41 track | 1.15, 2.12 s | 0.28, 0.74 s | 1.8° | 8.9° |

The base hue is the same run at 0 and at 1, and the hue on screen still goes all round the wheel.

## Alternatives considered

- **The two hues mixed** — rejected: between two chords lies a third one's hue.
- **Starting early, to be halfway as the chord sounds** — rejected: nothing moves before its sound.
- **The key from the map too** — rejected: its spans are placed to about 10 s, no better than the live ear.
