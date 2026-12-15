# 0376. The full gate runs two processes at a time, and its alone suites last

- **Date:** 2026-12-15
- **Status:** accepted
- **Amends:** [0182](0182-test-targets-run-side-by-side.md) (how many targets run at once),
  [0270](0270-soak-tests-and-gpu-test-lock.md) (how the GPU targets are scheduled)

## Context

The full gate (`./scripts/check`, no arguments) failed its `test` step on a quiet Mac twice.
Every failing target passed alone. It ran six targets side by side (the performance cores,
[ADR 0182](0182-test-targets-run-side-by-side.md)), the longest first, so the GPU targets
(`VisualizerTests`, `VisualizerCorpusTests`, which wait on one lock) sat in slots beside four
other heavy targets. Each test process uses several cores, so load reached 39 on 18 cores.
Tests with deadlines failed from it: `LibraryBrowserTests` waits that ran out after 84 s,
`HALOutputTests` DoP tests, `DiscogsTaggerTests`, a `LibraryTests` scan and a `SettingsTests`
file watcher. In one run a `LibraryBrowserTests` process also died with status 133 (a Swift
"Index out of range" fatal error under that load). `MusicReadingTests.theFrameworkRunsOnAGeneratedTrack`
holds a 5 s bound on one framework run; it fails at any load above about 12, including
the load its own target's other tests make.

## Decision

**The full gate runs two test processes at a time**: one stream for the GPU targets, one at a
time in the lock's order, and one for every other target. Two streams, not one, because the GPU
targets are the longest and the others fit beside them. `TEST_JOBS` still sets the number. A
`--changed` pass and the plain form keep the performance-core default and their GPU-first
order ([ADR 0272](0272-the-directors-own-module-and-test-timing.md)).

**A suite whose type name ends in `Alone` runs by itself, last.** Swift Testing runs a target's
suites side by side in one process, so no trait on a suite keeps its tests off the CPU their
neighbors use. `scripts/test` leaves each such suite out of its target's run (`--skip`) and,
after every target has ended, runs each one in a process of its own (`--filter`), one at a time,
with its output in `<target>.alone.log`. `./scripts/test --alone-suites` lists them. The
timed test of the Music Understanding framework moved into `MusicTimingAlone`; its 5 s bound is
unchanged.

No bound, wait, `TEST_TARGET_SECONDS` or test was changed, and nothing retries.

## Alternatives considered

- **`.serialized` on a suite of its own.** It orders the suite's tests, not the other suites in
  the process, which is where the load came from.
- **A load-aware limit.** The 1-minute load lags what the gate starts, so it would still start
  a target into a load it was about to make.
- **Running every target alone.** The slowest GPU chain sets the gate's time anyway; the other
  targets fit beside it.

## Consequences

- The gate's test step takes about as long as its longest GPU chain plus the alone pass,
  instead of the six-wide mix: see the report with this commit for the measured time.
- A new timing-sensitive test that can't share a process with its target's tests goes in a
  suite named `…Alone`.
