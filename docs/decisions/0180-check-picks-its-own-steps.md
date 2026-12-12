# 0180. `./scripts/check --changed` picks its own steps

- **Date:** 2026-11-09
- **Status:** accepted

## Context

[ADR 0171](0171-a-changed-pass-updates-the-test-stamp.md) left choosing the gate's steps to
the agent, which read a table at the top of `scripts/check` and named them. From 2026-11-06
to 2026-11-09 agents still ran the full gate 376 times (a median of 69 s each, 7.5 hours in
all), against 168 runs with named steps. A run came out wrong in two ways. An agent missed a
step and fell back to the full gate: a new helper script with a README row ran every test,
though only `links` reads either file. Or it named every step every time: the gate subagents
named nine steps on each commit.

Landing also ran the gate twice. The gate subagent ran nearly every step in the worktree, then
the orchestrator ran the full gate there again with no edit in between, because
`docs/plan.md` asked for the gate in step 3 and again in the phase-gate list. The test stamp
didn't follow the branch either. Each checkout keeps its own `.build/test-pass`, so after main
was fast-forwarded to a phase, the next gate in main reran tests the worktree had just passed.
The README commit above ran 64 of them.

## Decision

**`./scripts/check --changed [ref]` picks the steps.** It lists the files changed since ref
the way `./scripts/test --changed` does, and `steps` in `scripts/check` maps each path to the
steps that read it. That function replaces the table, so the mapping is written once, as code.
A deleted path also picks `map` and `links`, `scripts/check` itself or `.xcode-version` picks
the full gate, and the test step becomes `./scripts/test --changed ref`, which skips itself
when no test reads what changed. Format's script list and residue's file list moved into
arrays that both the steps and the picker read. `--which` prints the picked steps for paths on
standard input, and `scripts/check-test` checks planted cases.

**The full gate runs once per branch,** run by whoever lands the branch, just before it lands.
AGENTS.md and `docs/plan.md` say so, and every other run is `--changed`.

**A post-merge hook carries the stamp.** `scripts/post-merge`, linked by `./scripts/setup`,
copies another worktree's stamp into this checkout when the merge leaves it at the commit that
worktree has checked out. The stamp hashes every input, so a copied stamp still reruns
whatever differs. `scripts/post-merge-test` checks it in a scratch repository.

**`--changed` formats the changed Swift files before it lints them** (amended 2026-12-10). Of
28 failing check runs on 2026-12-10 whose output was readable, 11 failed `format`: the step
reported layout the formatter would have fixed, and each cost the agent a round trip. Under
`--changed` the format step now runs `swift format format --in-place` on the changed and
untracked Swift files the lint reads (`Package.swift`, `Sources`, `Tests` and `format_scripts`)
that still exist, with the same `.swift-format`, prints the ones it rewrote, and then lints as
before. Just above the pass or fail line, the summary names the rewritten files, to stage. A
run with no changed Swift files says so. A rewritten file with changes already staged fails the
step, "staged copy is unformatted: git add <files>", since a commit would take the unformatted
copy; a file with nothing staged doesn't. A file swift-format can't parse fails the step too,
after the files it rewrote are named. The full gate still only reports, so the gate before
landing changes no file. `--format-changed` formats the paths on standard input, for
`scripts/check-test`.

**A named `format` step formats too** (amended 2026-12-11). From 2026-12-10 20:10 to
2026-12-11 18:14 agents ran `./scripts/check format` 123 times. That form only reported, and 33
of the 42 failing check runs that named `format` were it, some for layout the formatter fixes
(`RemoveLine`, `AddLines`, `Indentation`). At least seven agents searched `scripts/check` to
learn which form formats. A `format` step named on the command line now formats the Swift files
that differ from HEAD, uncommitted and untracked ones included, the way `--changed` with no ref
does, and then lints. It still fails for what the formatter can't fix, such as
`OnlyOneTrailingClosureArgument`. At landing the tree is clean, so a named step there rewrites
nothing.

**The summary gives each step's seconds** (amended 2026-12-11). In that stretch 67 of 191
`--changed` runs took over 3 minutes, and nothing recorded which step took the time. It was not
the wait for the GPU lock: `VisualizerTests` held it for a median of 10 s. One line above the
result, such as "seconds a step: format 2, typecheck 41, test 133", lists the steps that ran.
The result line is unchanged.

**`--start` and `--wait`, for a caller whose commands are cut off** (amended 2026-12-11). The
harness moves a subagent's foreground command to the background after 180 s, whatever timeout
it asks for. In that stretch it did so to 303 commands, 105 of them check or test runs, and 103
of those had asked for the 10 minutes AGENTS.md named. The agent then waited by hand: a median
of 4 more calls and 319 s before it read a result, and 724 polling loops across 59 of 77
agents. `./scripts/check --start <any form>` starts the run apart from the caller and waits up
to 170 s for it. The run's output, process id, start time and exit status go under the
checkout's own `.build/check-run`, so runs in several worktrees don't meet.
`./scripts/check --wait` waits again. Once the run has ended, either prints its whole output
and exits with its status, so a report reads the same as a foreground run's. While it is still
going, either names the step it is on and exits 75. A second `--start` in a checkout whose run
is still going is refused, and a run whose process died without a status fails, saying so. The
run is the same script, so the GPU lock, the busy notice and the budget behave as before.
`./scripts/check --changed` in the foreground is unchanged, for the owner and for an
orchestrator, whose commands get their 10 minutes.

## Alternatives considered

- **A clearer rule in AGENTS.md.** ADR 0122 and ADR 0171 both made the rule clearer, and
  agents still picked wrong, both ways.
- **One stamp in the git directory, shared by every worktree.** Parallel phase worktrees would
  keep overwriting it, so each would rerun the others' changes.
- **Splitting the check into parts that each fit in 3 minutes** (2026-12-11). Step times weren't
  recorded before this change, so nothing says a single step fits on a busy Mac, and the agent
  would still chain the parts by hand.

## Consequences

- A new step or input needs a line in `steps` and a case in `scripts/check-test`, or
  `--changed` won't pick it.
- An agent running in the background still has to wait for the result, so AGENTS.md now says
  to run in the foreground, with no polling loop. A subagent can't hold a command that long, so
  it uses `--start` and `--wait` (amended 2026-12-11).
- **Amended 2026-12-12: a pre-commit hook runs the quick steps.** Over 2026-12-11 and 12 the
  agents' check runs reported `format` failed 56 times, `surface` 34 and `dupes` 20, though
  their brief said to run those three before each commit. `scripts/pre-commit`, which
  `./scripts/setup` installs, formats the Swift files staged whole and stages them again, then
  runs whichever of the three read what is staged, about 1.5 s each. A file with changes left
  unstaged is not staged for the committer; the format step fails and names it. The hooks
  folder is shared by every worktree, so the hook does nothing in a checkout whose
  `scripts/check` has no `--format-changed`.
