# 0448. Auditioning looks: two slots and the middle

- **Date:** 2026-12-18
- **Status:** accepted; the keys' numbering, the scroll's size and the share's ease are
  proposals, taken without waiting for the owner, for him to overrule
- **Amends:** [0447](0447-auditioning-looks.md) (a recall starts the mode as R and G do; a K
  snapshot during an audition records the audition's values)

## Context

Phase 99, item 26, slice 2. The owner, 2026-12-17, asked for "emergent inbetween states, too,
like combining two different looks". The plan's slice 2: keys 1 to 9 recall a kept look into
one of two slots, A and B, a recall filling the slot filled longer ago; scrolling moves the
share between A and B, 0 to 1, eased; W changes what the middle is, a blend
(`LookShape.mixed`) or a mingle (ADR 0281); a keep of a middle records its parents. Slice 1
left the audition's looks as panel values the director holds as a fixed look, and a K
snapshot taken during an audition recording the panel's values.

## Decision

**1 to 9 name the nine newest keeps whose verdict is kept, 1 the newest**, by their folders'
names, which are the times they were kept (`VisualizerSnapshots.recentKept`). A rejected keep
is never recalled. Newest first means the look just kept is always 1, at the cost of the
numbers shifting with each keep; so each recall writes a line in the director's log, the log
the window's other keys already answer in, naming both slots: the key, the track and the time
into it, and the keep's folder (`audition: A 3, Alphawave 7:24 (2026-12-17T21-22-05), B
empty`). No panel lists them. A number past the keeps kept, or a keep that doesn't read, says
so in the log and recalls nothing. A recall starts the mode as R and G do.

**A recall fills the slot filled longer ago**: A first, then B, then they alternate. The look
recalled shows alone: the share is set to its slot's end, and the screen eases to it as to a
roll (the numbers over the audition's ease, the axes by the director's hold), from whatever
was on screen. The share then waits at that end until the ease is done, so a middle always
starts from a parent the picture has reached.

**Scrolling moves the share**: down a page is toward B; a trackpad's whole way is 400 points,
about one long swipe, and a mouse wheel's notch a tenth (`LookAudition.shareChange`). The share
on screen closes on the share scrolled to as a first-order ease with a time constant of 0.25
s, so a scroll answers in the next frame but never moves the share further in a frame than
1 - e^(-dt/0.25) of what is left (about 6.5% at 60 fps), and is within 1% in about a second.
Within 0.001 of its aim it lands on it, so the ends are the parents exactly. Scrolling with
fewer than two slots filled says why in the log once, then nothing until another key. With
looks not auditioned (not a development build, or `--home`) the view passes the scroll on as
before; with the director off a scroll says nothing, since it comes as many events.

**The genes at a share** (`LookGenes.between`): each number at that share from A's to B's,
computed as `a * (1 - s) + b * s`, which is A's exactly at 0 and B's at 1. The six axes don't
mix by number, so the genes take the nearer parent's, A's under half. These are the values
the frames get, the director still moving its values around them (rule 7), and the genes a
keep of a middle records.

**The director holds the middle as a change from A to B stopped at the share**
(`Director.audition(middle:)`, `LookDirector.holdMiddle`): its shape is A's shape mixed with
B's at the share, its palettes A's and B's mixed at the share, its look B's as in any change,
but for the orbs' arrangement, which doesn't mix and is the nearer parent's (their count is
the genes' already). It is handed over each frame while the share is strictly between 0 and
1; at an end the look is that parent alone, the panel's fixed look as for a roll. While a
middle is held the director makes no change of look of its own (`changeLook` returns false)
and its hold of the panel's look waits. Events, hits and the camera's cuts run as they do.

**A blend** is that change as the director eases any plain change. **A mingle** is the same
change as a mingle (ADR 0281): each particle steers by A's look or B's, its side on its own
clock, the share of the flock on B's side following the share. The genes that aren't
per-particle, every gene since the mingle splits only the look's forces and shapes, are the
same in both: the numbers at the share, the flock's mean, as a mingle's forces average to the
blend's. W switches at once, as the director's own end of a mingle does (`unmingle`); it
starts as a blend each audition.

**Ending a middle eases.** When the audition stops handing one, by a recall, R, G, an arrow,
L, or the share landing on an end, the picture eases from the middle on screen to its nearer
parent over the hold's time, as a plain change, and the palette runs on to that parent's from
where it is; whatever comes next starts from the picture on screen. Leaving still eases back
to the director's look (rule 4).

**A keep of a middle** records, besides the verdict, the genes at its share and the snapshot,
`middle`: its parents, A then B, each the folder name of the keep it was recalled from and
that keep's genes, so it reads alone even if a parent's keep is deleted; the share on screen;
and its kind. A middle with both slots filled is recorded at its ends too. A keep that isn't a
middle has no `middle`. R or G from a middle rolls from the middle's genes; Left and Right
from a middle go back to the roll shown before it.

**K during an audition records the audition's values**, which the frame was drawn with, as a
keep does; off, it records the panel's as before. It was one line.

## Alternatives considered

- **The middle as panel values alone.** The panel holds one fixed look; two formations and
  two palettes at a share have no panel value, and adding some would put audition state in
  the tuning file.
- **The middle starting from the shape on screen.** A middle begun at the B end would then
  start from B's shape and never reach A's. It starts from A's, and the audition begins one
  only at a parent the picture has reached, where the two agree.
- **The share eased over a bar, as a roll.** Scrolling is continuous; a bar's lag would make
  it hard to stop where wanted.
- **The oldest keeps as 1 to 9, fixed numbers.** Stable, but the looks kept this session
  would be past 9 after the first nine keeps.

## Consequences

Three more stored values in `LookDirector`, read only while the audition asks. Off, the frames
hand the director no middle and nothing changes (rule 2). The keeps' JSON gains `middle` for a
middle. `VisualizerSnapshots.queue` is visible to tests, to wait for a read of the keeps.

## Tests

`LookMiddleTests`, each with the mutation it was seen to fail on: share 0 and share 1 are the
parents exactly (the share never landing on its end); the share eases, no number stepping
further in a frame than the ease's share of its way (the share jumping to its aim); a recall
fills the slot filled longer ago (a recall filling one slot); W switches blend and mingle in
the director, which holds the middle and changes nothing of its own meanwhile (W leaving the
kind; the director taking the kind the wrong way round); a keep of a middle read back gives its
parents, share and kind, and 1 to 9 read the newest kept (a keep dropping its middle; the keeps
read oldest first). Through the window, `TuningSnapshotTests`: 1, 1, W and Y keep a mingle
whose parents are the keep recalled (the keep dropping the capture's middle); K during an
audition records its values (K taking the panel's). `VisualizerWindowTests.theAuditionsKeys`
names 1 to 9 and W.

## Not done

Slices 3 and 4: breeding (H), and what reads the keeps. A middle between a look and a middle
of two others: a recalled middle is its genes, not its parents.
