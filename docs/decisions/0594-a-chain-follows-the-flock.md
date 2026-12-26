# 0594. A chain of detonations follows the flock it is in

- **Date:** 2026-12-25
- **Status:** accepted, unseen live; amends [0540](0540-a-chain-of-detonations.md)

## Context

The owner, of a chain on solo piano: "i don't like that particular drop style (the chain explosion)
because it often looks scripted. drops and other behavior are reflections of the track, not
pre-scripted". Measured over eight chains of ADR 0540:

- Two presses of E on one track, 3 s apart, gave the same four blasts to the millisecond, of the
  same sizes and radii. Only the places differed.
- On drums, one blast fell on every hit: eight, 0.48 s apart, on a four on the floor.
- A course drawn at the start set their number and order, so radii rose evenly to a largest.
- Every hop was 0.5 to 0.85 body radii, and every radius 0.24 to 0.53.
- The first blast came 0.15 to 0.42 s after the hit that set it off.

## Decision

**The front sets off the next.** Nothing about a chain's course is drawn when it starts. Each blast
sends a front out through the flock. A kernel scores the cells on it by how dense the flock is
there and how fast the front drives it outward, times the chain's heat. A cell goes off where that
beats a lot of its place's own. So a thin or still flock ends a chain after one blast, and a dense,
driven one carries it on. A front may set off one each way, which is how a chain branches, and
each pocket lit leaves the next less likely, until the flock has gathered again.

**The drums time and size it.** A chain blows at once on the hit that starts it, or E on the
loudest drum of the last beat or so. A pocket a front
lit is drawn in and blows on the next drum, sized by that drum, by the density it stands in and by
the heat left. With no drum in time its own heat sets it off, sooner the hotter, or it goes out.

**The heat leaves over beats.** It falls over 2 to 6 beats, by how hot the drums had made the
flock, and faster once they stop. Loud drums heat it again, each less than the last, so a chain
follows a drum solo for bars but not for good. A fill's chain keeps hot to its end, whose drum is the last and is
large only if that drum is.

**A blast vents to where the flock is thin**, and the smaller it is, the softer its front. A large one also throws faster and further out of the
body: the first form of this let a loud break only dent it. After
the first blast the other drums' answers give way by 0.14, not 0.4, so the picture goes on.

**All of it runs on the GPU** (`DensePockets`), in the step it is for. The CPU
gives it the drums, the heat and a seed (`Detonation.Frame`), and doesn't know how many went off.

## Alternatives considered

- **Reading the density back to the CPU**, as the occupancy is — rejected: it comes a frame or more
  late, up to 30 steps in a track's render, and later on a busy GPU, so one seed would no longer
  give one run.
- **Drawing the course with more variety** — rejected: a list with more entries is still a list.
- **Letting any dense place go off on a drum** — rejected: nothing then joins one blast to the next.

## Consequences

- The director counts a chain as running until its heat is gone, though the flock may have ended it
  sooner. The wait after it counts from its last drum, up to 1.2 s back.
- The kernel over the grid runs in each step of a chain, not only as a pocket is looked for.
- When a chain may start is as in ADR 0540.
