# AGENTS.md

Instructions for AI coding agents working in this repo. Humans: see [README.md](README.md).
**Keep this file under ~50 lines.** Anything longer lives in `docs/` and is linked from here.

## Stack

- **Language:** Swift 6 language mode, strict concurrency; toolchain from the Xcode in `.xcode-version`. C for the real-time audio core.
- **Platform:** macOS 12+ (`Package.swift`); it must run on a 2015 MacBook Pro. Guard newer APIs with `#available`.
- **Package manager:** SwiftPM only — no `.xcodeproj`. `scripts/bundle` builds the `.app`.
- **Frameworks:** AppKit, CoreAudio (HAL), MediaPlayer (media keys, Now Playing), system SQLite, Network.framework (UPnP/DLNA, from phase 9), Accelerate (vDSP, for the analysis's FFTs), Metal and MetalKit (the visualizer, from phase 99). Tests: Swift Testing.
- **Layout:** `Sources/<Tier>/<Module>`, tests in `Tests/<Module>Tests` — tiers and search recipes: [docs/map.md](docs/map.md)

## Commands

| Task | Command |
|---|---|
| Install / bootstrap | `./scripts/setup` |
| Run locally | `./scripts/dev` |
| Run tests | `./scripts/test` (only what changed since its last pass) |
| **Check what you changed** (each commit but docs-only) | `./scripts/check --changed [ref]` |
| **Full gate** (see Definition of done) | `./scripts/check` |

**Iterate on one suite with `./scripts/test --filter <Suite>`, and commit with `./scripts/check --changed [ref]`** (ref defaults to HEAD; a branch uses `main`): it runs only the steps that read the files changed since ref, and only the test targets they affect, skipping `.soak` tests ([ADR 0270](docs/decisions/0270-soak-tests-and-gpu-test-lock.md)). Run it in the foreground with a 10-minute timeout; a subagent, whose commands are cut off at 3 minutes, runs `./scripts/check --start --changed [ref]`, then `./scripts/check --wait` until it prints the result. Never background it with a polling loop. After a failure, rerun only the steps that failed, `./scripts/check <step>…`. The full gate, no arguments, runs once, by whoever lands a branch on main, just before it lands, and when asked (including `.soak` tests). Before you blame or rerun a failing test, read [Tests on a busy Mac](docs/testing.md#tests-on-a-busy-mac): which tests the GPU and the load break, and the rerun-once-alone rule.

## Principles

Non-negotiable, regardless of stack. Rationale: [docs/principles.md](docs/principles.md).

1. **Single source of truth.** Every fact — a constant, type, config value, copy string — is defined once and imported. Never re-declare, never re-derive. **Search before you create** — [docs/map.md](docs/map.md) has the recipes.
2. **Match the surrounding code.** Consistency beats personal preference. Read a neighboring file before writing a new one; map.md says which one is the neighbor.
3. **DRY on the third occurrence, not the second.** Premature abstraction costs more than duplication.
4. **Smallest change that solves the problem.** No drive-by refactors, renames, or reformatting outside the task.
5. **Fail loudly.** No empty catches, no silent fallbacks, no defaults that mask a missing value.
6. **Delete, don't comment out.** Git remembers.
7. **No new dependencies without asking first.** Say what it's for and what it replaces.
8. **Style is the formatter's job.** If a tool enforces it, it does not belong in this file or in review.

## Boundaries

- **Music files are written only by `Sources/Core/TagWriter`, for a tag edit the user confirmed in the UI** (one confirmation covers a reviewed Discogs match set, [ADR 0133](docs/decisions/0133-one-confirmation-for-a-match-set.md), or Get Artwork's covers, [ADR 0172](docs/decisions/0172-every-picture-and-bulk-covers.md); a download staged for review is written once, unasked, after a clean match, and only inside the staging folder, [ADR 0146](docs/decisions/0146-staged-tag-writes.md)). Besides it, only Remove and Move to Trash moves them: it passes the files the user confirmed to `NSWorkspace.recycle` ([ADR 0050](docs/decisions/0050-remove-from-library.md)). A drop of files with Copy Added Files on creates new copies in the library folder, reading the originals only, and removes only a copy of its own that failed ([ADR 0124](docs/decisions/0124-drop-files-and-the-library-folder.md)). To map a track on a network volume for the visualizer, the app copies its bytes once, reading the original only, into a hidden scratch file in its own Caches folder, deleted when the map ends ([ADR 0419](docs/decisions/0419-fetch-a-track-once-then-map-it-locally.md)); playback reads that copy, read only, while it plays the track, and once the map has deleted it reads on from the copy it has open until it closes the track ([ADR 0431](docs/decisions/0431-playback-reads-the-maps-copy.md)). Approve in the Downloads window renames the staged files into the library folder, never over a file, and for an upgrade then moves the files it replaces to the Trash, or on a share with no Trash deletes them, asking nothing ([ADR 0147](docs/decisions/0147-moving-downloads-into-the-library.md), [ADR 0199](docs/decisions/0199-an-import-deletes-what-it-replaces-without-the-finder.md)), and Approve Safe Matches Automatically, ticked there as the user's standing confirmation, approves a job tagged clean whose plan asks nothing the same way ([ADR 0193](docs/decisions/0193-approving-safe-matches-unasked.md)), and Upgrade to FLAC Automatically, ticked there too, queues upgrades and requeues one whose staged copy isn't clean, which the service deletes ([ADR 0200](docs/decisions/0200-upgrading-to-flac-automatically.md)), and the tag run requeues a staged download whose copy is damaged, which the service deletes too ([ADR 0210](docs/decisions/0210-requeuing-a-damaged-download.md)), or doesn't match its release, up to three peers, as Retry does for a staged copy the user confirms ([ADR 0211](docs/decisions/0211-requeuing-a-copy-that-doesnt-match.md)); an old file replaced at its own path is first renamed beside itself to a hidden name ([ADR 0156](docs/decisions/0156-replacing-an-album-at-its-own-paths.md)). Keep Files Organized, and Organize Selected Files after its confirmation, rename files already in the library folder the way Approve does ([ADR 0164](docs/decisions/0164-keep-files-organized.md)). A drag of rows out of the app offers a copy only and writes nothing ([ADR 0141](docs/decisions/0141-copy-only-drag-out-of-the-app.md)). Nothing else writes, renames, moves or deletes them, and no test or tool touches a real library or the NAS, except `scripts/smb-copy-probe.swift`, which only the owner runs, on a scratch folder, making and removing a subfolder of its own ([ADR 0108](docs/decisions/0108-faster-tag-writes.md)), and the Discogs tagger's agent runs that read the watched folders and the dumps folder, read only, reporting under `.build/` ([ADR 0128](docs/decisions/0128-discogs-survey.md)), and `scripts/visualizer-corpus copy`, which reads the tracks the owner confirmed and copies them with `cp` into a folder of its own outside every watched folder, and `rsync` sends the manifest's copies to `mbp2021` alone ([ADR 0273](docs/decisions/0273-the-visualizers-corpus.md)): tag tests write to generated fixtures or to clones of the reference corpus ([ADR 0020](docs/decisions/0020-tag-writing.md)). App state lives in the SQLite index and the files beside it, and its snapshots, of the index, the state file and `config.json` without its secrets, in the snapshot folder, a local one outside every watched folder and the sync folder ([ADR 0142](docs/decisions/0142-library-snapshots.md), [ADR 0181](docs/decisions/0181-snapshots-keep-the-state-and-config-files.md)). A development build appends the owner's marks to `visualizer-marks.tsv` beside the corpus, never rewriting it ([ADR 0274](docs/decisions/0274-understanding-a-track.md)), and saves each snapshot the owner takes from the tuning panel in a new folder of its own in `visualizer-snapshots/` beside them ([ADR 0377](docs/decisions/0377-snapshots-from-the-tuning-panel.md)), and appends the frame journal's dump after a long frame to `visualizer-frames.log` beside that folder, never rewriting it ([ADR 0423](docs/decisions/0423-a-frame-journal-names-a-long-frames-cause.md)). Besides those, the app appends its own `<machine id>.log`, and writes nothing else, in the sync folder the user chose, which must be outside every watched folder; tests use a temporary folder ([ADR 0038](docs/decisions/0038-sync-logs.md)).
- **The real-time audio thread is C-only.** Nothing reachable from the CoreAudio IO proc allocates, locks, logs, or calls Swift/ObjC; it goes through `Sources/Primitives/RingBuffer`.
- **Version:** semver, `CFBundleShortVersionString` in `Support/Info.plist`. A branch bumps it once, in the commit that lands it on main: minor if it has a `feat`, patch if only `fix`, none for docs, tests or chores. Pre-1.0, so a breaking change is minor.
- **Commit locally; never push.** No `git push`, no `gh`. The owner pushes. Once a worktree's commits are on the branch they land on (main, or the phase branch), remove it and its branch (`git worktree remove`, `git branch -D`); `git cherry <landing branch> <branch>` printing no `+` line says they have, cherry-picked or not.
- **Pre-release:** breaking changes are fine. Stored data has one shape — no version fields, migrations, or compatibility shims; data that doesn't match is discarded. Delete this line at the first production release.
- **Two secrets: the Discogs token** (optional) **and music-recommender's service token**, each kept only in `config.json` at mode 0600 ([ADR 0137](docs/decisions/0137-the-discogs-token.md), [ADR 0144](docs/decisions/0144-the-service-token.md)). Never log, print, copy or commit either, and never put one in a test or fixture; `DiscogsToken` and `ServiceToken` redact themselves. Web remote device tokens aren't a third secret: the Mac keeps only their SHA-256 ([ADR 0214](docs/decisions/0214-the-web-remote-server.md)). No test or tool calls the Discogs API or the real service: tests use written responses through a stand-in transport. Any other secret: stop and ask first.

## Definition of done

- `./scripts/check --changed` passes for each commit that touches more than docs (Markdown under `docs/` or `specs/`, which commits without it), and the full gate once before landing.
- New behavior has a test that fails without the change.
- No new dependencies, no new files outside the agreed layout, no TODOs left behind.
- If a decision was non-obvious, record it in `docs/decisions/`.
- Comments, docs, and commit messages follow [docs/writing.md](docs/writing.md).
