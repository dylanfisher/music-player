# 0547. Parts of the flock run on their own time

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

The owner wants parts of the flock to "slow way down, almost to a pause, potentially very quickly
... while other particles remain at speed" (plan entry 4y), and allowed a trial of local time under
rule 17 "at least to see how it looks".

## Decision

**A particle takes a share of its step.** Whatever the steer and the passes after it did to its
place and velocity, it keeps that share of the change and loses the rest (`LocalTimeShaders`). Its
velocity stays, so on release it goes on at the speed it had. The steer kernel is untouched.

**Two passes, one before the steer and one after.** The steer writes over the velocity, so the first
pass keeps it, with the share, in 8 bytes a particle, made the first time something is held. By
halves (ADR 0536) the first pass also holds back the half that only coasts, after it has moved.

**Before the spheres.** A sphere's contact stays last (ADR 0544): a sphere that moves onto a held
particle pushes it out, and nothing pulls it back in.

**A hit frees what it strikes.** A particle the hit's light is on takes its step whole, so drums land
at full strength in a held region, and open it where they land.

**Drawn as slow as it moves.** Streaks read the stored velocity, which stays high. While a hold
runs, `densityDrag.w` tells the draws the step's length, and they shorten each streak to how far the
particle really went. At 0 they draw as before. Slow trails keep reading the stored velocity: they
light what is slow, so a caught region would draw trails it hadn't.

**Never the whole flock.** 12 to 30% of a region's particles, by their own numbers, don't stop, and
the region is one uneven side of the body that drifts.

**When** (`CatchRelease`): the sound stopping, a bass note held for 0.9 s, the last beat before the
drums come in, or a snare for under a beat. Each is a chance the track leans its own way, and 7 to
32 s of rest follow. None within two bars of a drop, in a build or a stop, or beside a burst. A hit
lets it go. In calm music it comes and goes over most of a second (rule 6).

The lever is Catch and Release, default 1; at 0 nothing runs.

## Alternatives considered

- **A lower speed limit.** On release a particle would have to speed up again from nothing.
- **The share worked out again in each draw.** The step's own displacement says it already.
- **Storing the slowed velocity.** The share would have to be stored to undo it, and the flock's
  neighbors would read a region at rest and stop too.

## Consequences

Neighbors still read a held particle's stored velocity. Pushes on a held particle that no hit's
light marks (the bass's notes, a drop's act) mostly don't move it. Pushes kept and let go at the
release, the plan's next step, aren't built.

On an M1 Max at 2M, with a hold on against off, mean / p95: 7.2 / 9.8 against 6.8 / 9.5 ms at 60 Hz,
4.7 / 7.1 against 4.2 / 5.9 at 120 Hz.
