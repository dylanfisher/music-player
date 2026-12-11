# 0270. Soak tests and a GPU lock across worktrees

- **Date:** 2026-12-09
- **Status:** accepted
- **Amends:** [0122](0122-incremental-test-step.md) (what `--changed` runs),
  [0171](0171-a-changed-pass-updates-the-test-stamp.md) (when `--changed` updates the stamp),
  [0182](0182-test-targets-run-side-by-side.md) (how `scripts/test` schedules targets)

## Context

`VisualizerTests` grew to 159–260 s per run while every other target stayed under 40 s and
incremental builds took about 4 s. Sampling the slowest test (`theLitShareHoldsOnACalmSignal`,
103–206 s) showed 95% of its test thread waiting in `-[MTLCommandBuffer waitUntilCompleted]`.
Every Metal test in the target shares one GPU, so Swift Testing's parallelism does not cut wall
time, and two agents running `VisualizerTests` in separate worktrees at the same time double each
other's run time (the same test ranged from 37 s alone to 206 s under contention).

Three long GPU simulation tests accounted for most of the target's wall time:

- `theLitShareHoldsOnACalmSignal` (3 × 240 s of simulation at 300k particles: 37–206 s)
- `hardTechnoStaysTightWithoutCollapsing` (11 formations × 150 s at 250k particles: 52–75 s)
- `aThinnedFieldDoesNotPulseTheFrame` (2 × 1M particles with per-frame pixel readback: 52–56 s)

## Decision

**A `.soak` test trait skips long GPU simulations during `--changed`.** `Tests/VisualizerTests/Soak.swift`
defines `ConditionTrait.soak`, which runs only when `TEST_SKIP_SOAK` is empty or unset.
`./scripts/test --changed` sets `TEST_SKIP_SOAK=1`; the plain `./scripts/test` and the full gate
leave it unset so soak tests always run before a branch lands.

**`--changed` does not update `.build/test-pass` when any target it ran contains a `.soak` test.**
Otherwise a `--changed` pass that skipped soak tests would cause the full gate's `./scripts/test`
to skip the target too, amending [ADR 0171](0171-a-changed-pass-updates-the-test-stamp.md).

**`theLitShareHoldsOnACalmSignal` runs at 150k particles instead of 300k.** Halving the particle
count halves its GPU work while keeping the lit-share and contrast margins (0.09 contrast margin
against the 0.04 requirement, vs 0.12 at 300k; 75k narrowed to 0.05 and shorter spans failed the
contrast check).

**Targets that import `Metal` or `MetalKit` take a cross-worktree GPU lock.** `scripts/test`
takes an atomic `mkdir` lock under `/tmp/music-player-gpu-<hash>.lock` keyed by
`git rev-parse --path-format=absolute --git-common-dir`, storing its PID in `pid` inside the
lock directory and removing the directory on exit. If the lock exists and its recorded PID is no
longer running (`kill -0`), the waiter clears it. A second worktree waits instead of doubling both
runs' GPU time and risking the 600 s per-target limit ([ADR 0213](0213-a-time-limit-for-each-test-target.md)).
The waiter names the holder's PID and command, and gives up with an error after
`TEST_GPU_LOCK_SECONDS` (an hour by default): an orphaned run that sleeps on holds the lock as
long as it lives, which no `kill -0` can tell from a long one.

**Inner-loop iteration uses `./scripts/test --filter <Suite>`.** `AGENTS.md` directs agents to
iterate on one suite with `--filter` and run `./scripts/check --changed` at commit.

Without the three `.soak` tests, `VisualizerTests` dropped from 159–260 s to 36 s under
`./scripts/check --changed` (63 s under GPU contention).

## Alternatives considered

- **`/usr/bin/shlock` for the GPU lock.** On macOS, `shlock` fails to clear stale locks from dead
  PIDs (`lock time changed ... >= 0`), which would deadlock future runs after a `SIGKILL`.
- **Building `Visualizer` optimized in debug test runs.** Profiling showed the test thread spends
  95% of its time waiting on the GPU, not in unoptimized Swift.
- **Shortening `theLitShareHoldsOnACalmSignal` to 120 s.** Haze banks build slowly; at 120 s the
  contrast check failed (margin 0.016 against 0.04).

## Consequences

- Every `--changed` run on `Visualizer` skips the three `.soak` tests and leaves `.build/test-pass`
  unwritten, so the full gate before landing runs `VisualizerTests` in full.
- Two agents testing `VisualizerTests` in parallel worktrees serialize on the GPU lock instead of
  contending. Non-Metal targets still run in parallel.
- `scripts/test-test` checks the soak-target picker, the GPU-target picker, live-lock blocking,
  and stale-lock recovery.
