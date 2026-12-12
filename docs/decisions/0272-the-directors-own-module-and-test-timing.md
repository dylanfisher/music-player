# 0272. The director's own module, and a time budget for GPU tests

- **Date:** 2026-12-10
- **Status:** accepted
- **Amends:** [0270](0270-soak-tests-and-gpu-test-lock.md) (what `.soak` covers, how
  `--changed` schedules GPU targets)

## Context

Phase 99t4. `Sources/Features/Visualizer` held 84 files, and more than half of them, the
director and everything it decides (looks, cuts, events, the orchestrator, the tuning panel's
model), used no Metal. Their tests still lived in `VisualizerTests`, which imports Metal, so
every one of its 503 tests waited on the GPU lock from ADR 0270. A one-line change to
`Director.swift` and one to `FlockShaders.swift` each cost about 76 s under
`./scripts/check --changed`, and `VisualizerTests` alone took 62 s. Run one at a time, 39 of its
tests took over 2 s, and the slowest, `theReadoutFitsThePanel`, took 23 s, all of it director
steps on the CPU.

Nothing said how long a GPU test may take, so the target kept growing until someone noticed.

## Decision

### The module: `Choreography`, in Core

**The director's files move to `Sources/Core/Choreography`.** They decide what the visualizer
does to music; `Visualizer` draws it. A Feature can't import another Feature
([map.md](../map.md)), so a sibling Feature module couldn't be imported by `Visualizer`. Core
modules may import each other and depend on nothing above them, and the director needs only
`Analysis`, `Log` and `Playback`, all in Core. The name says what the module does, the way
`Playback` and `Analysis` do, rather than naming its main type.

**59 source files are in `Choreography` and 29 stay in `Visualizer`.** Three files are split at
their seam:

- `ParticleTier`: the counts, speeds and constants go to `Choreography`. `count(for:)`, which
  reads an `MTLDevice`, and `gpuCores()` stay as an extension in `Visualizer`.
- `FlockCamera`: the framing math goes to `Choreography`. The renderer's `camera(...)` helpers
  stay in `Visualizer` as `FlockRendererCamera.swift`.
- `PianoKeys`: the keys and the notes they hold go to `Choreography`. The renderer's note reach,
  push and light stay in `Visualizer` as `FlockRendererNotes.swift`.

Pure code read three constants from `FlockRenderer`: `gridHalfWidth` and `formationAxis(_:)` move
to a new `FlockSpace`, and `nearPlane` moves to `FlockCamera`. `TrailCooling` and
`VisualizerSettings` move too, though only tests needed them on the pure side, so those tests
could move with them.

**What `Visualizer` and the app use is `package`, and nothing else is.** Every declaration began
as `package`, and the surface check then marked the ones nobody outside the module calls. Those
went back to internal. Structs built from `Visualizer` got explicit `package init`s, because a
memberwise init is internal. No Sources module uses `@testable`.

**28 test files go to `ChoreographyTests`, which imports no Metal.** Seventeen move whole. Eleven
are split, each half beside what it tests, and a test that needs a renderer or a device stays in
`VisualizerTests` (33 files). Six of those halves need a helper the other half needs too, such as
`DirectorTests`' `pattern` and `FlockShapeTests`' `target`. Each half keeps its own copy, a second
occurrence, which principle 3 allows.

**No Core module may import Metal, MetalKit or QuartzCore.** `scripts/arch.swift` enforces this
next to the AppKit rule, and `scripts/arch-test` plants each import.

**`--changed` leaves `VisualizerTests` out when only Choreography changed.**
`scripts/affected.swift --changed` doesn't follow the `VisualizerTests → Choreography` edge.
`Visualizer` reads Choreography's values, but `ChoreographyTests` checks them, and the type
checker catches a broken API. The plain form, and so the full gate, still runs both.

**`--changed` leaves `MusicPlayerTests` out when only Choreography or Visualizer changed**
(amended 2026-12-10). The app reaches both only through the window that hosts the visualizer,
and its suite of about 140 tests ran on every visualizer commit and flaked under load. Their own
test targets cover the change, the build still type-checks the app against it, and the full gate
runs the app's suite before a branch lands. A change to Analysis still picks it.

