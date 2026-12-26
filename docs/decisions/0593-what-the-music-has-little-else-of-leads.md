# 0593. What the music has little else of leads

- **Date:** 2026-12-25
- **Status:** accepted; not yet seen live

## Context

The owner, on a solo piano ("The Homeless Wanderer"): "it's not clear how a piano note in a solo piano
performance is impacting the visualization", and of its drops: "it's just a bit of a louder or slightly
more intense piano part, not like a dubstep drop", and "i don't like that particular drop style (the
chain explosion) because it often looks scripted".

In 0.3 s a loud note moved its place 0.006 body radii, where the flock moves 0.003 to 0.006 by
itself, a soft one 0.001 to 0.003. The steer's push is lost to the flock's top speed, to its rest in
quiet music (ADR 0548) and, in a showing of swimmers (ADR 0488), to swimmers feeling no note. All 17
drops were found swells (ADR 0541), at sizes 0.63 to 1.49 by their rank alone.
Each chain, up to 2 a play, started with a swell: `chain` is one of the verbs a drop takes.

## Decision

**One measure of how far a piano is all there is** (`NoteLead`): how sure the piano is, less as the
map's drums, voice or bass are strong and as the track is hard, eased over 1.5 s with no threshold. By it:

- A pass of its own after the steer (`NoteLeadShaders`) drives a note's place out for a quarter of a
  second and back, still as forces. Each particle takes its own share, the edge is torn, and what
  lies round it goes a little the other way. It moves swimmers too, and wakes the place from the
  rest. The light goes with the move and keeps the flock's own colors.
- A loud note swells or presses its key's place; Rift Punches had opened a rift elsewhere (ADR 0499).
- A soft note is up to half the size of a hard one. Each key keeps one place a track, on the body
  and not the frame. The notes of a fast run are smaller and all go outward.
- A chord is answered as one note a little stronger than its loudest (2026-12-26): its notes share the
  strength out, so each alone read as a soft one. Only its newest lane has the whole; with all of them at
  it a middling chord threw jets off the body. A place past what a close camera shows is drawn in.
- What the drum tracker hears goes, and so does the chance of a macro-event, a collision or a snap.

**A drop has a stature** (`DropStature`) beside its rank: how hard or how drummed the music is
(`BigHits.driven`), and for what that leaves, part of how loud it is on an absolute scale. It sizes the
drop, and what it lacks counts as gentleness does (ADR 0552). `BigHits.power` isn't used whole: it is
low in calm music, and the swells of Untitled59 and Untitled60 are to stay whole.

**A chain needs real drums in hard enough music.** `DetonationCue.fits` goes to 0 on a soft track and
where the map's drums are weak. By it a drop's verb is no chain there, and the drums heard start
none: the owner's snapshots show the tracker hearing toms or claps in the piano.

## Alternatives considered

- **A new kind of answer for a solo**, rejected: the owner saw the ones there are at 1:32 and asked for
  more of them.
- **The notes punched through the flock again**, rejected: round holes through the middle were why
  they went (ADR 0441, ADR 0499).
- **A harder push in the steer**, tried: 2.5 times the push moved the place no more than the flock
  moves by itself.
- **A rule for classical or piano tracks**, rejected: a break where one instrument is left leads the
  same way, by degree, and a tag says nothing of the part playing.
- **Dropping the found swells on such a track**, rejected: the music does rise there, and a small
  answer to it is right.

## Consequences

A hard track with no drums layer in its map, as Untitled59's, keeps its drops, by its hardness, and
sets off no chain. With no map a piano leads by its own confidence and the track's hardness heard.
