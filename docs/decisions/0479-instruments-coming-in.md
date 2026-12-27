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

## Amendment, 2026-12-23: the drums coming in are unmistakable (round 12)

The owner, on Chubrub at 0:50: "missed the mini drop when drums come in". The entrance had fired.
On generated music, 87.5 and 128 BPM, 4, 8 and 16 bars away, it threw 0.24, 0.36 and 0.6; the
look took 10 to 14.5 s, on a section's start from the section's change, elsewhere from the
entrance's own, which Look Ease's floor and the style's relay lengthened; and the budget held the
flash's light at a tenth.

- **One look change.** No other change starts in the 9 beats before an entrance that will change
  the look; a section's that comes due is owed to it, and is made on the drums' beat over 2
  beats, from the section's own stream. An entrance that gives way to a burst leaves the section
  its slow change. `changeLook`'s `quick` now keeps the relay out.
- **The throw** is 0.7 to 1 of its most, 0.6 of a drop's, or 0.9 where hardness times drops is
  high. How long the drums were away counts by the bars (4 to 16) or the seconds (7 to 24),
  whichever is more, and 2 or 3 bars are enough where they last 7 s.
- **Before it**, with the map, the body draws in through the build's rise and dims by up to a
  third over 4 beats, and lets go on the beat.
- **On it** one flash runs from the kick's place, standing for the first kick's; the arrival's
  swell rises; and the drums and the light on them are whole in the budget for 2 bars, then ease
  back over 2. A slow build's hold on the swimmers, rifts and hue stays as it is.

It is still no burst and no camera move. The numbers are guesses.

## Amendment, 2026-12-26: entrances with no bars, and a lead coming in (round 28)

The owner, on Mort Garson's "Plantasia" at 0:58.7: "missed the drop about 10 seconds earlier when
the horn-sounding synth comes in". The song's map has no beats, so it had no entrance at all, as
291 of 898 stored maps have none. Level, bass and onsets stay flat there; only the map's course of
a lead (ADR 0557) begins, at 0:51.

**No bars.** An entrance stays at the second it was read at. A bar's length, for holding, gaps and
nearness, is four beats of the tempo the map is surest of, else 2 s. Songs with bars keep theirs.

**A lead** (`LeadEntrance`) is a family of its own. Each stretch of the lead's course is one, sized
by the product of how strongly it leads, how long none did (two thirds after 8 bars) and how much
new the sound's names hear over 5 s. One under a quarter is none, by the standing every entrance
needs. It is put where the names rise most in the 3 s before the course begins, since the course is
smoothed over that: 0:49 on "Plantasia". Theremin and flute join no family; the lead covers them.

**Its answer** starts within about a beat, by its size, whatever the budget's share: the light runs
out from one place and leaves a new pigment there, the scene's light opens and its hue turns
(`SceneShift.open`), the arrival's swell rises, and by a chance as large as the size a look that
has stood 9 beats starts to mingle into another over 2 bars. A throw comes in with the hardness and
is nothing in soft music. None beside a burst, in a build or in a takeover, and no camera move.

| Song | Entrances before | After | Leads among them |
|---|---|---|---|
| "Can't Buy Love", 6:17 | 10 | 13 | 3 |
| "Hardcore Raver", 5:52 | 8 | 8 | 0 |
| "Homeless Wanderer", 7:08, no beats | 0 | 12 | 3 |
| "Plantasia", 3:23, no beats | 0 | 2 | 1 |

The numbers are guesses, judged on one strip of "Plantasia" whose sound was made up from its map:
the picture is 1.7 times as bright a second after 0:49, its hue turned and its form opening, where at
0 nothing changes. The light that runs out from one place isn't told apart on it. The light rises
less than it is asked to, and is back near its level 4 s later as the new look spreads the body.