### Timing and the budget

**`scripts/test` records each GPU test's seconds** in `.build/test-logs/test-durations`, as
`<seconds> <target>/<test>`, and prints the ten slowest after a pass. Tests in a target run side
by side, so a test's time includes waiting on the main actor and the GPU. `TEST_GPU_ALONE=1` runs
them one at a time, so each test's time is its own.

**A GPU test that isn't `.soak` stays under 2 s when run alone.** After the move, four were over:

| Test | Alone, before | What changed | After |
|---|---|---|---|
| `theReadoutFitsThePanel` | 16.2 s | Moved to `ChoreographyTests`. The director runs off the main actor, and each distinct line is measured once on it. | not a GPU test |
| `pausesAcrossSeedsDoNotCollapseIntoClumps` | 5.3 s | `.soak`: twenty seeds on renderers of their own, and fewer would loosen the bound over the five rest kinds | soak |
| `eachShapeTakesTheFlockToItsPlace` | 3.6 s | `.soak`: seven formations of 600 frames, and the galaxy reaches 0.19 R of its 0.2 R only at the end | soak |
| `aVariantCrossfadeDoesNotJumpTheFlock` | 2.9 s | The faded run and the swapped run go at once | 1.4 s |

Run alone, the slowest is now `darkTrailsCutBlackLinesIntoAFullFrame` at 1.9 s.

**A `--changed` pass runs the GPU targets first, by themselves, then the rest.** It fails when a
GPU target takes more than a quarter over its figure in `scripts/gpu-budget.txt` for this Mac's
model (`sysctl -n hw.model`). The time counts only while the target holds the lock, so a wait for
another worktree doesn't count. Running the GPU targets by themselves makes the figure theirs: in
the first pass after the move, beside `ChoreographyTests` and `AnalysisTests`, `VisualizerTests`
took 41 s, against 7 s alone. A model with no line isn't checked. The plain form and
`TEST_GPU_ALONE` don't check the budget, except the full gate's plain form (amended below).

**The figure for a Mac17,6 is 8 s.** It replaces 36 s, from 2026-12-09 with the three ADR 0270
soak tests gone, and about 70 s with 503 tests just before the move. Three runs by itself took
6.9–7.3 s, and `$SECONDS` counts whole seconds. A part that adds GPU time on purpose records a new
figure, with the date. A test planted to sleep 12 s failed the pass, and a 6 s one, hidden by the
tests beside it, didn't.

### The budget on a busy Mac (amended 2026-12-10)

With up to six builders in their own worktrees the load average ran 45 to 92 on this Mac's 18
cores over the stretch, and `VisualizerTests` overran its budget at least 11 times in it, at 11
to 28 s against 8 s; the loads at the failures themselves weren't recorded. The budget times the
whole test process, so CPU other worktrees take counts against it. By itself the target took
6.9 to 7.3 s when the figure was set, and 5.5 s at load 57 to 68 later that day. Timing tests in other targets failed under the same
load and passed alone, and each agent worked that out for itself.

**The Mac is busy when its 1-minute load average is over twice its cores** (`busy_per_core` in
`scripts/test`, read from `vm.loadavg` and `hw.ncpu`): 36 on this Mac. At one times the cores the
CPU is just full, and one agent's own build and tests take it there; twice leaves that run
quiet. The lowest load recorded in the span the failures came from was 45, so every failure
seen comes out busy.
The 5.5 s at 57 to 68 shows a busy run can still pass, which is why an overrun under load is
reported rather than trusted, and not why the line is higher: no failure was recorded with its
own load, so the line sits below the whole range.

**Amended 2026-12-12: busy over once the cores, 18 on this Mac.** With four or five builders in
worktrees, `VisualizerTests` overran its 12 s budget in three `--changed` passes at loads of 26
to 36, below the old line of 36, and the orchestrator waived each one: the Mac was loaded, and
none of the three changes touched the tests' cost. A check that is always waived costs a round
trip and tells nothing. One agent's run alone stayed well under 18 that day (2.6 at the start
and end of one). The full gate's budget pass, on a quiet Mac at any load, is unchanged, so the
figure is still held before every landing.

