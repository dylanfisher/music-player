# 0479. Instruments coming in

- **Date:** 2026-12-20
- **Status:** accepted
- **Default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture.

## Context

The owner, 2026-12-19: "we need to make sure director is taking advantage of information
available". `SoundNames` keeps about 45 labels' scores a second in every map (piano, organ,
strings, brass, saxophone, guitars, synthesizer, applause, crowd and the rest), but only the
voice is read second by second; the rest are summed into the track's kind. So a piano coming
in over a held beat, strings swelling or applause breaking out passes unanswered unless a
section starts there. `LayerEvents` and `LayerReturns` (ADR 0458) read the voice, drums and
bass layers, and `SectionTurns` (ADR 0472) their steps inside a section; none reads a melodic
instrument.

## Decision

`InstrumentEntrances`, a plan-time reading, groups the labels into families: keys (piano,
electric piano, Hammond, organ), strings (the kind reading's group), horns (brass, sax),
guitars, synth and crowd (applause, cheering, crowd). A family's score a second is the most of
its labels, smoothed over a second each side. It comes in where that reaches 0.3
(`SoundLabels.heardScore`) and goes out where it falls under 0.2; gaps under 2 bars are
joined and a stretch under 2 bars is none, so a flicker isn't one. Each change is on the
nearest bar, with the stretch's mean score as its confidence and how far that stands over the
track's mean for the family; one standing under 0.1 (an instrument heard throughout that dips)
is none. The plan (`SongPlan.entrances`) drops an entrance within a bar of a section's start,
the track's start, a planned event or fake, a layer event, a layer or bass return, or a turn:
those already answer it. `SoundNames.seconds` became `package`; no stored field changed.

`EntranceAnswer`, behind **Entrance Answer** (default 0): for 8 bars, or to its exit, the
newest entrance leads. The base hue leans up to 0.6 toward a hue of its family's, drawn from
the play's track seed (stable through a track, new each play), gliding at a handover. Keys,
horns and guitars ease in over a quarter bar and lift the answers the director already gives a
lead's notes, the piano's glints and the melody's path, by up to half; where no live note
reading exists nothing is lifted. Strings and a synth ease in over 2 bars and loosen the body
and lift its light a little. Its bar raises the arrival's swell by 0.6 times its size. A crowd
loosens and lightens the whole body for its length. Everything eases out over a bar. Forces
and light only, no camera move, nothing moves the flock as one (rule 17).

## Alternatives considered

- **Hand the hue to `LeadVoice` as a new driver** — rejected for now: its drivers report live
  confidences and keep channels by floor and keep; an entrance is a planned, timed lead, and a
  lean over the lead's hue is the smaller change.
- **A burst on an entrance** — rejected: rule 8, and a section or a return already bursts where
  it is sure.

## Consequences

At 0 the director is as before (`atPartShareZeroTheDirectorIsAsBefore` unchanged, its marker
left out). Built on generated maps only: how often real maps' labels pass 0.3 per family, and
whether the 0.1 standing is right, are unchecked. Guitars, horns and synths have no live note
reading of their own, so their "on their notes" answer is the melody's path. Cymbal crashes
and swells stay with `CrashAnswer` (ADR 0471).

## Amendment, 2026-12-22: an entrance changes the motion, not the light (plan entry 4a)

- **Strings and a synth** strengthen the flow up to 1.35 times, eased in over their 2 bars;
  their light falls from 1.1 to 1.04 times.
- **The hats** open the grain, the separation up to 1.4 times, beside their sparkle.
- **A crowd** opens the grain too, the larger of the two leading (rule 12); its light falls
  from 1.12 to 1.04 times.

The broad and the hats' shares each ease on their own, so one lead taking over from another
hands its forces over; the spread and light stepped there before. The constants are guesses.

## Amendment, 2026-12-22: the camera's next move suits the instrument (plan entry 20)

An entrance still starts no camera move. While it leads, the camera's own next eased move (a
section's turn, a phrase's rotation, an opening's move, a sequence's eased step) leans to a view
that suits it: closer for keys, horns, guitars, the acid line and the hats, whose notes and grain
are on the particles; further back for strings, a synth and the kick, which move the whole body.
On a shape's views the nearest or the furthest of the sizes the move may take is drawn up to two
times more; without views the distance goes up to half the way to that end of its range. The
lean eases over 2 bars, so a move on the entrance's own bar has none of it, and it is Entrance
Answer's, held back by the budget as the rest is. The draws are the same in number, so at 0 the
camera is as before.

Cuts don't lean, nor does calm music's one path: its waypoints are drawn a leg or two ahead, up
to a minute, by when the lead has ended, and its distance spans only a tenth. The 2 bars, the two
draws, the half and which families come close are guesses.

## Amendment, 2026-12-22: the drums coming in are a small drop (plan entry 4r)

The owner, round 10, Around The World 0:34: "miss this little drop where the drums kick in". By
the code, since its map isn't read by builders: `KickPattern` hears the kick alone, so a kick that
plays through the intro has no return where the hats or the snare join it; and an entrance within
a bar of a layer event or return is left to that, whose answer is a kick wave or nothing seen.

`DrumEntrance` reads the kit, the lesser of the kick's course and the most of the hats', the
snare's and the toms' and claps', each over its own middle. Where it passes 0.4 after 4 bars or
more under it, and holds 4 bars, it is an entrance on the nearest bar, whatever layer event is
beside it, but not within a bar of a planned event nor 16 bars of the last. Gaps under 2 bars are
fills. Nothing new is stored. With no map, or one without the courses, it is heard: on the third
kick a beat apart with 2 other hits among them, after 4 bars without a kit.

It throws the outer body as a drop's release does, at 0.24 of a whole throw after 4 bars away to
0.6 after 16, over 2 beats; holds the edge hard for a bar and lets it go over 2; and from 8 bars
away changes the look, where the one showing is old enough. A layer return's light burst within
the bar gives way to it, so one answer owns the beat. It waits out a burst's 8 beats and a build.
No burst and no camera move. Its lever is Entrance Answer whole, not the budget's share, which is
low in the quiet it ends. The numbers are guesses.
