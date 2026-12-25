# 0583. The camera's rare moves, and its memory

- **Date:** 2026-12-24
- **Status:** accepted, unseen live; amends [ADR 0343](0343-the-cameras-score.md)

## Context

The roll and the pass through the flock were rows nothing played (`ShotMove`), waiting for a budget
that places them, and a returning section always took its first showing's pattern a size closer. The
owner wants the journey emergent ([ADR 0561](0561-where-the-camera-goes.md)), and "camera
memory should also be a potential option, but not a rule".

## Decision

**A rare move is drawn, not placed** (`CameraRare`). On a phrase's first beat where the camera is
free, a roll, a turn over the top or a pass through the form may start, by the track's own leaning to
each, which is none for one in three. A section's start in a loud part and the bars after a burst make
it likelier, and another just before makes it unlikely. Nothing else moves until a bar after its end.

**Each is a turn about the camera's own axis, over the finished way.** A half turn ends on the far
side, where a form's outline is the one it left, mirrored, so it still reads and no move back is
needed. The turn is laid on in the rig after the framing, the glide and the ceilings, so it crosses no
pole and nothing pulls against it. A roll stops where it was drawn to. A form with an up, a terrain
or the fountain, brings the view level, and no move starts on one, in the tunnel or on the mirror.

**A pass goes by the middle, not through it**: 0.45 to 0.75 of the flock's reach to one side, turning
toward the middle all the way, so the middle stays in the frame: it flies in, looks across the body
and backs out, in one eased curve. It ignores the floor, and the floor doesn't count its fog, which
would hold the camera back afterwards. None on calm music, from inside, on a figure read whole, or
from nearer than 1.6 reaches, where the eye would be in the body most of the way.

**What moves the camera under a move is smooth too.** None starts where a build is due before it
ends, and a build's push lets go through a short spring, not in one frame. The framing turns the view
no faster than the move under it does, and an eased step too wide for its beats arrives on a later
one: a return's other pattern had reached both.

**What a return does is one draw among five** (`CameraMemory`), laid with the plan: its first
showing's moves as they were, nearer, mirrored or slower, or something new. How much a track remembers
is drawn, and is nothing for three in ten. What comes back is a move, its turn, height and distance,
since the orbit has carried the camera on meanwhile; on a shape it is the view nearest to that.

Both are under Camera Explore. At 0 the camera and the plan are as they were, to the bit.

## Alternatives considered

- **A budget of moves on the top-ranked moments** (ADR 0343) — rejected by the owner: every song would
  have them in the same places.
- **The elevation carried over the pole** — rejected: the framing turns the camera hardest there, and
  the shape's views would pull it back.
- **A pass straight through, looking ahead** — rejected: it ends facing empty space and needs a second
  turn, which is a step in the move.
- **A lever each** — rejected: the chosen destinations' lever governs both.

## Consequences

- After a turn over the top the picture is upside down until another move, a new form with an up, or
  the end of the play.
- Memory needs a map whose sections return, and many have none.
- It works by section, not by riff or figure.
- Across two displays none starts, and one under way eases back as they open.