**Every run prints the load when it starts and when it ends.** A run of test targets that starts
busy first prints a notice: timing tests and the budget are unreliable, the GPU targets by name
(from the same `gpu_targets` that picks the lock's targets), and to rerun a failure in a test
that doesn't read the change once alone with `--filter`, reporting both results.

**A GPU target that overruns while the Mac was busy isn't failed.** The load is read when the
target takes the lock and when it ends, and the higher one counts. The pass prints "GPU budget
not checked: the Mac was busy (load N); rerun on a quiet Mac" for it, and again at the end. It
lists the target in `.build/test-logs/gpu-budget-unchecked`, which `--budget-unchecked` prints,
and `./scripts/check` then ends, in yellow rather than green, with "passed, but with the GPU
budget NOT checked for <targets> because the Mac was busy", so the pass isn't read as a whole
one. Below the line the check is the same comparison as before, on the same figure, so a quiet
Mac's budget is not loosened at all.

**The full gate holds the budget at any load.** Its plain pass runs the soak tests, which the
figure leaves out, so with `TEST_FULL_GATE=1`, which `./scripts/check` sets with no arguments,
`scripts/test` then runs the GPU targets that pass ran a second time, by themselves and without
their soak tests, and holds them to the figure. On a busy Mac an overrun there fails and says
the full gate needs a quiet Mac, and its busy notice says so too. The second run costs one
`VisualizerTests` run without soak tests, about 7 s on a quiet Mac, so landing always includes
one budget check, taken on a quiet Mac.

`TEST_LOAD` stands in for the load under `--load` alone, so `scripts/test-test` can try the busy
notice on a quiet Mac and the quiet one on a busy one; every other form, and `./scripts/check`,
drops it, so one left in the environment changes no real run. The budget's own entry points,
`--gpu-budget` and `--check-budgets`, take the loads as arguments and from a stand-in log
folder. [docs/testing.md](../testing.md) explains all this to whoever runs the tests.

**`--filter` takes the GPU lock when its arguments name a GPU target**, as a run of the target
does; before, a rerun of a GPU suite alone ran beside another worktree's GPU tests. A filter by
a test's name alone can't be told from a CPU test's without listing every test, so it takes no
lock, and the docs say to name the target.

### Results

`./scripts/check --changed`, wall time, on the same Mac:

| One-line change to | Before | After |
|---|---|---|
| `Director.swift` | 76 s | 70 s, with no GPU test: `ChoreographyTests` takes 56 s and runs beside `MusicPlayerTests` |
| `FlockShaders.swift` | 77 s | 36 s: `VisualizerTests` takes 7 s |

## Alternatives considered

- **A Feature module beside `Visualizer`.** Features can't import each other, and this rule
  keeps them independent.
- **`@testable import` instead of `package`.** It would let tests reach what `Visualizer`
  reaches. The surface check would no longer show which values `Visualizer` actually uses.
- **One shared test-helper file for both test targets.** It would need a third target or a symlink
  for six small helpers on their second occurrence.
- **A budget per test.** A test's time beside others measures the queue, not the test. The
  target's wall time holding the lock is what other agents wait on.

## Consequences

- The director's tests run without the GPU lock, beside another worktree's `VisualizerTests`.
- `ChoreographyTests`' long director runs, such as `theMelodyPaletteComesNoMoreOftenThanAsked` at
  21 s and `tenMinuteCalmAndHardRunsMoveAllOrchestratedValuesSmoothly` at 17 s, now set the time of
  a director change. They use only the CPU, and no budget holds them.
- A target past its figure fails `--changed`. A GPU test over 2 s alone is caught by
  `TEST_GPU_ALONE=1` or in review, not by a check. Either way, the fix is to make the test smaller
  or make it `.soak`, saying why in its comment.
- `scripts/test-test` checks the per-test parsing and the budget's pass, fail and missing-figure
  cases. `scripts/affected-test` checks the `--changed` skip.
