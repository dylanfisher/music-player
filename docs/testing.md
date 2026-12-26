# Testing

How the test runner behaves, for whoever reads its output. The commands are in
[AGENTS.md](../AGENTS.md), and `scripts/test` explains each of its forms at its top.

## Share tests of the director

A claim about what the visualizer's director picks (a look, a formation, a drop's move, a
drift) is a share test: it runs on a fixed range of seeds, 80 by default, and must hold on a
stated share of them, with `SeedShare.expect` in `VisualizerCorpusTests`, which runs the seeds
side by side and names the share and the seeds that failed. A test pinned to one seed the
director happened to pick for breaks whenever a change redraws the picks, though the claim
still holds on most seeds. To set the bar, measure the share at the tip and take a round figure
a little under it: 86% measured is a bar of 80%, 100% a bar of 95%. A claim that holds on under
75% of seeds is a question about the claim, not the test: don't convert it, raise it. Fewer
seeds, down to 40, when 80 take too long. Rules the director keeps on every pick stay checked on
every seed. Three kinds stay as they are: a test that the same seed gives the same result, one
whose claim holds on every seed by construction, and an exact match (a strength of 0 gives the
old picture exactly). The owner approved this on 2026-12-12.

## Shaders on an Intel Mac

A shader that builds on Apple GPUs can fail on Intel graphics, or hang the compiler, on some tries
and not others, and one kernel the flock can't go without that doesn't build keeps the visualizer
from starting; one that a single effect needs (`FlockOptionalKernel`) turns that effect off,
logged and named in the stats line. After a change to a shader, `./scripts/shader-check mbp2015`
builds every pipeline the app makes on such a Mac three times over, the lean steer kernels (ADR
0505) once, and names each that fails, hangs or takes over 10 s. It takes over an hour and isn't
part of `./scripts/check`. A new vertex or fragment function, or a library of its own, needs its
line in `ShaderList`; kernels in `FlockShaders.source` are found by themselves.

## Tests on a busy Mac

Several agents building and testing in their own worktrees push the Mac's load average far past
its cores. On 2026-12-10, with up to six builders, it ran 45 to 92 on 18 cores over the
stretch, and tests that pass on a quiet Mac failed ([retrospective](retrospectives.md)). This
section says ahead of time which tests that hits and what to do about it.

**The GPU targets.** `./scripts/test --gpu-targets` prints the test targets that import Metal or
MetalKit. Only one of them runs at a time across all of this repo's worktrees: each takes a lock
in `/tmp`, so a parallel agent's run waits for it and says so
([ADR 0270](decisions/0270-soak-tests-and-gpu-test-lock.md)). `./scripts/test --filter` takes
the lock when its arguments name a GPU target, or no target at all, so name the target:
`'^VisualizerTests\.<test>'`.

**Renderers alive at once.** A test with `.largeStack` waits for one of sixteen places before it
runs, so about sixteen renderers have their buffers on the GPU at a time. Without it a full run
with soak tests started about 311 test bodies at once, and on a 64 GB Mac their buffers took
59.7 GB of the 60.13 GB limit for several seconds, which failed unrelated tests with
`kIOGPUCommandBufferCallbackErrorOutOfMemory`
([ADR 0341](decisions/0341-a-gate-on-the-tests-that-draw.md)). A new suite that makes a renderer
needs `.largeStack` for this as for its stack, and a test that keeps a renderer in a static
defeats the gate. If a run still shows that error, read the GPU's "In use system memory" in
`ioreg -r -d 1 -c IOAccelerator` while it runs before you blame a test.

**The GPU budget.** A `--changed` pass fails when a GPU target takes more than a quarter over its
figure in `scripts/gpu-budget.txt`: `VisualizerTests` has 8 s, so it fails past 10 s
([ADR 0272](decisions/0272-the-directors-own-module-and-test-timing.md)). It measures the wall
time of the whole test process while it holds the lock, so CPU that other worktrees' builds and
tests take counts against it. By itself `VisualizerTests` took 6.9 to 7.3 s when its figure was
set, and one agent measured 5.5 s at load 57 to 68 later that day; under the stretch's load it
took 11 to 28 s.

**Timing-sensitive tests.** Tests that wait for something on another thread with a deadline (a
poll until `waitLimit`, a semaphore with a timeout), that sleep a fixed time and then assert what
has or hasn't happened, or that talk over a local socket. Under load the other side gets less
CPU and misses the deadline. On 2026-12-10 tests in the `AnalysisTests` target (the file
`LibraryAnalysisTests.swift`, since moved to `AnalysisTimingTests`), `LibraryBrowserTests` and
`UPnPOutputTests`, among others, failed under load and passed alone.

**What the runner prints.** A run prints the 1-minute load average and the cores when it starts
and ends. A run that tests nothing, because no test reads what changed or the inputs match the
last pass, and the flags that only print (`--gpu-targets`, `--soak-targets`) print no load line.
The Mac is busy over its cores' count. A run of test targets that starts on a busy Mac first
prints a notice that names the GPU targets. When a GPU target overran its budget while the Mac
was busy, at its start or end, a `--changed` pass prints "GPU budget not checked" and doesn't
fail for it, and `./scripts/check`'s last line says, in yellow, that it passed with the budget
not checked. On a quiet Mac an overrun fails as before. `TEST_LOAD=<load>` stands in for the
load under `--load` alone, for the script's own tests.

**A failure on a busy Mac.** If the failing test doesn't read what you changed, rerun it once
alone: its target with `./scripts/test --filter '^<Target>\.'`, such as `'^AnalysisTests\.'`, or
the one test with `--filter '<testName>'`. If it passes alone, it was the load: say so in your
report, with both results and both load lines. If it fails alone, it is real. Don't rerun it
until it passes, and don't loosen its deadline.

