# 0546. What a drop does to a shape, and the spin it keeps

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

The owner wants one shape to live through many swells, each acting on it its own way ("bursts into
fragments, gets cut in two, explodes, compresses and then comes apart, does a drastic color change,
strobes"), and a turning look to have momentum: a swell moves it, the next faster, "until eventually
it comes apart or explodes or does something else unique". And: "this is just one potential impact
of a track, not a rule. we never set hard fast rules, we want to allow behaviors to happen".

## Decision

**`DropVerbs`** (Drop Variety, 1): a drop that keeps the look draws among its four acts, little but
its burst, the shatter, the squeeze, a cut in two, a chain of detonations, another palette and hue,
and a strobe. All but the strobe and the quick cut are things the director had. The weights read the
size, the body and the track's own leanings; none but an act comes twice running. The strobe is
three flashes at 2.8 a second, under the three a second that is the limit for photosensitive
viewers, and at least 150 s apart.

A drop's cut (2026-12-26) lies across the picture and through the middle of the densest of the body, as
the last count saw it, less bent than a slow split's (ADR 0509), and pushes far harder as it lands. It
was drawn round the bound's middle, which often held little, and opened over a second. The count comes a
few frames late, as for the lead's part (ADR 0557), so where it lies may differ a little between two runs.

**`Momentum`** (Momentum, 1) is a property of the flock. A look that goes round takes spin from what
hits it, by its size, mostly the way it turns and at times against it. Drag and quiet take it away.
It is kept through a change of look, and runs down in one that doesn't turn.

- The pass only pushes particles along the way round, each by its own share. The form's pull is
  what bends their paths, so a faster ring sheds and its edge widens, by a third at 2.4 rad/s, with
  no rule for it; the middle keeps its place.
- The faster it goes the weaker the form's hold. A hit on a fast one may make it slip: by chance, by
  a drawn amount, for a drawn time, in places drawn anew.
- No swell is counted, no speed ends it and there is no list of endings. Often it only runs down:
  over three plays each, Untitled59 slips one to three times and three other tracks not once.

It runs in the pass of a drop's act, since the set of passes after the steer has 16 bits.

## Alternatives considered

- **A limit drawn for each showing, then one of four endings** — the plan's first form, rejected by
  the owner's note above.
- **An outward force by the square of the spin** — left out: a particle's own flight does it.
- **A pass of its own** — not needed, and it would take the set's last bit.

## Consequences

- With the camera and a drop's other answers over it, a slip may be hard to tell from a burst.
- While a flock spins its step takes about 0.5 ms more at 2M on `mbp2021`; at rest nothing runs.
- A kick adds a fortieth of a swell, so a long run of them can spin a ring up too.
