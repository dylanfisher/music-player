# 0634. Hits answered when they sound

- **Date:** 2026-12-26
- **Status:** accepted, unseen live

## Context

The live trackers tell a snare 23 ms after it strikes, a hat 52 ms and a tom 110 to 260 ms (the plan
said 100), since each waits to be told apart; a frame adds up to 10 more. The map holds when each
struck ([0632](0632-the-map-keeps-hits-and-figures.md)). An answer must never come before its sound.

## Decision

**`HitsOnTime`** changes the drums' reading once, before anything in the director reads it. A kept
hit is put there when its sound is heard, and the live one that tells the same hit later is taken
out. So every reader (the snare's throw, the hat's sparkle, the toms and claps, impacts, the budget)
moves together, and none knows of it.

**Where the sound is.** The song's position is what the output has *taken*, ahead of the speakers by
the device's latency, and its reports are each some milliseconds off. The live features are of what
has *played*: the tap takes off the latency Core Audio gives. So each live hit is compared with the map's:
its position less its own wait, less the kept time, is how far the position leads the sound. The
least of the last 12 is the lead, with twice what they waver added. A kept hit is then answered on
the first frame by which a tracker with no wait would have told it, 6 ms after the kept time or
later. Made drums strike at most 4 ms after their kept time, and a clap 6, so none comes early.

**Sure** means 5 of the last 12 agree, and three quarters of those compared. A seek, a pause, a jump
of the position, another edit of the file, no map or no hits in it leave the live ones to answer, as
does a device later than 80 ms, such as Bluetooth, unless Map Lead takes that off.

**A kick stays live.** It is told at once, and counts only with a low onset, which the map lacks.

**`OwnRhythm`** has the pulse of a break, a two-step, a tresillo or half time fall on the section's
own kept kicks, snares, toms and claps, on the same frames and by their strength. A place of the
fixed pattern stands in only where nothing was struck within half a beat of it. On four of the
tracks 1,029 of 1,506 pulses then fall on a hit, where 58 of 1,509 did; the others stand in.

On five corpus tracks at 120 Hz, where sure: 1,334 snares, 3,788 hats, 348 toms and 11 claps, each
answered once, none early, none lost, at the same strength. The median from the kept time went from
33 to 11 ms (snare), 62 to 11 (hat) and 122 to 146 to 11 (tom). With reports made up to 20 ms late
and 30 ms of latency, the earliest came 4.7 ms after the kept time.

## Alternatives considered

- **The position less the latency Core Audio gives**: rejected. The engine doesn't expose it, the
  position wavers besides, and nothing would show that a file isn't the one mapped.
- **Moving each reader**: rejected. A dozen read the drums, and one missed would answer twice.
- **The map's hits alone where there is a map**: rejected. The live hits are what prove it.
- **The tom's pitch in the map**: not now. It makes every map again. A tom turns by the step the last
  one told had, so a run's turn is one tom behind.

## Consequences

- Four on the floor and straight parts keep the beat's own pulse, and a heard kick still leads it.
- The first 5 hits after a start, a seek or a pause are answered as they are told.
- Looks drift apart from the old run's, since some draws fall on other frames.
