# 0651. A drum's push in one pass

- **Date:** 2026-12-26
- **Status:** accepted; extends [ADR 0586](0586-a-hits-pushes-between-the-turns.md) and
  [ADR 0613](0613-a-strike-without-the-idle-hits.md)

## Context

A strike gives two parts of the flock a hit's pushes between their turns. In "Billie Jean" and
"untitled12" at 4M and 5120x2880 on an M1 Max, 45 of the 48 slowest frames in 8 s have one. A frame
with one took 1.7 ms and 1.3 ms longer than one without:

- **The strike itself**, 0.5 ms a part in "Billie Jean". It worked each hit out twice: now, and as of the
  part's last turn, so as to take back the light and speed it gave then.
- **Two passes after it**, 0.3 ms a part: a list of the struck particles, and how each of them answers
  by what it hears of the music (ADR 0640), which runs through nearly every song.

## Decision

- **The same hit is worked out once.** Where the kick, the snare, the hat and the release are those of
  the part's last turn, or there were none then, what they gave is what they give now by the ratio of
  their sizes. A strike with another hit works both out, in a kernel of its own (`StrikeIdle.anew`).
- **What a particle hears is in the strike's kernel** (`StrikeIdle.listening`), after the strike's own
  push, so the list and the pass run only for a rift, a detonation, a slam, a collision or a snap.
- **At a part's turn just after a strike it joins the other passes after the steer**, by a time of its
  own in its first lane: the seconds since the part last felt a hit. It had a pass to itself there. So had
  the flocks that live by themselves, where it now shares the pass that gives them their light.
- **The pulse's lumps come with the turns alone.** They are a slow swell, whose noise took 0.08 ms of a
  struck part.

With the smaller groups of ADR 0620, by turns in one process at 4M, 3456x2234, on an M1 Max, in ms:

| | mean | 95th percentile | frames with a strike |
|---|---|---|---|
| "Billie Jean", 1:50 | 7.11 to 6.66 | 9.33 to 8.87 | 7.89 to 7.27 |
| "untitled12", 1:30 | 5.30 to 5.01 | 6.49 to 5.84 | 6.32 to 5.65 |
| "Where Did You Sleep Last Night", 0:50 | 5.71 to 5.72 | 6.95 to 6.70 | 7.13 to 6.78 |

## Alternatives considered

- **What a particle hears at the turns alone**: not tried. It would save more, but an area that hears the
  drums would answer a kick up to 50 ms late.

## Consequences

A particle's pick of a throw is by its place now, not where it was a turn ago, a difference under 1e-6 in
nine tenths of the flock's speeds (`LeanStrikeTests`). The lumps swell at 20 steps a second in the parts
a hit strikes, as they do in the rest.

Another answer that runs through most songs belongs in the strike's kernel, not in `AfterSteer.sudden`,
where it brings the list and a pass over the struck parts with it.
