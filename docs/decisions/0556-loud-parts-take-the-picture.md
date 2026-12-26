# 0556. What is loud takes the picture, and a drop's run-up

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

The owner's round 16, in Perc's "Tension": "more focus on obvious drum physics", and of the solo
before the drop: "could hit a lot hard and be more impactful, could strobe". In "Can't Buy Love": a
fast, dark guitar whose intensity should show, "and just as much after this ... completely cool
down before the drop". ADR 0555 plays both as intense. That alone moved the flock at its breakdown's
noise, with throws under a quarter of their range, and played the hush as fierce for two seconds.

## Decision

**`LoudLead`** (Loud Takes the Picture, 1) reads two things from the map, by degree: how far a fierce
part's drums stand over its voice and bass, and how far a fierce part has no drums. Either counts for
less where a track does it often, since then it is no solo.

- Under drums the flock's noise, flow and speed step back, the speed most while no drum sounds.
  A kick throws the body out (the release's throw), a snare is a gust across it and a tom one
  from a side of its own. The gust is a drop's push (ADR 0543), whose lobes and particles each take
  their own share. The kick's, the snare's and the toms' own throws go on under it.
- The tracker names few hits in a solo, so an onset of the mids or highs is a hit too.
- With no drums the same pass draws the body out and shears it by turns, each drawn.
- Hard music loses color and some light, and holds its edge hard.

**`DropRunUp`** (Run-up to a Drop, 1): over four bars a loud part's hits harden toward the drop. By
chance a run-up flashes the light on up to three hits, one flash of the strobe of ADR 0546 each, so
the two share one rest of 150 s and never pass three a second. Near silence in the last 8 s darkens
and slows the picture as far as the last bars filled it. The drop lets both go within a beat
and gives the light back a little over what it was.

**Fierce parts end where they ring out.** An intensity near none is not lifted, and quiet's rest (ADR
0548) reads the lifted intensity, so it no longer settles a loud guitar.

## Alternatives considered

- **The light rising on each hit** — rejected: hits come four times a second, over the limit for
  photosensitive viewers. The light goes down and stays down; what a hit throws is lit.
- **Local time (ADR 0547) for the stillness** — rejected: it slows the hit too.
- **A pass of its own** — not needed, and the set of passes after the steer is nearly full.
- **Drawing the body in for the hush** — rejected: a drop landed small after it (`DropLeadIn`).

## Consequences

- With no map, or one without its layers, nothing leads and nothing strains.
- A drop's own act takes the push from both.
- The tracker is about 0.1 s late with a tom, so its onset starts the gust and the tom's pitch
  seldom sets its way.

## Amended 2026-12-25: quick hits are one gesture

The owner, round 23, on "Love Alive": "it happens so quickly and in sucession, moving in all different
ways". In a replay of its map a hit about three times a second threw up to 80% of the flock a new way. Hits under about
half a second apart now share one way that turns by at most a radian a second and take a part of the
flock (`Gesture`, [ADR 0542](0542-each-bass-note-moves-its-own-part.md)). A hit
alone takes a part too. A solo's keep more of their own side and of the body.

## Amended 2026-12-26: the color comes back in a long part

In Josh Wink's "Don't Laugh" the drums lead for most of a minute, and the color stayed at a third of its own:
an orange body was brown and a violet one gray. The color's loss is for a solo, so three quarters of it
wears off from 3 to 8 s in, and
a break in it runs that back at half the pace. The light, the edge and the hits stay as they are.