**The full gate needs a quiet Mac.** `./scripts/check` with no arguments runs every target and
the soak tests once, before a branch lands, so run it when no other agent is building. It then
runs the GPU targets a second time, by themselves and without their soak tests, and fails one
over its budget at any load. On a busy Mac its notice says so instead of offering the rerun.

**Heavy GPU work goes to mbp2021.** A second agent's `VisualizerTests` runs, the soak tests, the
corpus renders and the frame-time runs go to the second Mac through `scripts/remote`, which runs
a command there under that Mac's own GPU lock ([CLAUDE.md](../CLAUDE.md)). A single agent's
edit-and-test loop stays here, where it is faster. An agent whose commands are cut off at 3
minutes runs `./scripts/remote --start <host> <command…>` (or `./scripts/perf-lane --start
run|ratchet …`), then `./scripts/remote --wait` each time it exits 75, as with `scripts/check`,
and writes no polling loop of its own: on 2026-12-12 a hung one left mbp2021 idle for 40 minutes.

### What a landing waits for

On 2026-12-24 a finished performance pass waited three hours on a speed check that was a fluke and on
a test that failed without it too. For a branch that lands on a phase branch:

- **It waits for** its static checks, the suites of what it changed, and a look at its strips.
- **It doesn't wait for** the full visualizer run or the speed check. Both run on the landed branch in
  the background; what they find is fixed by a commit of its own, or the landing is reverted.
  A `--filter` run takes the `*Alone` suites along with the rest, and they fail there, so skip them
  and run them after: `--filter '^VisualizerTests\.' --skip 'Alone/'`, then `--filter 'Alone/'`.
- **The scripts hold this.** `scripts/test` and `scripts/remote` refuse a whole ChoreographyTests or
  VisualizerTests run on work that isn't on main or a phase branch yet (`scripts/landed-first`).
  `WHOLE_RUN=1` lets one through, for a change that nothing smaller can check.
- **One failure, one question first:** does it fail on the landing branch too? Run that suite there,
  alone, before looking for a cause. If it does, note it in the plan, land, and fix it by itself.
- **A slow row is timed again before anyone looks into it.** `perf-lane ratchet` does so itself.
- **Leave a worktree alone while a job of its waits to start.** `scripts/remote` copies it when it is
  run, not before, so a half-made edit goes along. Put a trace in a worktree of its own.
- **`scripts/perf-lane` goes to the other Mac by itself:** never run it through `scripts/remote`.
- **Not beside the open player.** GPU tests refuse to start on a Mac where MusicPlayer is open: a
  full run on 2026-12-26 took the owner's visualizer to 30 frames a second. Run them on the other
  Mac, or with `GPU_BESIDE_PLAYER=1` where nobody is watching.
- **Small runs only on the primary Mac** (Mac17,6). On 2026-12-26 its GPU stopped responding twice,
  minutes into a whole run of VisualizerTests: the first ended in a kernel panic, the second in a
  forced restart. `scripts/test` runs up to 15 named suites there, one run at a time, four tests
  drawing at once and no soak tests, and refuses more. Whole runs go to the other Mac:
  `./scripts/remote mbp2021 ./scripts/test --gpu-batches VisualizerTests`, which takes the target a
  few suites at a time. `TEST_GPU_HERE=1` lets any run through: only at the owner's word.
  A likely cause was found: `lookAround` left some threads out of a barrier the rest waited at, in
  frames whose size isn't a multiple of a tile's. It is fixed, but no run has shown it was that.
- **Keep the GPU's queue short.** Ask for the few suites the question needs, in one command.

Landing on main still takes the full gate.

**The visualizer's passes, timed.** On a quiet Mac, this writes
`.build/visualizer-perf/passes-<label>.txt`, a table for each particle count and look:

```
VISUALIZER_PERF_PASSES=<label> ./scripts/test --filter '^VisualizerTests\.PassTablePerfTests'
```

`VISUALIZER_PERF_COUNTS`, `_STATES` (any formation by its name too), `_SIZES`, `_HEADROOM` and
`_THINNING` narrow it. Each kernel is a row: its GPU ms when it runs, mean, p95 and worst, the
frames of 120 that ran it, and its share of the mean frame. The times come from a
[counter sample buffer](https://developer.apple.com/documentation/metal/mtlcountersamplebuffer)
on the frame's own command buffer (`PassCounters`), so they add up to the frame, unlike the
lane's passes on buffers of their own. Passes that overlap, such as the two tile passes in calm
music, share the time by which ended first: read them together. `render` is the last pass, less
its vertices. The app has none of this, and a GPU that can't sample where an encoder starts and
ends (`supportsCounterSampling(.atStageBoundary)`; Apple's do, some Intel graphics don't) says so
and times nothing.

**Two ways, by turns.** Two runs of that table apart also compare the GPU's clock, which falls as a
frame gets lighter. `TurnsPerfTests` draws both ways in one process. `VISUALIZER_PERF_TURNS=about`
gives each a frame in turn, for the work; `blocks` two seconds each at the display's pace; `window`
the same, presented in a window, and counts the refreshes missed. That one needs the Mac unlocked and
its display awake, and fails where no frame is shown. `VISUALIZER_PERF_WAYS` names the
old way, and `same` shows the noise.

**A slow frame after a pause is the GPU's clock.** The lane waits for a kernel that a state is the
first to need, 430 ms of the CPU's time where the swimmers join. The clock falls while the GPU has
nothing to do, and the frame after took 7 to 19 ms. 150 ms asleep before any frame slows the next
ten as much, and with the kernels already built the same frame took 4.5. The app builds them aside
and draws on, so it has no such frame.
