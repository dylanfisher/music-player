# 0641. The map's chords turn the hue, and a riff brings its draws back

- **Date:** 2026-12-26
- **Status:** accepted, unseen live

## Context

Plan entry 38 B. `KeyHue` averages the live pitch classes over 1.2 s and glides for 0.8 s more, so the hue
turned a second or more after its chord. About half the maps hold each beat's pitch classes, unread.
38 C: `LoopDraw` ([0627](0627-a-loop-reading-and-cuts-that-come-back.md)) looks 8 bars back at the most, so a riff
back after a break drew anew. Both use only what the map holds: `analysisRevision` stays 21.

## Decision

Worked out once, as the plan is laid, in under 2 ms for 310 bars.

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

**The riff** (`RiffReturns`, Riffs Return, default 1): each bar is held against every one over 8 bars before it by
its drums' 16ths and its bass's and melody's notes, over four bars. It brings back the one most alike, the later of
two, a whole number of phrases back before others. How likely: how alike (0.5 to 0.75), times how far that is over
the bar's usual likeness to the song (any two bars of a steady beat are alike), times how much more alike it is
than the bar the loop would repeat. `LoopDraw.origin` takes that link as it takes a loop's, so all that draws from
it follows: cuts, arcs, [hits](0630-a-loops-hits-draw-again-what-they-drew.md). They keep more hits and views.

On a track of 5:59 at 155 BPM whose bars read 0.26 alike by the loop reading, 142 of 230 bars bring one back, and
in them 211, 221 and 218 of 403 kicks (three seeds) do as they did then, against 8 at 0. Two more tracks have 46
and 15 such bars: 9 to 15 kicks of 50, and 0 to 3 of 10. At 0 two tracks' runs hash as before this change.

## Alternatives considered

- **The two hues mixed** — rejected: between two chords lies a third one's hue.
- **Starting early, to be halfway as the chord sounds** — rejected: nothing moves before its sound.
- **The key from the map too** — rejected: its spans are placed to about 10 s, no better than the live ear.
- **A return by likeness alone** — rejected: one threshold misses songs whose hits the tracker hears unevenly.
- **The look, or the snares' ways over a change of look, brought back too** — rejected: "same track, not the same
  picture".

## Consequences

- A cut's view comes back only while the shape is the one it was drawn on; whether and how often to cut always does.
- A track whose beat isn't one grid has no chords in the map, and one with no bars has no riffs.
