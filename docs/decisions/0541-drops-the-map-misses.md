# 0541. Drops found in the map's intensity

- **Date:** 2026-12-23
- **Status:** accepted; how intense the music is sizes them too, [ADR 0593](0593-what-the-music-has-little-else-of-leads.md)

## Context

The owner's round 14: Stealing Fat stops for 2.5 s and comes back whole at 0:55.8, "missed this
drop, which is a big one", and in Untitled59 "each swelling is basically its own drop". The map
names a drop by its sections, which are at least 8 s or so long: a short stop is inside one, and
a track of swells reads as breakdowns, for their average.

## Decision

`FoundDrops` reads the stored map as the plan is laid: no analysis pass, no change to its shape.
The map scales the intensity to the track's own quietest music; the finder takes the loudest
twentieth as 1 and follows the turns of at least 0.45.

**A stop** falls by at least 0.72 of that range, in the level by over 0.1 or the low bands by over
0.22 (amended 2026-12-23: C0001's drums thinned for two bars, and it read as a drop), is
low for 0.8 to 8 s, is back within 2.8 s and then stays at 0.75 or more for 4 s. The three largest are drops, 64 beats from another drop. The
averaged intensity is up to 1.5 s late, so the drop is where the level and the low bands, which
the map doesn't average, reach 0.9 of their loudest, on the nearest beat. Its build is its stop.

**A track made of swells** (now a degree, read round each moment, ADR 0560) is under 0.4 of its range half the time and rises by half of it twice a
minute, eight times or more. Each swell is then an event, and the map's own drops and arrivals,
some of the same swells, go. A swell's time is the hardest attack near its top, else its height;
it is built up to from where it begins, and the largest rise is the largest drop.

Both fire as planned drops do. A track whose own drops matter little gives them 0.7 of the weight a
drop-led one does, since the map scored it without them. On calm music each is a swell with no
burst (rule 6). They leave alone what follows the map's sections: a section's look, the opening
and the rule for live bursts.

Drops before and after on the maps of round 13 and 14's tracks: Glob 2 and 3, Hardcore Raver 1 and
2, spectrums 8 and 10, Stealing Fat 0 and 1, Untitled59 0 and 61 (it had two arrivals), Voodoo
Curse 3 and 4 in one mix and 1 and 1 in the other, ESP 1 and 1, Wake Me 0 and 1.

**A look lives through 5 to 9 swells** (amended the same day). The owner, live: the swells often
"change scenes/shapes, and i think this happens too often". Sections, phrases and the bands' caps
changed it between swells too. Now only a swell does, once the look has been through its drawn count;
a takeover still ends, and a cut may still move another axis than the formation.

The switch is Missed Drops, on by default. Switching it lays the plan again.

## Alternatives considered

- **Shorter sections in the map** — rejected: looks, the camera and the arc follow sections, and
  the stored maps would all be made again.
- **Every rise on every track** — rejected: spectrums turns 58 times, and already has 8 drops.
- **The largest hit or the riser's end** — rejected: Untitled59 has one largest hit, and most
  risers end on nothing.

## Consequences

- The limits come from ten maps. A track between the two kinds gets at most three stops.
- A stop shorter than about 0.8 s stays a fill's or a rest's to answer.
