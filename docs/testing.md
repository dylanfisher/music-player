# Testing

How the test runner behaves, for whoever reads its output. The commands are in
[AGENTS.md](../AGENTS.md), and `scripts/test` explains each of its forms at its top.

## Tests on a busy Mac

Several agents building and testing in their own worktrees push the Mac's load average far past
its cores. On 2026-12-10, with up to six builders, it ran 45 to 92 on 18 cores, and tests that
pass on a quiet Mac failed ([retrospective](retrospectives.md)). This section says ahead of time
which tests that hits and what to do about it.

**The GPU targets.** `./scripts/test --gpu-targets` prints the test targets that import Metal or
MetalKit. Only one of them runs at a time across all of this repo's worktrees: each takes a lock
in `/tmp`, so a parallel agent's run waits for it and says so
([ADR 0270](decisions/0270-soak-tests-and-gpu-test-lock.md)).

**The GPU budget.** A `--changed` pass fails when a GPU target takes more than a quarter over its
figure in `scripts/gpu-budget.txt` ([ADR 0272](decisions/0272-the-directors-own-module-and-test-timing.md)).
It measures the wall time of the whole test process while it holds the lock, so CPU that other
worktrees' builds and tests take counts against it. `VisualizerTests` takes about 7 s alone,
against 8 s, and took 11 to 28 s under that load.

**Timing-sensitive tests.** Tests that wait for something on another thread with a deadline (a
poll until `waitLimit`, a semaphore with a timeout), that sleep a fixed time and then assert what
has or hasn't happened, or that talk over a local socket. Under load the other side gets less
CPU and misses the deadline. On 2026-12-10 tests in `LibraryAnalysisTests`, `LibraryBrowserTests`
and `UPnPOutputTests`, among others, failed under load and passed alone.

**What the runner prints.** Each run prints the 1-minute load average and the cores when it
starts and ends. The Mac is busy over twice its cores. A run of test targets that starts on a
busy Mac first prints a notice that names the GPU targets. When a GPU target overran its budget
while the Mac was busy, at its start or end, a `--changed` pass prints "GPU budget not checked"
and doesn't fail for it. On a quiet Mac an overrun fails as before. `TEST_LOAD=<load>` stands in
for the load, for the script's own tests; don't set it to get past a check.

**A failure on a busy Mac.** If the failing test doesn't read what you changed, rerun it once
alone with `./scripts/test --filter <Suite>`. If it passes alone, it was the load: say so in your
report, with both results and both load lines. If it fails alone, it is real. Don't rerun it
until it passes, and don't loosen its deadline.

**The full gate needs a quiet Mac.** `./scripts/check` with no arguments runs every target and
the soak tests once, before a branch lands, so run it when no other agent is building. On a
busy Mac its notice says so instead of offering the rerun, and the GPU budget is never let off
there.

**Heavy GPU work goes to mbp2021.** A second agent's `VisualizerTests` runs, the soak tests, the
corpus renders and the frame-time runs go to the second Mac through `scripts/remote`, which runs
a command there under that Mac's own GPU lock ([CLAUDE.md](../CLAUDE.md)). A single agent's
edit-and-test loop stays here, where it is faster.
