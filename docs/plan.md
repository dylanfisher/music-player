# Build plan

The work still ahead: phases not yet built, owner checkpoints still pending, and ideas for later.
Agents work through it phase by phase, mostly unattended, and stop only at **hardware
checkpoints**, where the owner has to try something on the DAC Mac, the Denon, a phone, or the
2015 MacBook Pro.

Finished phases, 1 to 84 apart from 10 and 13, are in
[plan-archive.md](plan-archive.md), with their implementation plans, Result lines and the full
text of each checkpoint.

Each phase ends with the [phase gate](#phase-gate): review, performance audit, and architecture
check. A phase isn't done until its gate passes.

## How to run it

Start a session with "run the next phase of docs/plan.md". For several phases unattended, say "use
a workflow to run phases N–M of docs/plan.md". For each phase, the orchestrating agent:

1. **Plans.** It reads the phase, the code it touches, and `docs/map.md`, then writes a short
   implementation plan under the phase heading: files, modules, tests, and order. It does a
   search first (map.md recipes), so it extends existing code instead of writing a second copy.
   Earlier phases' plans in the archive are the pattern to follow.
2. **Implements** on a branch `phase/<n>-<slug>` with an Opus subagent (per the owner's
   CLAUDE.md), in small commits. Each commit passes `./scripts/check --changed main`
   (AGENTS.md), which the implementer also iterates with.
3. **Runs the phase gate.** The reviewers and auditors are Sonnet subagents running in parallel.
   It fixes every confirmed finding, checking each fix with `./scripts/check --changed main`.
   No subagent runs the full gate: the orchestrator runs `./scripts/check` once, in the branch's
   worktree just before step 4, and its test step reruns only the test targets edited since
   their last pass. Fast-forwarding main to the branch then carries that pass's test stamp into
   main's checkout (`scripts/post-merge`).
4. **Records.** It ticks the phase's boxes, adds a "Result" line with measured numbers and what
   the phase cost (each subagent's tokens, tool calls and wall time), commits, and fast-forwards
   `main` to the branch. It never pushes.
5. **Archives.** It moves the finished phase, unchanged, to the end of the archive's phases. A
   checkpoint the phase leaves pending gets a line in [Waiting on the owner](#waiting-on-the-owner)
   pointing at the archived text.
6. **Looks back** every third phase archived since the last
   [retrospective](#retrospective), and runs one.
7. **Continues.** A hardware checkpoint doesn't stop the run. It's recorded as pending, and the
   run moves on to the next phase that doesn't depend on its result. When the run ends, it lists
   every pending checkpoint at once: what to push, what to run on which machine, and what to
   paste back.

If something blocks a phase that only the owner can resolve (a product decision, missing
hardware, an Apple API that can't do what the phase assumes), stop and ask. Don't work around it.

### Current run order

Set by the owner on 2026-11-19, amended on 2026-11-20. Earlier run orders are in the archive.

1. Phases 91 and 92, asked for on 2026-11-19, built side by side on their own branches,
   both landed 2026-11-23.
2. Phase 85, what phase 84 left, waits until the owner starts it.
3. Phase 10, drafted with the owner and started on 2026-11-20, landed on 2026-11-20.
4. Once phase 10 is on main, the owner said (2026-11-20) to start these unasked:
   - phase 93 and music-recommender's phase 12 (both landed 2026-11-20), side by side in
     their own worktrees;
   - then phase 94, once the service's phase 12 has landed (it did, and phase 94 landed
     2026-11-20).
5. Phases 95, 96 and 97, the owner's list of 2026-11-22, built side by side in their own
   worktrees, all landed 2026-11-22.
6. Phase 13 waits.
7. Phase 98, the performance pass the owner asked for on 2026-12-04: 98a–98f side by side
   in their own worktrees, three at a time, then 98g alone, then the review, all landed
   2026-12-04.

## Waiting on the owner

Checkpoints and answers from finished phases. Each links to its phase in the archive, which has
the full steps. When the owner clears one, tick its box in the archive, add what was found to
that phase's Result line, and delete its line here.

### Hardware checkpoints

- **5 Main window** ([steps](plan-archive.md#5-main-window)): the release build on the 2015
  MacBook Pro with the real library; launch time, scrolling, searching, `./scripts/bench`.
- **8 System integration** ([steps](plan-archive.md#8-system-integration)): media keys, Now
  Playing and art on the DAC Mac with the ADI-2.
- **9a Network control** ([steps](plan-archive.md#9a-network-control)): receiver control,
  Pure Direct, volume and input on the Denon, both ways.
- **9b UPnP output** ([steps](plan-archive.md#9b-upnp-output)): 16/44.1, 24/96 and 24/192 FLAC
  to the Denon; display, gapless, seek, volume.
- **11 Tag editor** ([steps](plan-archive.md#11-tag-editor)): the edited corpus clones in
  Swinsian and Finder.
- **12 DSD over DoP** ([steps](plan-archive.md#12-dsd-over-dop)): DSD64, DSD128 and DSD256 on
  the ADI-2, its DSD indicator lit.
- **18 Import from other players** ([steps](plan-archive.md#18-import-from-other-players)): the
  Swinsian import on the DAC Mac.
- **20 Signal path panel** ([steps](plan-archive.md#20-signal-path-panel)): 16/44.1 and 24/192
  on the ADI-2, the rate changed in Audio MIDI Setup while playing.
- **22 Per-device profiles** ([steps](plan-archive.md#22-per-device-profiles)): volumes per
  device, the ADI-2 powered off and on.
- **23 Sync across machines** ([steps](plan-archive.md#23-sync-across-machines)): two Macs on the
  NAS, plays, ratings, a renamed folder, a remounted share.
- **31.4 Output for devices that can't play bit-perfect**
  ([steps](plan-archive.md#31-output-for-devices-that-cant-play-bit-perfect)): 44.1 and 96 kHz
  to AirPods on the 2015 MacBook Pro.
- **32f and 33, the old Mac** ([32f](plan-archive.md#32f-checkpoint-and-budgets),
  [33](plan-archive.md#33-old-mac-follow-ups)): rerun the 32f block on the 2015 MacBook Pro and
  send back the file, then the hands-on check.
- **43 Listening Stats** ([steps](plan-archive.md#43-listening-stats)): open Stats and change
  periods on the 2015 MacBook Pro with the real library.
- **44e Tags written in place** ([steps](plan-archive.md#44e-tags-written-in-place)): in-place
  tag edits on copies of NAS files, then a pulled network cable during a batch.
- **45 Spectrum and file quality** ([steps](plan-archive.md#45-spectrum-and-file-quality)):
  45a, Show Spectrum on the 2015 MacBook Pro while music plays and flagged files against Spek;
  45b, Analyze Library on the real library from the DAC Mac, its time and tile counts.
- **46 Doubled Swinsian play counts** ([steps](plan-archive.md#46-doubled-swinsian-play-counts)):
  the steps in its Result line on both Macs, then a few tracks' counts compared.
- **47 Faster tag writes** ([steps](plan-archive.md#47-faster-tag-writes)): a 20-track
  hi-res album saved on the NAS over Wi-Fi and Ethernet, art added and edited again; and 47.7's
  probe, `swift scripts/smb-copy-probe.swift /Volumes/<share>/<scratch folder>`, its output
  pasted back.
- **48e Receiver moving on** ([steps](plan-archive.md#48e-the-receiver-moves-on-to-the-next-track)):
  the end of three tracks in a row on the Denon, and the log lines back.
- **49 Click-free play, pause and seek** ([steps](plan-archive.md#49-click-free-play-pause-and-seek)):
  play, pause and seek quickly on the ADI-2 at 44.1 and 192 kHz and with DSD; pops gone, still
  immediate, bit-perfect in the signal path panel.
- **10 Web remote** ([steps](plan-archive.md#10-web-remote)): pair a phone with the 2015
  MacBook Pro, control the Denon from the home-screen page, switch Macs, browse the full library.
- **94 An artist's discography** ([steps](plan-archive.md#94-an-artists-discography-in-recommendations)):
  open discographies from the library, a recommendation and a pasted link, sort by rating while
  values come in, download a missing album; with the service's phase 12 checkpoint.
- **96 The web remote, denser and searchable**
  ([steps](plan-archive.md#96-the-web-remote-denser-and-searchable)): on the phone, the icons,
  the denser lists, scrubbing at each speed, the receiver slider, prefixed searches and Now
  Playing's album.
- **92 Outputs that go away** ([steps](plan-archive.md#92-outputs-that-go-away-and-outputs-still-being-found)):
  unplug the DAC while playing, press Play on the speakers, plug it back in; turn the Denon off
  while playing to it; on a fresh launch, watch Controls ▸ Output's Searching row give way to
  the Denon.

### Owner checks in the running app

- **90** ([phase](plan-archive.md#90-filtering-threads)): with music-recommender's phase 11
  running, follow threads from a few albums of an artist with many records, with and without
  Other Artists Only, and judge whether the filters find records worth playing.
- **89** ([phase](plan-archive.md#89-threads)): on this Mac and the 2015 MacBook Pro, against
  the real service, seed Threads from a few albums, walk three albums deep and back, and judge
  what the threads find and miss.
- **88** ([phase](plan-archive.md#88-where-a-download-came-from)): download an album from
  Recommendations and approve it; a smart playlist with Download Source is Recommendation
  holds it on this Mac, and on the 2015 MacBook Pro after its next sync.
- **87** ([phase](plan-archive.md#87-rediscover)): Rediscover on this Mac and the 2015 MacBook
  Pro over two days, against the real service: the panel, Not Now's undo, a resend from the
  other Mac, and whether the albums, reasons and threads hold up.
- **35** ([phase](plan-archive.md#35-seek-progress-bar-and-buffering)): click and scrub the
  progress bar on the 2015 MacBook Pro, in the toolbar and the status bar, glass on and off.
- **36** ([phase](plan-archive.md#36-window-chrome-and-glass)): dark mode, the real blur, 36.8's
  lines, glass in full screen, the material bar on the 2015 MacBook Pro.
- **37** ([phase](plan-archive.md#37-toolbar-and-status-bar-builders)): the current header and a
  centered-status layout with each builder, on mbp2026 and the 2015 MacBook Pro.
- **38b** ([phase](plan-archive.md#38b-table-navigation-and-palette-adr-0088)): each item on
  mbp2026 and the 2015 MacBook Pro.
- **39** ([phase](plan-archive.md#39-owner-feedback-2026-11-03-evening)): row lines, the status
  bar border off glass, the art margin, the builder with a real mouse, the title line.
- **40** ([phase](plan-archive.md#40-owner-feedback-2026-11-04-evening)) and **41**
  ([phase](plan-archive.md#41-owner-feedback-2026-11-04-night)): each part in the running app.
- **48** ([phase](plan-archive.md#48-owner-feedback-2026-11-05-third-round)): 48c, DSD on the
  ADI-2 with hog mode off, turned on from the dialog; 48d, the window after a quit, and the launch
  row (`./scripts/bench`) with the display awake.
- **50** ([phase](plan-archive.md#50-owner-feedback-2026-11-06)): each part's Result line
  lists its steps: Stats' height after the timeline and a relaunch, the import table, the
  Top Genres row; Turn On after a DSD track mid-album; Analyze Library on the DAC Mac (measured
  files counted as done, a pause, quit and relaunch, Again), a paused NAS scan; the spectrum
  window's Differences on known remasters. When the stuck row line shows again: whether Hide
  Status Bar or a window resize clears it, and what was shown just before.
- **51** ([phase](plan-archive.md#51-discogs-tagger)): 51d, import the dump, analyze, apply
  the Exact tab and check tags in YATE; 51f, a smart playlist of one style and the Mood column;
  51g, the help, Save As, a mapping exported and imported, the editor's buttons; 51h, the next
  build that changes the index, the tagger on a selection, a sheet reopened, Undo Tag Edit
  after a tagger write on the NAS, and 51.39's `xattr` output.
- **52** ([phase](plan-archive.md#52-discogs-api)): API and Both with the token on this Mac and
  the 2015 MacBook Pro, a cover with Cover Art on, and the first launch asking no rescan.
- **53** ([phase](plan-archive.md#53-library-browser-and-settings)): each part in the running
  app, a snapshot restored, Separate Releases with a remaster beside its original.
- **54** ([phase](plan-archive.md#54-soulseek-imports)): the owner checks under 54.14, the
  DAC Mac first, then mbp2015. And its follow-up: `rank-golden.json` still names "music-player
  ADR 0140", fixed together with music-recommender's copy and ADR 0148's SHA-256 on both Macs.
- **55** ([phase](plan-archive.md#55-windows-and-settings)): the owner steps under its Result
  line, on the two-display Mac.
- **56** ([phase](plan-archive.md#56-browsing-and-the-keyboard)): the owner steps under its
  Result line.
- **57** ([phase](plan-archive.md#57-get-info)): the owner steps under its Result line; delete
  `"tagEditor.place"` from `state.json` first.
- **58** ([phase](plan-archive.md#58-tagger)): the owner steps under its Result line.
- **59** ([phase](plan-archive.md#59-downloads)): the owner steps under its Result line.
- **60** ([phase](plan-archive.md#60-keep-files-organized)): the owner steps under its Result
  line, on a scratch copy first.
- **61** ([phase](plan-archive.md#61-tagging-preferences-in-settings)): the owner steps under its
  Result line.
- **62** ([phase](plan-archive.md#62-small-fixes-palette-saving-status-quit-guard)): the quit
  guard's three answers, the saving total with a second batch queued, `a:` and `t:`.
- **63** ([phase](plan-archive.md#63-a-library-pane-in-settings)): Snapshots opened and closed
  leaves no gap; the Library pane's rows and the palette opening it.
- **64** ([phase](plan-archive.md#64-downloads-approve-upgrades-open-in-tagger-window)): a
  manual download replacing an album on the NAS (scratch album), the window's frame and
  columns on a second display, Open in Tagger on a discrepancy.
- **65** ([phase](plan-archive.md#65-tagger-confidence-and-the-safe-set)): the Match column,
  the Safe tab and Apply to All in it, a choice in API mode sending no search.
- **66** ([phase](plan-archive.md#66-artwork)): the Artwork tab on scratch MP3, FLAC and M4A
  copies, the viewer's strip, Get Artwork's Fill Missing and Replace.
- **73** ([phase](plan-archive.md#73-performance-audit)): the owner checks under its Result
  line, and the flagged fixes in its "For the owner" paragraph, each a yes or no.
- **74** ([phase](plan-archive.md#74-tagger-scrolling-keeping-your-place-and-the-writes-last-steps)):
  the owner checks and two questions under its Result line.
- **75** ([phase](plan-archive.md#75-closing-the-reset-layout-banner)): the owner checks under
  its Result line, and whether its wording will do.
- **76** ([phase](plan-archive.md#76-a-layout-editor-for-the-status-bars-totals)): the owner
  checks and two questions under its Result line.
- **78** ([phase](plan-archive.md#78-staying-awake-while-playing-to-a-renderer)): the owner
  checks under its Result line, on the 2015 MacBook Pro on battery with the Denon.
- **81** ([phase](plan-archive.md#81-downloads-approving-unasked-without-a-dialog-and-no-offer-for-one-track)):
  the owner checks under its Result line, an unasked upgrade on the NAS.
- **77** ([phase](plan-archive.md#77-faster-whole-file-tag-rewrites)): the owner check under
  its Result line, files a minute on the NAS for a large art or tag change.
- **79** ([phase](plan-archive.md#79-rating-the-menus-mark-get-infos-stars-shortcuts-and-a-message)):
  the owner check under its Result line, rating the playing track with ⌘⌥⇧4 and from Get Info.
- **83** ([phase](plan-archive.md#83-automatic-lossless-upgrades)): the owner check under its
  Result line, three upgrades in flight, the best first, and a fourth as one lands.
- **80** ([phase](plan-archive.md#80-the-rating-in-the-status-bar-and-the-toolbar)): the owner
  checks under its Result line, Rating in the status bar and Custom Status 1, rated by shortcut.
- **86** ([phase](plan-archive.md#86-recommendations-in-the-player)): the owner check on the
  real service on mbp2021, its steps in the phase's last box.
- **Window benchmarks** ([51h's Result](plan-archive.md#51h-the-tagger-second-pass)): the 11
  window rows of `./scripts/bench` hang in an agent session; run them on this Mac.

### Answers

- **38.11 Tag-write error** ([phase](plan-archive.md#38b-table-navigation-and-palette-adr-0088)):
  the error text.
- **39** ([phase](plan-archive.md#39-owner-feedback-2026-11-03-evening)): whether selected rows
  show their row line, and whether "the first column on the right" counts from the center, as
  now, or from the window's edge.

## Phase gate

Run after every phase, before ticking it off.

- [ ] **Gate:** the full `./scripts/check` passes, run once by the orchestrator just before
      landing (step 3). In an agent session `theGlassHeadersAreFrosted` fails
      on main too (the screen reads back as 0), so it alone doesn't fail the gate. A test
      target that fails on timing while other phases run (`RendererOutputTests`, a search
      during a refresh) is rerun with `./scripts/check test`, which runs only the targets that
      failed, before the failure is called the branch's.
- [ ] **Code review:** `/code-review high` on the phase branch. Fix confirmed findings in
      their own commits, then rerun the review until it finds nothing new above low severity.
- [ ] **Simplify:** `/simplify` on the same branch. Look especially for duplication across modules
      and for abstractions with one caller.
- [ ] **Performance audit:** `./scripts/bench` against the budgets in
      [Performance budgets](#performance-budgets). A budget miss blocks the phase. A regression
      over 10% against the last recorded result needs a fix or a written reason in the Result
      line. In an agent session the window rows that quit the app (launch, scrolling, page
      down, resize, row height) hang in `terminate:`, each for its 300 s timeout: leave them out
      by name and list them for the owner's Mac. Rerun a row that misses alone before calling
      it a miss; a full run's load can push a row past its budget. A row that errors with
      SQLite's "disk I/O error" (6922) while other phases run is rerun alone the same way, and
      the bench's app is built first for the rows that need it. A row still slower alone is
      run against main's binary, alternately, under the bench lock, before it's called a
      regression: in phase 73 four such rows read the same on main. A change that buys speed
      with memory (a cache, a larger buffer) runs the row it speeds up and the matching memory
      row, with and without it, before it lands: phase 98a's scanner cache passed review
      unbenched and took a scan past its memory budget for 6% on one row.
- [ ] **Real-time audit**, if the phase touched playback: everything reachable from the IO proc
      is C in `HALRender` and uses no locks, no allocation, no logging and no ObjC. Ring buffer
      sizing is justified in a comment.
- [ ] **Architecture audit:** `docs/map.md` still describes the tree. No module reaches around
      another (the tier check only catches tier direction). Settings are read in one place. New
      user-facing strings and constants each have one definition.
- [ ] **Docs:** an ADR in `docs/decisions/` for every non-obvious choice. AGENTS.md boundaries
      updated if the phase created something that must not be edited directly, keeping AGENTS.md
      under ~50 lines.
- [ ] **Result line** written: what shipped, the benchmark numbers, what the phase cost, and
      anything deferred.

## Retrospective

Every third phase, and before a long run ends, the orchestrator adds a dated entry at the top of
[retrospectives.md](retrospectives.md):

- Tokens and wall time per phase since the last entry, from the Result lines, and where they
  went: reading code, test iterations, gate runs, review rounds, waiting on probes.
- What changes because of it, in this plan, AGENTS.md, a script or a brief, with the reason.
  Make the change in the same commit as the entry.
- Cleanup: `git worktree list`, then remove every worktree no running agent is using and run
  `git worktree prune`. Each one holds a full `.build`, several gigabytes. Removing one deletes
  its `.build`, so anything a Result line points at goes in the scratchpad first.

Then `./scripts/test --fresh` and `./scripts/check`. The full run catches what the gate's
incremental test step can miss ([ADR 0122](decisions/0122-incremental-test-step.md)): a race
that shows only with the whole suite running at once.

## Performance budgets

These are targets for a 43k-track library, measured by `./scripts/bench` on the fixture library
(phase 1). "Old Mac" means the 2015 MacBook Pro on macOS 12, measured at hardware checkpoints.
Change a budget only with a reason in the Result line.

This table is the human copy. Each budget is defined in code next to its benchmark in
`Sources/Tools/Bench`, and the two change together.

| What | Apple Silicon | Old Mac |
|---|---|---|
| Cold launch to an interactive library window | < 1 s | < 2.5 s |
| Search-as-you-type, per keystroke (p95) | < 20 ms | < 80 ms |
| Re-sort the track table by any column | < 100 ms | < 250 ms |
| Full scan of the fixture library, local SSD | < 5 s | < 180 s |
| Rescan with no changes, on the NAS | < 30 s | < 60 s |
| Scan 3,000 fixture files on a simulated NAS (2 ms per operation, 16 at once), tuned readers | < 4 s | < 8 s |
| Scan 2,000 fixture files on a slow simulated NAS (about 60 ms per file with a long tail, 45 ms per listing, 24 at once), tuned readers, ending at 16 or more and within 80% of the best fixed level | < 10 s | < 20 s |
| Rescan with no changes, fixture library, local SSD | < 1.5 s | < 15 s |
| Rescan after renaming every fixture file, matching each move (phase 23); the old Mac figure is an estimate until its checkpoint | < 10 s | < 240 s |
| Merge 1M play events from another machine's sync log over 43k tracks (phase 23); the old Mac figure is an estimate until its checkpoint | < 20 s | < 120 s |
| Library database for the fixture library | < 60 MB | < 60 MB |
| Memory a scan of the fixture library adds, at its peak | < 50 MB | < 50 MB |
| Browser pane query: genres, artists, albums (p95) | < 2 ms | < 60 ms |
| Palette results per keystroke, Go to Item over every fixture track (p95) | < 15 ms | < 80 ms |
| Palette opening rows, Go to Item over every fixture track, ranked on the main actor before the panel shows (phase 24); the old Mac figure is an estimate until its checkpoint | < 4 ms | < 16 ms |
| List a smart playlist of six rules over every fixture track (p95); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| List a smart playlist of four "has" and "doesn't have" rules, one on each list field, over every fixture track (p95; phase 51f); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| The list totals of every fixture track right after a play is recorded (p95; phase 32c); the old Mac figure is an estimate until its checkpoint | < 2 ms | < 12 ms |
| The second of two search keystrokes 50 ms apart, typed until its rows and totals are read, through the browser's reader (p95; phase 32c); the old Mac figure is an estimate until its checkpoint | < 20 ms | < 80 ms |
| The same while a scan rewrites every fixture file and the browser refreshes every 2 s (p95; phase 32c); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| Resident memory with the library loaded, after scrolling every row with art | < 120 MB | < 250 MB |
| Scroll every row by scroll-bar drag, a screenful a step with the Album Art column shown, time to scroll and draw a step (p95; phase 28); the old Mac figure is an estimate until its checkpoint | < 16 ms | < 33 ms |
| Trackpad scroll with the Album Art column, the main thread's busy time per frame (p95; phase 32b), each of: the default rows, compact rows under a 256 pt art column, and sorted by title with art on the slow simulated NAS; the old Mac figure is an estimate until its checkpoint | < 16 ms | < 33 ms |
| Trackpad scroll while a scan refreshes the list every 2 s, the busy time of a frame a refresh lands in (median; phase 32b); the old Mac figure is an estimate until its checkpoint | < 16 ms | < 33 ms |
| Page down sorted by title, art on the slow simulated NAS, to the last cover on screen (phase 32b); the old Mac figure is an estimate until its checkpoint | < 250 ms | < 500 ms |
| Page down 30 screens sorted by title, art on the slow simulated NAS, after a relaunch: the waits for each screen's covers added up (phase 32e); the old Mac figure is an estimate until its checkpoint | < 1 s | < 3 s |
| Live resize of the window and the Album Art column, a frame's main-thread time (p95; phase 32e, set from measurement in 32f: AppKit's relayout and redraw of the window); the old Mac figure is an estimate until its checkpoint | < 35 ms | < 70 ms |
| A row height change with the Album Art column, its frame (median; phase 32e); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| Every fixture track selected, Play Next to the files queued (median of 3; phase 32e); the old Mac figure is an estimate until its checkpoint | < 200 ms | < 600 ms |
| Every fixture track selected, Add to Playlist (median of 3; phase 32e); the old Mac figure is an estimate until its checkpoint | < 200 ms | < 1500 ms |
| Every fixture track selected, Get Info's read of a file (phase 32e); the old Mac figure is an estimate until its checkpoint | < 0.12 ms | < 4 ms |
| Decode a 3000 px JPEG cover to a 256 px column thumbnail (median; phase 32e); the old Mac figure is an estimate until its checkpoint | < 30 ms | < 120 ms |
| Decode a 3000 px PNG cover to a 256 px column thumbnail (median; phase 32e); the old Mac figure is an estimate until its checkpoint | < 150 ms | < 600 ms |
| Track change with the whole library queued and the queue panel open, to drawn (p95; phase 32b); the old Mac figure is an estimate until its checkpoint | < 8 ms | < 16 ms |
| A library refresh with no tag changed, the whole library queued and the queue panel open, to drawn (p95; phase 98c); the old Mac figure is an estimate until its checkpoint | < 4 ms | < 12 ms |
| CPU while playing 24/192 FLAC | < 3 percent of a core | < 5 percent of a core |
| CPU while playing 24/192 FLAC with the live analysis on, read at 120 frames a second (phase 99a); the old Mac figure is an estimate until its checkpoint | < 4 percent of a core | < 7 percent of a core |
| CPU while playing 44.1 and 96 kHz FLAC converted for a device that takes only 48 kHz float (phase 31); the old Mac figure is an estimate until its checkpoint | < 3 percent of a core | < 6 percent of a core |
| Underruns in a 1-hour playback soak (`--soak 3600`; 20 s by default), with a full fixture scan every 5 minutes and a search every second | 0 frames | 0 frames |
| Memory growth in that soak, from the first scan trough after minute 5 to the last (30 s after each scan ends) | < 10 MB | < 10 MB |
| Gap between same-format tracks | 0 samples | 0 samples |
| Gap where tracks meet through conversion to 48 kHz float, 44.1 and 96 kHz albums, with the whole album within 1e-3 of full scale of the sine (phase 31) | 0 samples | 0 samples |
| Track change that switches sample rate | < 500 ms | < 500 ms |
| Double-click a row of the whole library (43k tracks) to the first frame in the output, null device; the old Mac figure is an estimate until its checkpoint | < 25 ms | < 100 ms |
| Main thread busy over that double-click; the old Mac figure is an estimate until its checkpoint | < 4 ms | < 10 ms |
| Double-click a track of the same rate while one plays, to the first IO cycle carrying it, null device with estimated HAL step times, slow simulated NAS (median of 5; phase 32a); the old Mac figure is an estimate until its checkpoint | < 100 ms | < 200 ms |
| The same, a track of another rate (phase 32a); the old Mac figure is an estimate until its checkpoint | < 250 ms | < 400 ms |
| The same, Next (phase 32a); the old Mac figure is an estimate until its checkpoint | < 25 ms | < 80 ms |
| The same, a seek while the track is decoded (phase 32a); the old Mac figure is an estimate until its checkpoint | < 25 ms | < 80 ms |
| The same, a seek in the last seconds after decoding moved on (phase 32a); the old Mac figure is an estimate until its checkpoint | < 25 ms | < 80 ms |
| A seek 20 ms after another, inside the refill that follows it, 24/192 FLAC on the slow simulated NAS, to playing from its target, null device (median of 5; phase 35); the old Mac figure is an estimate until its checkpoint | < 25 ms | < 80 ms |
| CPU when idle, the library window open and nothing playing, over a minute after the app reports its launch rescan done (`--report-launch`) and a 5 s settle; the old Mac figure set from the 32f checkpoint's 0.11% in phase 33 | < 0.1 percent of a core | < 0.15 percent of a core |
| Idle wakeups in the same minute, as `top` counts them | < 1 wakeups a second | < 1 wakeups a second |
| Load and validate settings, every key changed | < 2 ms | < 20 ms |
| Generate the fixture library | < 6 s | < 120 s |
| Rerun the fixture generator with nothing to do | < 3 s | < 30 s |
| Parse every fixture file's tags, first read in a fresh process | < 5 s | < 20 s |
| Tag journal: write a 1000-file batch with 1 MB art each, flushed per file | < 20 s | < 60 s |
| Play timeline: one page of 200 plays, 1M synthetic plays over the fixture library (p95) | < 5 ms | < 15 ms |
| History, one row per track played, 1M synthetic plays (p95) | < 30 ms | < 80 ms |
| Record a play, 1M synthetic plays (p95) | < 1 ms | < 6 ms |
| History table plus its indexes, 1M synthetic plays (phase 73 added `history_path_played`, about 16 MB, which cut opening Stats from 299 to 84 ms) | < 50 MB | < 50 MB |
| Build the library health report over every fixture track (p95); the old Mac figure is an estimate until its checkpoint | < 1 s | < 3 s |
| Open Listening Stats on Past Month, 1M synthetic plays: a new connection, every album's first play and the past month's report (p95; phase 43); the old Mac figure is an estimate until its checkpoint | < 400 ms | < 1500 ms |
| Change the Listening Stats period, each of Past Week, Past Month, Past Year, last year and All Time in turn, 1M synthetic plays (p95; phase 43); the old Mac figure is an estimate until its checkpoint | < 250 ms | < 900 ms |
| Palette, Go to Item over every fixture track, the last of 8 keystrokes 50 ms apart to its results (median; phase 32d); the old Mac figure is an estimate until its checkpoint | < 15 ms | < 80 ms |
| Tag editor, read 200 fixture files with each file's opens on the slow simulated NAS (phase 32d); the old Mac figure is an estimate until its checkpoint | < 5 s | < 15 s |
| Get Info on one fixture track, to its window on screen (median of 5; phase 42e); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 150 ms |
| Get Info on one fixture track, to its fields (median of 5; phase 42e); the old Mac figure is an estimate until its checkpoint | < 100 ms | < 300 ms |
| Get Info on 100 fixture tracks, to their fields (median of 5; phase 42e); the old Mac figure is an estimate until its checkpoint | < 500 ms | < 2000 ms |
| One fixture FLAC's title written and read back into the index (median of 5; phase 42e); the old Mac figure is an estimate until its checkpoint | < 100 ms | < 400 ms |
| A title saved to 20 fixture FLACs grown to 40 MB, in one batch, in place (phase 47); the old Mac figure is an estimate until its checkpoint | < 1 s | < 3 s |
| The same on the slow simulated NAS: 10 ms a file system call, 57 MB/s over one link (phase 47) | < 10 s | < 10 s |
| The same batch through the temp file (phase 47); the old Mac figure is an estimate until its checkpoint | < 5 s | < 30 s |
| The same through the temp file on the slow simulated NAS (phase 47) | < 100 s | < 120 s |
| A 2 MB cover, too large for the padding, saved to the same 20 FLACs in one batch on the slow simulated NAS, every file rewritten (phase 77: 81.4 s and 3,482 MB over the link before, 47.5 s and 2,682 MB after); the old Mac figure is an estimate until its checkpoint | < 60 s | < 90 s |
| Launch to the first scan's start with a 1M-event sync merge pending (phase 32d); the old Mac figure is an estimate until its checkpoint | < 1 s | < 3 s |
| Analyze a 5-minute 24/96 FLAC fixture, local, from the page cache (phase 45a); the old Mac figure is an estimate until its checkpoint | < 2 s | < 12 s |
| The same on the slow simulated NAS: 23 ms to open, 10 ms a 1 MB block (phase 45a); the old Mac figure is an estimate until its checkpoint | < 6 s | < 20 s |
| Memory that analysis adds at its peak (phase 45a) | < 10 MB | < 10 MB |
| The song's map of a 10-minute 16/44.1 FLAC fixture, local (phase 99i); the old Mac figure is an estimate until its checkpoint | < 2 s | < 12 s |
| The song's map of a 10-minute 24/96 FLAC fixture, local (phase 99i); the old Mac figure is an estimate until its checkpoint | < 5 s | < 30 s |
| The song's map of that 24/96 FLAC on the slow simulated NAS (phase 99i); the old Mac figure is an estimate until its checkpoint | < 12 s | < 45 s |
| The second of two search keystrokes 50 ms apart, as above, while Analyze Library runs over every fixture file and the browser refreshes every 2 s (p95; phase 45b); the old Mac figure is an estimate until its checkpoint | < 20 ms | < 80 ms |
| Analyze Library over 200 fixture files on the slow simulated NAS, two to four files at once at utility priority (phase 45b, 50c); the old Mac figure is an estimate until its checkpoint | < 15 s | < 40 s |
| Import a 20,000-release fixture Discogs dump into a new catalog (phase 51b); the old Mac figure is an estimate until 51.13 | < 5 s | < 20 s |
| The same import stopped past halfway, then resumed: to the stop plus the resume (51.17); the old Mac figure is an estimate until its checkpoint | < 6 s | < 24 s |
| The catalog of that fixture dump (phase 51b) | < 60 MB | < 60 MB |
| Analyze 2,000 albums of that fixture dump, found by artist and title or by label and catalog number, ids hidden (51.13); the old Mac figure is an estimate until its checkpoint | < 2 s | < 8 s |
| One fixture album's candidates, matched and listed as Other Releases lists them (median of 20; 51.13); the old Mac figure is an estimate until its checkpoint | < 5 ms | < 20 ms |
| Open the Discogs tagger, to its window on screen with its catalog checked (median of 5; 51.13); the old Mac figure is an estimate until its checkpoint | < 100 ms | < 400 ms |
| The real import, the 2026-11-01 dump read from the NAS on this Mac (51.13: 1,530 s, 635 MB peak footprint, 1.9 GB most resident); the old Mac has no catalog, and its window offers the import | < 30 min | none |
| Analyze 1,741 fixture albums against a shaped fixture dump: a master of 20 to 100 releases each, 1 in 14 found only by its artist (73.1: 4.6 to 4.9 s, 290 to 330 MB more footprint at the peak, most of it still held with the matches); the old Mac figure is an estimate until its checkpoint | < 10 s | < 40 s |
| The tagger window with those 1,741 albums analyzed, a refresh of its Exact tab (median of 20; 73.1); the old Mac figure is an estimate until its checkpoint | < 10 ms | < 40 ms |
| The same window, Apply to All in Exact: the main thread's time for the write's progress, two reports a file, as the tag writer sends them (73.1: 192 to 286 s for about 18,400 files before 73.9, 5 to 8 ms a report; the budget is 73.9's aim); the old Mac figure is an estimate until its checkpoint | < 5 s | < 20 s |
| Approve a staged 12-file fixture album, local: the sheet's moves, the lossy-origin check of its two five-minute 24/96 files, and the import (73.1); the old Mac figure is an estimate until its checkpoint | < 5 s | < 30 s |
| The same with the lossy-origin check and the library folder's listings on the slow simulated NAS: 23 ms to open, 10 ms a 1 MB block, 45 ms a listing (73.1); the old Mac figure is an estimate until its checkpoint | < 10 s | < 40 s |
| Organize Selected Files over 2,000 fixture files in a library folder of every fixture artist, local: the plan and the moves (73.1); the old Mac figure is an estimate until its checkpoint | < 15 s | < 60 s |
| The same over about 200 fixture files, the library folder's listings on the slow simulated NAS: 45 ms a listing, 10 ms any other question (73.1); the old Mac figure is an estimate until its checkpoint | < 15 s | < 30 s |
| Type-to-select a key over every fixture title, sorted by title (p95; 73.1); the old Mac figure is an estimate until its checkpoint | < 20 ms | < 80 ms |
| A 3 MB body read through `HTTPSClient` from a stand-in server, asked from the main actor (73.1); the old Mac figure is an estimate until its checkpoint | < 50 ms | < 200 ms |
| The web remote's whole Artists list, read and encoded on the server, over every fixture track (p95; 10b); the old Mac figure is the plan's, to be measured at its checkpoint | < 30 ms | < 150 ms |
| A web remote search, its artists, albums and tracks, per keystroke (p95; 10b); the old Mac figure is the plan's | < 25 ms | < 100 ms |
| An album's tracks, the web remote's first range of them (p95; 10b); the old Mac figure is the plan's | < 10 ms | < 50 ms |
| The web remote's whole library of tracks sorted by artist, 50 ranges of 200 spread down it (p95; 98g: 75 ms before its sorted list was kept); the old Mac figure is an estimate until its checkpoint | < 5 ms | < 25 ms |
| The real catalog of that dump (51.13: 35.89 GB) | < 40 GB | none |
| Analyze on the real catalog, per album and for the owner's 1,741 albums with a release id, ids hidden (51.13: 4.1 ms, 7.2 s) | < 10 ms, < 15 s | none |
| One album's candidates on the real catalog, matched and listed, warm (51.13: 15.7 ms for the median of five albums; 167 ms, 437 ms cold, for The Dark Side of the Moon's 1,555 releases) | < 50 ms; < 1 s for the most releases | none |
| Open the Discogs tagger on the real catalog (51.13: 33 ms, 79 ms the first time) | < 100 ms | none |

## Phases

Phase 85 is what phase 84 left on 2026-11-11; phases 10 and 13 are from the original plan and haven't been built.

### 85. The file splits and the performance rerun

Left from phase 84 when the owner landed it early on 2026-11-11. Its triage (in the archive,
under [phase 84](plan-archive.md#84-a-codebase-agents-can-keep-changing-safely)) has the
detail of each item.

- [ ] **The splits** (84.29, 84.30): `AppCommands` and `AppMenus` per area in `Core/Commands`,
      then `LibraryBrowser.swift`, `AppDelegate.swift`, `TrackTableController.swift` and
      `BrowserModel.swift` along the seams the auditor drew, code moves only, with
      `size-allow.txt`'s ceilings and map.md brought down to match.
- [ ] **`DeviceOutput`'s mutation entries** (84.8), by ranges of about 150 mutants, with tests
      for the survivors that matter.
- [ ] **Performance rerun** (84.31): on a quiet machine, alternating with main's binary, Analyze
      1741 first, then Approve local, Apply to All, the over-budget and tight rows and the
      playback rows.
- [ ] **Code review** of phase 84's 52 commits, which landed without one: `/code-review high`
      on `5fb2cabe..` the landing commit, its confirmed findings fixed.

### 99. A particle visualizer (exploration)

Asked for on 2026-12-07: an MVP of a visualizer in the manner of Robert Hodgin's Magnetosphere
2.0 (a flock of particles that a few audio-driven orbs push around), lean, with no new
dependencies, and in HDR on a display that has the headroom. It is an exploration: the branch
`phase/99-visualizer` stays off main until the owner has seen it, so it gets no version bump
and no full gate, and its ADRs (0243, 0244) are renumbered if main takes those numbers first.

Decided up front, each recorded in its part's ADR:

- **System frameworks only:** Metal, MetalKit and QuartzCore beside Accelerate. Shaders are
  Metal source in a Swift string, compiled at window open with `makeLibrary(source:)`, since
  `swift build` compiles no `.metal` file; a compile error is thrown and shown.
- **The tap is on the producer side**, as the Later note on a live visualizer asked: the IO
  proc and `HALRender` don't change. The reader delays what it reads to what the device has
  consumed, so the picture follows the sound and not the ring's fill.
- **No neighbor search:** particles are splatted into a coarse 3D grid of density and
  velocity, and each particle steers by sampling it, so the cost is linear in the count.
- **HDR is the same picture with more room:** the scene is linear light in a half-float
  target, and the last pass maps it to the screen's current headroom, 1 on an SDR screen.
- **Not in the MVP:** UPnP output and DoP have nothing tapped, and the orbs only idle;
  no settings, presets or bloom chain.

**Where the run stands, and the rules from 99u on (2026-12-10).** Done since 99t: 99t's review and
fixes (ADR 0259, including Apple-GPU gated Species Life), dark trails set to `0` with HDR
highlight compression/roll-off and gestural high-energy trail restraint (ADR 0257 amended), 99t2
(ADR 0266: particle-grid chain lightning, `speedSpread`, 5 `IdleSleep` rest archetypes, brighter
`PianoKeys` glints, plus the `encodeSteer` `atlas`/`field`/`curl` texture-binding fix), and 99t3
(ADR 0267: full `Tune` audit and table-driven `ParameterOrchestrator` moving 50 additional flock,
orb, spread-field, event, and director tunes). Next, in this order, depth before breadth (the owner, on 2026-12-10: every later part builds
on 99u's legibility and 99u2, so they come first): 99u's Wave 1 (7 geometric formations,
`ShapeMix`, `FlockFormationShaders`, ADR 0260); the fixes from the Opus reviews of 99q to 99t3,
which Sonnet subagents built on 2026-12-09 (99q, 99r, 99r2, 99s, 99t and its fixes, 99t2, 99t3,
each read again against what was asked); 99t4 (the director's own module, per-test timing, the
`mbp2021` script, ADR 0272), its module split only once Wave 1 and those fixes are committed,
since it moves files; 99t5 (the corpus and the renders the quality rounds read, ADR 0273), after
which a quality round follows every part; 99u's Legibility section on Wave 1; Wave 2 (7
audio-reactive formations, with its amendments of 2026-12-10); 99u2 (`LeadVoice`, `PitchMap`,
`TrackCast` and the focus figure, ADR 0271, rules 12 to 16); 99v0 (understanding a track: the
reading sheet and the owner's marks, knowing a track as it starts, the deep map, reading by
kind, the score, ADR 0274; its parts a to c need no GPU and build beside the parts above);
99v's part 2 (song-map cues,
`returnOf`, song arc, `peakStretches`, `MelodyPath`, and the repeating-riff `RiffDriver`, ADR
0261); 99v2 (camera choreography and `CameraPlan`, ADR 0268); 99w's part 2 (stereo tap and
visuals, vocal visuals, ADR 0262); then the full `VisualizerTests` (including `.soak`),
`./scripts/check --changed main`, and the Phase 99 retrospective. 99x (`CursorOrb`,
`PerformanceControls`, `?` key overlay, ADR 0263) and the rest of 99y (`DisplayLayout`,
`AirPlayRouting`, ADR 0264) are deferred until after the performance passes, because they don't
improve the picture.

**Prune as you go.** A part may add a feature only if it also fixes or cuts a weak one. Each
spec names what it fixes or cuts, and the part's Result says what went.

**Performance, three ways** (the owner, on 2026-12-10: "no optimization is too small if it gets
us better overall FPS"). The goal is 120 fps at 120 Hz, full screen, HDR, on the primary Mac's
XDR display.

- **A parallel lane on `mbp2021`**, running while the parts above are built, so it doesn't
  contend with the builders' tests and quality renders for the primary Mac's GPU. Its baseline
  is one fixed matrix of worst-case scenes at the display's native resolution, timed pass by
  pass (steer, draw, trails, tone, present, and the per-frame CPU path). Each experiment is
  measured alone against that baseline and kept only above a set gain. A ratchet test holds
  the frame time: a later change that gives time back fails it. The M1 Max is slower than the
  primary Mac, so a gain there is a gain here, and the budget is checked on the primary Mac
  before a change lands.
- **A comprehensive pass at the end**, in addition to the lane: several agents fan out to find
  where the time goes (steer, draw, trails and tone passes, the per-frame CPU path, memory
  bandwidth, presentation and frame pacing), the orchestrator writes the plan from what they
  find, and it is built, measured and reviewed like any other part.
- **A second comprehensive pass after the first**, a distinct step and a repeat of the whole
  process (identify, plan, review, build, measure) by agents in a fresh context that have not
  read the first pass's findings or plan, only the code and the numbers as they then stand, so
  that it finds what the first missed.

**Quality rounds** (the owner, on 2026-12-10, from a review of this plan). Builders pass
numeric tests, and most Results say "not known: how it looks". Nothing judges the picture, so
more parts don't make it better. Once 99t5 has built the renders, a round runs after every part,
and rounds repeat after the last part until the stop rule. A round:

1. Renders the corpus (99t5): for each track the timeline, the scorecard, the contact sheet and
   the motion strips, on the primary Mac under the GPU lock.
2. Critics, one agent per two or three tracks, look at the sheets and strips (the Read tool
   shows a PNG) against the rubric in ADR 0273: does each shape read, is there a focal point
   and some dark, can a change in the picture be tied to a change in the music, do two tracks
   look unlike each other, and plain defects (a white frame, a blob, a still model, banding, a
   jump). Each finding names the track, the time, the still and what is wrong. They read no
   code and no earlier round's findings.
3. A second agent tries to refute each finding from the same stills. Only confirmed ones go on.
4. The orchestrator picks the top three to five by how much of the corpus they touch, writes a
   spec for each, and builders fix them, as any part is built.
5. Re-renders the tracks the fixes touch. A judge sees each before and after pair in a random
   order, not told which is new, and says which is better and why.
6. A fix lands only if the judge prefers it and no scorecard figure leaves its band on any
   track. A fix that fails is reverted, not tuned in place, and the Result says so.

The round's Result lists the findings, what landed, what was reverted and the scorecard's
change. The stop rule: two rounds running whose top confirmed finding the orchestrator and the
judge both call minor.

**The owner's eye.** Agents left alone tune toward a generic picture. Each round also writes
about ten short clips (99t5's video) of its weakest and strongest moments into one folder with
an index. The owner marks each keep, kill or more of this, with a line of why where they want.
The marks are added to the rubric as text, and the kept stills become the critics' reference
of what good looks like. A round never waits for the marks: it takes whatever is there when
it starts, and the list of unmarked clips goes in Waiting on the owner.

**The build's own upkeep** (the owner, on 2026-12-10). Phase 99 has run about 30 parts with no
retrospective, and Results stopped giving costs around 99p.

- **A retrospective every three parts**, as the [Retrospective](#retrospective) section says
  for phases; in phase 99 a part or a quality round counts as one. Each has a budget to land
  its top one or two changes to a script, a brief or this plan before the next part starts.
- **Every Result gives its cost again**: each subagent's tokens, tool calls and wall time, and
  the wall time spent in tests and in renders, so the retrospective has figures.
- **A fix goes to the agent that built the part**, with its context, not to a new one
  (13 to 25 minutes a round in the 2026-11-08 retrospective). One review, then a check of the
  fixes; a second full review only where the first found something severe.
- **GPU work has two lanes and no more**: the primary Mac under the GPU lock, and `mbp2021`
  through 99t4's script. Director-side parts need neither once 99t4 has split the module.

The owner asked, on 2026-12-09, for each part to be built by a Sonnet subagent, and on
2026-12-10 changed that to Opus for building and reviewing (whatever the plan's step 2 says).
Each part is specified in writing by the orchestrator before it is built, in parts small enough
for one builder. Every builder and
reviewer reads these rules, which the code already follows but nowhere states:

These are rules the code already follows but doesn't state in one place. The reviews of 99r and
99s found a breach of one of them each time. Break one only if your spec says so, and then say
so in the ADR.

1. **Everything is particles.** No effect is drawn over the simulation: no lines, arcs, shapes
   or overlays in the tone pass or anywhere else. An effect emerges from the particles
   themselves: where they go (forces, pulls, grid channels), how fast they move, and their
   light and color in the steer or draw pass.
2. **Weight 0 is the old picture.** A new effect at weight 0 changes no pixel and costs no
   measurable GPU time (an early-out on a uniform). New defaults may change the first-run look
   only if the spec says so, and the ADR then says what changed.
3. **Never evict, never shrink a planned event.** Bursts, shocks, comets and drops from the
   director and `SongPlan` win. Anything new that shares `FlockEvents` slots takes only a free
   slot or one of its own kind (see `startShake` and `startPart`), and it never resets a running
   burst's age or size.
4. **Everything eases.** No value jumps from one frame to the next. That includes a track change,
   a seek, a pause, a rebuild and a reseed: in-progress effects ease out and new ones ease in.
   On a track change, reset every per-track state (as `restartMelody` and `FlockRenderer.follow`
   do), and decide on purpose what a seek resets.
5. **Seeded, deterministic, per track.** Randomness comes from the track's seed (`SeededRandom`),
   drawn at fixed moments, so the same track gives the same picture.
6. **Calm and hard are separate worlds.** An effect meant for one is gated by the calm gate,
   hardness or drive, so it never leaks into the other. Check both a calm and a hard signal in
   the tests.
7. **The director drives every value.** A new tuning value is a panel value that the director
   moves: it wanders within a range, follows the music, morphs over time and shows as a marker
   on its panel row through `Direction.value(of:)`. A value the director leaves fixed needs a
   reason in the ADR.
8. **Respect the event cadence.** Nothing new fires on top of a burst or comet, within
   `CameraCuts.afterBurstBeats` of one, or while the flock gathers for a planned event, unless
   the spec says it belongs there.
9. **Linear in the count, inside the budget.** No neighbour search; a grid channel costs memory
   and bandwidth, so measure it. 2M particles at 1920×1080 stay under 8.33 ms of GPU time, and
   the Intel 150k tier still builds and runs.
10. **Don't cut scope to make a test pass.** If a test that existed before you fights the spec,
    work out why. If the spec is wrong, stop and say so in your reply rather than removing the
    feature or weakening the test.
11. **Test on real music where the spec asks.** `FlockTrackTests` (`VISUALIZER_TRACK=<file>`,
    plus `VISUALIZER_RENDER`, `VISUALIZER_STILLS` and so on, documented at the top of
    Tests/VisualizerTests/FlockTrackTests.swift) runs the director over a real file. It only
    reads, and writes its timeline and summary under `.build/visualizer-track/`. Run it only on
    the tracks the spec names, and report the numbers from its summary.

Rules 12 to 16 are new, from a review of this plan on 2026-12-10. The code doesn't follow them
yet: 99u2 builds what they need, and every part after it keeps them. They are about what a
viewer can read in the picture, which the rules above don't cover.

12. **One lead voice per channel.** A channel is something the eye follows: the hue, the
    formation's parameters and axis, the orbs' arrangement, a place in the frame. When several
    musical drivers want one channel (the key, the timbre, the melody, the riff, the piano, the
    voice, the element layers), one of them leads it and the rest ease to 0 on that channel. The
    lead is the most confident driver, chosen per section and handed over at a section's
    boundary or when the lead's confidence falls, eased. Drivers are never summed on a channel.
13. **A value a driver owns doesn't wander.** Rule 7's wander, drift and morph on a value ease
    to 0 while a musical driver leads it, and come back when it lets go. Test it: over the
    stretch a driver leads a value, the value follows the driver (their correlation is over a
    bound) and the same stretch with another seed gives the same motion.
14. **Pitch means one thing.** One mapping from pitch to a place and one from pitch class to a
    hue, defined once and used by every pitched driver (the piano's notes, the melody's path,
    the riff, the voice, the cymatics modes). A new pitched effect uses them and adds none.
15. **A track has a cast.** Each track draws, from its seed and character, a small set to work
    with: 3 or 4 formations, 2 palettes, one camera family and a home hue. The director
    develops that set over the song (99v's arc and returns) and doesn't reach outside it but
    for a planned peak. Two tracks of one character should still look unlike each other, and a
    long track shouldn't show the whole library.
16. **A shape must read, not only form.** A formation is checked from its framing camera, as
    the viewer sees it: its silhouette, its holes dark, a cue for depth, and time held with a
    steady camera. 99u's Legibility section has the measures. A shape that fails them after
    one attempt at a fix is cut, and the ADR says so.

The finished parts (99a to 99n, 99p to 99t3 and 99z) and every Result paragraph up to 99r2
are in [plan-archive.md](plan-archive.md#99-a-particle-visualizer-finished-parts), unchanged. The
Opus reviews of 99q to 99t3 read them there. What follows is the open work.

- [ ] **99o. A bust in the flock, a spike** (ADR 0254). Skipped for now at the owner's word
      (2026-12-09), so no scan is fetched or bundled. The owner, on 2026-12-09: shapes
      that "represent e.g. faces, statue busts, etc, but in gestural ways that don't
      repeat ... classical roman statues, busts, etc. that look 3d, sometimes looking at it
      from front, back, side, etc. kind of an ode to humans". This phase answers one
      question before any more is built: does a face read in the flock at all, and does a
      gestural drawing of it look like a sketch or like noise? Kept or dropped by the
      owner's eye on stills and a recording; the ADR says which and why.
      - **One scan**: the Smithsonian's plaster bust of Rutherford B. Hayes by Olin Levi
        Warner, 1876 (National Portrait Gallery, NPG.76.27), CC0, 75k vertices. It's a
        19th-century portrait bust, not a Roman one; it stands in until the license of a
        Roman scan is settled. The Scan the World scans of Roman busts are CC BY-NC-SA 4.0
        where a license could be read (the Bust of Marius, Zenodo record 20227306): a point
        cloud made from one would be an adaptation under the same license, and that needs
        the owner's decision before it ships.
      - **The point cloud**: a tool samples the mesh once into about 100,000 points, each
        with its surface normal and how sharply the surface bends there, into a small file
        the app bundles. Not a dependency, but a new bundled asset: the owner agrees to it
        before it lands.
      - **A Bust formation**: a share of the particles, set by a parameter, each pulled to
        a point of the cloud, as the other formations pull to theirs; the rest flock on, so
        the bust emerges from the flock and leaves into it. The bust turns slowly and the
        camera sees it from the front, the side and the back in turn.
      - **Gestural**: the particles go only to the points where the surface bends sharply
        (the brow, the nose, the lips, the hair, the edge of the bust) and to the
        silhouette from where the camera stands, so it reads as strokes rather than a
        filled surface, and the drawing changes as the bust turns. A different subset of
        points each time it forms, so no two showings match.
      - **Not in this phase**: procedural heads, more scans, a morph between busts, the
        director bringing the bust in by the music, a bust tied to the voice. Each waits on
        the answer.
      - Checked at 1 and 2 million particles, in mono and in the hues, with and without
        trails: stills from the front, the side and the back, a recording, and the GPU's
        time against the field without the bust (budget: under 0.5 ms more at 2 million).
- [ ] **99t4. Faster loops: the director's own module, per-test timing, a second GPU lane**
      (ADR 0272). The owner, on 2026-12-10. No change to the picture. The test tooling already
      runs only affected targets, skips `.soak` in `--changed`, locks the GPU across worktrees
      and caches the pipelines; these are what it lacks.
      - **The director's own module.** Any change under `Sources/Features/Visualizer` reruns
        all of `VisualizerTests` (453 tests) behind the GPU lock. 15 of the feature's 83 files
        import Metal, MetalKit, AppKit or QuartzCore, and 17 of the 49 test files import Metal.
        The rest (the director, the song plan, the looks, the orchestrator, the colorist, the
        camera's plan, the events, the tuning registry and its values) move to a module of
        their own with no Metal and no AppKit, and their tests to a target of its own, which
        takes no GPU lock and runs beside other worktrees. `Visualizer` imports it. A move
        only: no behavior, no renames beyond what the split needs, `docs/map.md` and the
        architecture check updated. 99u2, 99v and 99v2 are nearly all director-side, so it
        comes before them. It waits until Wave 1 and the review fixes are committed.
        Measured, before and after: `./scripts/check --changed` wall time for a change to
        `Director.swift`, and for one to `FlockShaders.swift`.
      - **Per-test timing and a budget.** `.build/test-durations` holds a figure per target.
        `scripts/test` also records each test's time for the Metal targets, and prints the ten
        slowest. A GPU test that isn't `.soak` stays under 2 s on a quiet machine; a slower one
        is made smaller (fewer particles, fewer steps, one renderer shared by a serialized
        suite) or tagged `.soak` with the reason. The check fails when the GPU target's
        `--changed` time passes its recorded figure (36 s on 2026-12-09) by more than a
        quarter, measured holding the lock so contention doesn't count.
      - **A script for `mbp2021`.** `scripts/remote <host> <command…>` syncs the worktree to a
        folder of its own on the host (rsync, without `.build`), runs the command there under
        that host's GPU lock, and copies named outputs under `.build/` back. `mbp2021` has the
        Xcode in `.xcode-version` (27.2) and a checkout. The performance lane and a second
        render lane use it; no agent writes its own ssh and rsync lines. Reading music stays
        on the primary Mac: the host gets 99t5's cached features, never a music file.
      - Tested: the module's tests pass with no Metal linked; the timing file has a line per
        test; the budget fails on a planted slow test; `scripts/remote` on a stand-in host
        (`localhost`) syncs, runs and copies back.
- [ ] **99t5. The eyes: a corpus, cached features, sheets, strips, clips and a scorecard**
      (ADR 0273). The owner, on 2026-12-10. What the quality rounds read. It moves the offline
      half of 99y's clip recording here; the live recording stays in 99y.
      - **The corpus.** About 20 tracks: the eight named in this plan so far (the hard
        techno remix, "Breathe", the two ambient tracks, "C U Soon", Caspa's "Louder", the
        Op. 74 quartet, "... Und Mittelspiel") and a dozen more for what they leave out: rock,
        hip-hop, vocal pop, jazz, a live recording, an acid track, drum and bass, a mono or old
        recording, a track under two minutes, two tracks that run into each other. The
        orchestrator proposes the list with paths; the owner confirms it, and that
        confirmation is what allows the copy. Read-only copies go in one folder outside git,
        every watched folder and Caches (the folder of 99h2 was in Caches and is gone), named
        in ADR 0273. A manifest there lists each track, why it is in, and the windows worth
        drawing. A track that is missing fails the run; it is never skipped with a note.
      - **Cached features.** The live analysis of a track at the frame rate, and its song map,
        written once beside the corpus under the file's stamp. A run replays them into the
        director with no decoding. A change to the analysis code makes them stale, by a hash
        of its sources.
      - **Three depths of run**, one command each, results under `.build/visualizer-corpus/`:
        the timeline only (director, no GPU, the whole track, seconds a track); the sheets
        (GPU, only the manifest's windows and the moments the timeline flags: each look's
        start, each shape's showing, each burst, the quietest and loudest stretch, at a
        reduced count that keeps the composition); the full run (the track's whole length at
        2 million, for the scorecard's GPU figures and the clips).
      - **A contact sheet** per track: one still per flagged moment, labelled with the time,
        the look, the lead voices and the section, small enough to read in one image, with
        the full stills beside it. **Motion strips:** 8 consecutive frames an eighth of a
        second apart at each flagged moment, in a row, so a critic can see motion, a jump or
        a strobe from stills.
      - **Clips.** The harness writes a window of frames to a video file with the track's
        audio for that window (AVFoundation, which the owner agreed to for 99y), for the
        owner's marks. Tone-mapped to SDR, and HDR where the writer allows; the ADR says
        which.
      - **The scorecard.** One row per track, each figure with the band it should stay in:
        lit share, white share, the contrast and focus figures, time on shape and the share of
        showings that count, who led each channel and for how long, rule 13's correlation,
        look changes and the longest stretch without one, bursts and comets, the cast, and GPU
        ms mean and worst in the full run. A stored baseline per track; a run prints what
        moved and what left its band. Figures that 99u's Legibility and 99u2 add join it as
        they are built.
      - Tested on generated audio: the features replay to the same timeline as a decode; a
        changed analysis source makes them stale; a missing track fails; the sheet has a still
        for each flagged moment; a strip's frames are consecutive; the scorecard flags a
        planted figure outside its band. Measured: the time of each depth of run over the
        corpus, and the first round's baseline.
- [ ] **99u. Expanded formation library** (ADR 0260).
      Add 14 formations in `FlockFormationShaders.swift` (zero-cost when weight = 0, each with
      shape-aware camera framing hints and GPU shape tests):
      - **Wave 1 (geometric and flowing)**: helix/braid (twist speed from tempo), torus knot
        `(p, q)` retying on phrases, spiral galaxy (arms tighten in builds), pulsing sphere
        (pumps with kick), torus/donut (spin from mids), Möbius strip (slow/calm tracks), and
        tunnel (fly-through speed from drive, paired with inside camera).
      - **Wave 2 (audio-reactive and dynamical)**: cymatics (Chladni nodal lines from melody
        pitch), wave terrain (low-band ripples), spectrum landscape (height from live FFT
        bands), strange attractors (Lorenz, Aizawa, Thomas drifting with intensity), nova
        (burst outward and fall back), rain/fountain (gravity streams, density from onset
        rate), and sub-flocks (3 to 6 chasing/merging swarms, count from arrangement busyness).
      Implementation plan (the orchestrator's spec, 2026-12-09):

      The orchestrator wrote this spec. The plan text is in docs/plan.md ("99u."). It is built in two
      waves, one builder each: wave 1 builds the machinery and the 7 geometric shapes, and wave 2 the
      7 audio-reactive ones on wave 1's machinery.

      **The machinery (wave 1)**

      Today the 4 spring formations are weights in `u.form` (sheets, lattice, rings, columns), and
      `Formation` cases map to them in `LookShape.of`. Adding 14 more weights to the uniform and the
      shader doesn't scale, so the new shapes go through one generic path.

      - **`Formation` gains the 14 cases.** Every existing switch over `Formation` handles them:
        `picks`, `framing`, `hard`, `LookShape.of`, `cameraFraming`, the panel's choice, TuneHelp, and
        `LookDirector`'s weights. The director picks a shape by the track's character, as the plan
        says for each: for example Möbius on slow and calm tracks, tunnel with drive, nova and
        fountain with onsets. Each shape is in the calm set, the hard set or both, on purpose.
      - **Two shape slots.** `LookShape` carries a `ShapeMix`: up to two (kind, variant, weight)
        entries. `mixed(with:_:)` crossfades them: the outgoing shape's weight falls as the incoming
        one rises, keeping the two strongest. The renderer passes them as one float4 of kinds and
        variants and one of weights, plus one float4 of shape parameters (phase, twist, pump, spin)
        that the director sets each frame. Wave 2 adds what it needs (see below).
      - **One shader function, `shapePull(p, id, u)`.** It early-outs when both weights are 0
        (invariant 2). Otherwise, for each slot, a `switch (kind)` gives the particle's target point
        or flow from its own number (a hash of its index, so each particle has a fixed place on the
        shape). It returns a spring toward that point, by the weight, and it works in the frame of
        the formations' axis `u.axis` and spacing, like `formationPull`. Shapes that are flows rather
        than places (attractors, rain) return an acceleration along the flow instead of a spring.
        Put it in a new `FlockFormationShaders.swift` source string, interpolated into `FlockShaders`
        as `SwarmShaders.source` is.
      - **The variant field lets a shape change form without a jump.** A torus knot's (p, q), the
        sphere's lobes and the attractor's type are each a variant. A change of variant on a phrase
        ("retying on phrases") is a crossfade from slot (kind, v1) to slot (kind, v2) over a beat or
        two, through the same two slots.
      - **Framing.** Each new case gets its `cameraFraming`, the rule being down the axis for things
        with a hole (torus, tunnel, rings of the galaxy) and side-on for sheets and terrains. The
        tunnel's look pairs it with the inside camera.
      - **The pull's strength.** The pull follows the Formation Pull panel value and 99r's ambient
        variety looseness, as the old four do, so calm haze loosens a shape the same way.

      **Wave 1 shapes: geometric and flowing**

      1. **Helix or braid:** 2 or 3 strands, the twist's speed from the tempo (one turn per phrase,
         say).
      2. **Torus knot (p, q):** retied on phrases, by the variant crossfade.
      3. **Spiral galaxy:** 2 to 4 arms, wound tighter as a build's intensity rises.
      4. **Pulsing sphere:** a shell whose radius pumps with the kick (the low band's pulse).
      5. **Torus:** spins about its axis at a rate from the mids.
      6. **Möbius strip:** slow, for calm tracks.
      7. **Tunnel:** rings along the axis that scroll toward the camera, fly-through speed from the
         drive, paired with the inside camera.

      **Wave 2: audio-reactive and dynamical**

      On wave 1's machinery, with no new mechanism unless the spec below says so.

      8. **Cymatics:** Chladni nodal lines on a plate square to the axis, `cos(nπx)cos(mπy) −
         cos(mπx)cos(nπy) = 0`. The particle is pulled down the gradient of f². n and m come from the
         melody's pitch class and octave (`Melody`), and a change of note crossfades the modes as a
         variant.
      9. **Wave terrain:** a height field over a plane, rippled by the low band.
      10. **Spectrum landscape:** a height field whose rows are the live bands. This needs the bands
          in the shader: add one small array of float4s (8 to 16 band levels, smoothed) to the
          uniforms or a buffer, filled from what `LiveAnalysis` already gives the director.
      11. **Strange attractors:** Lorenz, Aizawa and Thomas as variants. The particle follows the
          attractor's vector field, scaled into the bounding sphere, at a speed set by the intensity.
          It is a flow, not a spring.
      12. **Nova:** a shell that bursts outward and falls back, the radius driven by a CPU-side timer
          started on an onset or accent. It must respect invariant 3, so it is the shape's own
          motion and not a `FlockEvents` burst.
      13. **Rain or fountain:** streams under gravity along the axis, their density from the onset
          rate. A particle that leaves the bottom re-enters at the top (or the fountain's mouth). That
          is a respawn, which the draw path already skips as a jump.
      14. **Sub-flocks:** 3 to 6 centres that chase and merge. The CPU moves them; the uniform carries
          up to 6 centres (float4 each), and a particle belongs to one by its own number. How many
          there are comes from how busy the arrangement is (onset rate, active layers from 99s's
          `ElementLayers`).

      **Wave 2, amended 2026-12-10 (from a review of this plan)**

      - **Cymatics takes its note from a driver that holds up.** `Melody` held a drone's C on
        "Breathe" and its palette is off by default (99j), so a plate driven by it would sit on
        one mode. The mode follows the lead pitched voice (rule 12): the struck notes when the
        piano is confident, the `SynthMotifTracker`'s motif when it is, `Melody` last. With none
        confident the modes change on phrases, seeded.
      - **Nova must not look like a burst.** Say in the spec what the eye sees that a
        `FlockEvents` burst doesn't show (the fall back to the shell, a repeat on each accent),
        and compare stills of both. Cut it if they read the same.
      - **Sub-flocks must not look like Species Life** (99t). The same check: named centres that
        chase and merge against a matrix of species. Cut it, or fold it into the species, if
        they read the same.
      - **Spectrum landscape is the owner's call.** It is the one shape that is a plain spectrum
        display. Build it last, and show the owner a clip before the director may pick it.

      **Legibility (both waves, added 2026-12-10; wave 1's second review checks it)**

      The shape test below shows that particles arrive at a shape. These show that a viewer can
      read it (rule 16). Wave 1 is built and doesn't do these yet.

      - **A share holds the shape, the rest flock.** Every particle pinned to a thin surface
        stacks to white at 2 million, the light ceiling dims the frame, and the picture looks
        like a still model. A Shape Share value (the director moves it) sets how many particles
        take a place on the shape. The rest flock around and through it.
      - **A crossfade erodes and grows.** Two weighted springs put each particle at the mean of
        its two places, so the middle of a crossfade is a blob. Each particle switches from the
        outgoing slot to the incoming one at its own moment, by its own number, eased over a
        short time of its own, so one shape thins while the other fills in.
      - **A cue for depth.** A torus knot or a Möbius strip drawn as flat additive points reads
        as a tangle or a ring. Each shape gives its surface normal or tangent with its place.
        A particle on the shape is lit by how it faces the camera, brighter at the rim, and
        moves along the surface, so the twist and the crossings show. Light and motion of the
        particles only (rule 1).
      - **Tested as seen.** For each shape, from its framing camera: the lit pixels against the
        shape's own silhouette drawn from its formula (overlap over a bound), and the holes
        dark (the torus's centre, the tunnel's bore, between a knot's strands: their light
        under a share of the shape's). Mid-crossfade, the frame's lit cells match one shape or
        the other better than a blob at the centre. The white share with a shape at weight 1 at
        2 million stays under the ceiling without the exposure coming down.
      - **Time on shape.** `FlockTrackTests` reports, for each showing of a shape, the seconds
        it was formed (the shape test's distance under its bound) with a steady camera, before
        a burst, a takeover, a macro-event, a cut or a change of look broke it. A showing under
        about 8 beats doesn't count as shown. The director holds a shape long enough to count.
      - **Views that read.** Each shape lists a few views it reads from (elevation, side and
        distance), with `cameraFraming`'s as the first. 99v2's jumps pick among them.

      **Tests and measures (both waves)**

      - **A GPU shape test for each shape:** start from noise, step N frames at weight 1, and check
        that the mean distance to the shape falls below a bound.
      - **The audio drives are wired:** the helix's twist follows the tempo, the sphere pumps on a
        kick, the cymatics mode follows the note, the landscape follows the bands, and so on.
      - **The crossfade is smooth:** a change of variant or shape has no per-frame jump in the mean
        particle position past a bound.
      - **Zero cost when unused:** GPU ms with no shape is unchanged at 2M, measured.
      - **GPU ms at 1M and 2M** for each wave's heaviest shape.
      - **The director picks them:** over 200 seeds of calm and hard characters, each new shape is
        picked at least once in its intended world and never in the other.
      - `FlockTrackTests` on the hard track and "Breathe": which shapes the director chose and when.
- [ ] **99u2. A lead voice, one meaning for pitch, a cast for each track, a focal point**
      (ADR 0271). From a review of this plan on 2026-12-10, at the owner's word. It builds what
      rules 12 to 15 need, over the drivers that exist, before 99v and 99w add more.
      - **What is wrong today.** `Direction.baseHue` is the panel's hue plus a constant drift,
        a wander and the hue jumps, then pulled to the key's hue, then to the timbre's warmth
        (`Colorist.Frame.pulled`). The chord bends the palettes, the element layers recolour
        up to 12% of the particles, and the melody palette has a hue of its own. Each is
        diluted by the others, so none can be seen. 99v adds the riff's pitch class and 99w
        the voice. The orbs' arrangement and the formation's axis and twist are headed the
        same way.
      - **`LeadVoice`.** A value type in the director. Each driver reports a confidence (the
        key, the timbre, `Melody`, `PianoKeys`, `ElementLayers`, the `SynthMotifTracker`'s
        motif; later the riff and the voice). For each channel (hue, shape parameters and
        axis, orb arrangement, place in the frame) it names one lead and gives every driver a
        share, 1 for the lead and 0 for the rest, eased. It chooses at a section's start, and
        between sections only when the lead's confidence falls under a floor. With no driver
        confident the channel is the director's own, as now. The log says who leads what.
      - **The hue first.** The key gives the track's home hue (see the cast). The pulls of
        `Colorist` and the melody's hue go through the lead's share and are no longer applied
        one after another. The constant turn of `hueTurns` and the wander act only while no
        driver leads the hue.
      - **Owned values stop wandering** (rule 13): `ParameterOrchestrator` and the director's
        wanderers take a per-value hold, which `LeadVoice` sets for the values a lead drives.
      - **`PitchMap`** (rule 14): one definition of pitch to a place and pitch class to a hue.
        The piano's low-left to high-right and `Melody`'s order of fifths are what exists, so
        they are the mapping unless the owner picks another. `PianoKeys` and `Melody` read it.
        99v's `MelodyPath` and riff, 99w's voice and 99u's cymatics will.
      - **`TrackCast`** (rule 15): drawn at the track's start from its seed and character, or
        from the map when there is one: 3 or 4 formations (at least one field and one shape),
        2 palettes, one camera family, the home hue. `LookDirector` picks inside it. A planned
        peak may reach outside it once. The log names the cast. Look choices held in the panel
        still win.
      - **A focal point.** The calm target of 0.8 of the frame lit pushes toward an even
        field, which 99i3's stills showed. Beside the lit share and the contrast figure, a
        focus figure from the same 32 by 18 cells: the share of the frame's light in its
        brightest tenth of cells, and the share of cells that are dark. The director holds
        both inside a band by look: a calm field keeps some dark and one brighter region, and
        a shape is the brighter region. Charted in the timeline.
      - Tested: with two confident drivers, only the lead moves the hue, and the other's share
        is 0; a handover has no jump; an owned value follows its driver and not the seed; the
        piano and the melody give one place and one hue for one note; 200 seeds of one
        character give casts that differ, each with a field and a shape, and the looks picked
        over a 10-minute track stay inside the cast; the focus figure holds in its band on a
        calm and a hard signal. `FlockTrackTests` on "C U Soon", "Breathe" and the hard track:
        who led each channel and for how long, the cast, and the focus figure over the track.
- [ ] **99v0. Understanding a track: at once, then deeply, then as a score** (ADR 0274). The
      owner, on 2026-12-10: "a distinct step for focusing on refining director behavior:
      overall shape and song structure ahead of time, making sure we identify the first part
      of a song after changing tracks immediately to get useful visual cues, then understand
      the rest of the song once processed. i want to really be smart and push the idea of
      understanding a track. this could mean so many different things depending on intensity,
      genre, etc." It comes before 99v's part 2, which wires cues from the map this step
      makes. Parts a to c are in `Core/Analysis` with no GPU, so they build beside GPU parts.

      **What is known today, read from the code.** `SongMap` holds, at 10 frames a second,
      the intensity, level, low bands and onset rate; a beat grid; sections; peak stretches;
      and a `SongCharacter` of four numbers (calm, hardness, drops, pace). `SectionFinder`
      puts a boundary where the 16 bands and the onset density, averaged over 6 s on each
      side, differ most, and names a section intro, build, breakdown, drop, main or outro
      from its intensity. That is a dance track's vocabulary. The map holds no harmony, no
      bars or downbeats, no measure of what repeats beyond `returnOf`, no layers, no voice,
      no stereo. The key, the layers, the struck notes, the motif and the voice are heard
      live only, so the director learns of each a second or two after it starts. The map is
      made when its track starts playing (`SongSource.map` on the track's path): 1 to 8 s for
      ten minutes of FLAC, during which the director is live, its character from the tags
      and then the sound over 12 to 40 s, its tempo locking only once a kick enters.

      **From the research** (sources in ADR 0274). Structure analysis has three families:
      novelty (a checkerboard kernel along the diagonal of a self-similarity matrix),
      homogeneity (clustering frames into states) and repetition (stripes off the diagonal).
      Novelty from local features alone is noisy; the methods that hold up add repetition
      over the whole track, on beat- or bar-synchronous features. For dance music the cues
      that mark a transition are the energy's novelty, the count of drum onsets and the
      timbre, and a drop is told from a fake one by the energy after it against the build
      before it. All of it is spectra, matrices and clustering, which Accelerate does: no
      model, no new dependency.

      - [ ] **99v0a. The reading sheet and the owner's marks.** Built first, so every later
            part can be judged. For each corpus track one image: its spectrogram over the
            whole length, and under it, on the same time axis, the map's intensity, beats
            and bars, sections with their labels, events, layers, and the director's plan
            (looks, lead voices, bursts, camera). A critic agent reads it as a picture: a
            boundary the spectrogram shows and the map lacks, a section named wrongly, a
            burst where nothing changes. And an M key in the visualizer window: the owner
            taps it while listening wherever they hear the music change, and the times go to
            a marks file beside the corpus, the track's ground truth. Reported per track: the
            share of marks with a boundary or event within a bar, and the boundaries and big
            gestures with no mark near.
      - [ ] **99v0b. Knowing a track before and as it starts.** Four sources, each replacing
            the last as it arrives, eased (rule 4), each with a confidence:
            - **The prior, at 0 s:** the tags (genre, styles, year, a tempo tag where the
              index holds one), and the stored maps of the same album's and artist's other
              tracks, whose character and tempo are the best guess for this one.
            - **The map made ahead:** the app maps the next track or two of the queue while
              the current one plays, at utility priority, and keeps them, so most changes of
              track have the whole map at their first frame. A track played before has its
              stored map, as now.
            - **The sketch, in a fraction of a second,** for a track that arrives unmapped
              (a double-click, a skip): decode its first 30 s or so and short windows spread
              over the rest of the file by seeking, which gives the opening's character and
              tempo, whether it starts cold or fades in, and a coarse outline of the whole
              (where it is loudest, where it thins, how it ends) before the full map is
              done. Measure it on a local file and on the slow simulated NAS, with a budget
              row for each.
            - **The opening read, live:** the first 2, 5 and 10 s as heard. The beat clock
              is seeded with the prior's or the sketch's tempo, so it locks within two beats
              of a kick and not after several bars. The opening look is drawn from the prior
              and commits as the evidence arrives, once and with hysteresis: it never flips
              back and forth in the first half minute.
            Measured on the corpus against the full map as the truth: seconds to the right
            character, seconds to a tempo lock, the reversals of look in the first 30 s, and
            how far the sketch's outline is from the map's. Tested on generated audio: each
            source's handover has no jump; a wrong prior is overruled within a bound; a
            sketch of a track with a quiet opening and a loud body says so.
      - [ ] **99v0c. The deep map.** `SongMap` grows, each item with a confidence, the
            director using only what is sure. The current map still arrives first, and
            the rest follows as it is computed, so nothing waits. A budget row for the whole.
            - **Bars and form in time:** the downbeat and the bar's length (3, 4, 6 beats),
              half and double time settled, the phrase's length found and not taken as 16
              beats, and a tempo curve for music that drifts or breathes.
            - **Harmony:** chroma by the beat; the key and where it changes; how often the
              chord changes.
            - **What repeats:** a self-similarity matrix of bar-synchronous chroma, timbre
              and rhythm; boundaries from novelty at two scales confirmed by repetition;
              sections clustered and lettered (A, B, A′, C) beside their kinds; the refrain
              (the cluster that returns most, at the highest intensity); a hierarchy of
              sections, phrases and bars.
            - **Layers over time:** `ElementLayers`, `AccentTracker`, `SynthMotifTracker`,
              `StruckNotes` and `VocalDetector` run over the whole file, giving for each
              bar which of kick, bass, hats, pad, lead, piano and voice are present, with
              each entrance and exit as an event on its beat, and the stereo width.
            - **Rhythm by section:** four on the floor, a breakbeat, half time, swing, no
              pulse; and for bass music the rate of the bass's wobble.
            - **Tension:** a riser (the centroid or a noise band climbing), a roll (the
              gaps between hits halving), a filter sweep (the low bands emptying), the
              rest before a drop, and a drop checked against what follows it, so a fake
              one is named a fake.
            - **Single moments:** a stop, a fill, the largest hit, the quietest point, a
              key change, a tempo change, the last chord, where a fade begins, applause.
            - **The shape of the whole:** its loudness range, and one of a few arcs (a
              ramp, an arch, terraces, a plateau, a drone, through-composed), with where
              the peak is.
            - **Surprise:** for each bar, how far it is from what the track has done so
              far, so the director keeps its largest gestures for what is new.
            Tested on generated audio with known bars, keys, forms, entrances, risers and a
            fake drop. Reported on the corpus through 99v0a's sheets and marks.
      - [ ] **99v0d. Reading by kind.** What there is to understand depends on the music, so
            a `TrackReading` picks one or a mix of a few ways to read a track, from its
            character and the deep map, with a confidence, and falls back to the general one:
            - **Four-on-the-floor dance:** the grid, phrases of 16 and 32 bars, layers
              entering and leaving, builds and drops.
            - **Breaks and bass (drum and bass, dubstep, trap):** half time against the
              tempo, the drop and its rest, the bass's wobble.
            - **Ambient and drone:** no grid. Texture and harmony drifting over minutes,
              swells, and rare events that each matter.
            - **Songs (rock, pop, hip-hop):** verse, refrain and bridge by repetition,
              where the voice is, a solo.
            - **Acoustic and classical:** dynamics from very quiet to very loud, phrases
              ended by breath or silence, a tempo that breathes, families of instruments
              entering.
            - **Jazz and live recordings:** who is soloing, swing, applause left alone.
            - **A solo instrument (the piano of "C U Soon"):** notes, register, phrases.
            Each names its own sections, what counts as an event and which values matter,
            in one table, so a new way of reading is a row. Tested: each corpus track gets
            the reading the manifest expects; a mixed track gets a mix; an unknown one the
            general reading.
      - [ ] **99v0e. The score.** `SongPlan` becomes the whole song laid out before it
            plays, from the deep map and the reading:
            - a role for each section in the arc, and a look from the track's cast, a
              return bringing its look back changed a little;
            - the lead voice of each channel planned per section from the layers (rule
              12), so an entrance changes the picture on its own beat, not a second late;
            - the large gestures budgeted over the song: the few largest go to the moments
              ranked highest by rise and by surprise, and a fake drop gets none;
            - each build prepared from its tension cues, and the ending planned as the
              track ends (a fade, a last chord, a cold stop);
            - the live director reconciled with it: where what is heard disagrees with
              the map, the map's times are nudged or the plan is dropped, and the log says
              which.
            Tested on generated songs: a planned entrance changes the lead within a frame
            of its beat; the largest gesture lands on the highest-ranked moment; a fake
            drop fires nothing; the same seed gives the same score. `FlockTrackTests` over
            the corpus: the score beside the marks.
      - **Understanding rounds.** After 99v0e, and beside the quality rounds: critics read
        the sheets and the owner's marks, a second agent tries to refute each finding, the
        top few are fixed, and the sheets are drawn again. A fix lands only if the marks'
        hit rate rises on the tracks it touches and falls on none. Stop when two rounds
        running find nothing above minor.
- [ ] **99v. Deep song structure, musical cues and acid/synth/drop directing** (ADR 0261).
      - **Recognize repeats (A/B/A/C) and chorus recall**: expose `SongSection.returnOf` from
        `Analysis`, strengthen section-similarity matching for verse/chorus structure (like
        Coolio's "Gangsta's Paradise"), and recall earlier looks on returns with subtle
        progression.
      - **Song-wide arc, section behaviors and richer `prepare`**: hold back particle share,
        orb count, color range and formations early and open them toward `topSection`; give
        each section kind distinct behavior (intro seed/condense, build rising order/trails/
        excitement, pre-drop rest condensation/slowdown as on Caspa's "Louder" amen-break
        rests, drop snap/ripples/split, breakdown haze, outro wave fade); use `prepare` to
        blend order and next formation into the boundary.
      - **Pre-planned high-intensity showcase**: identify peak-intensity stretches in `SongMap`
        ahead of time and unlock rare high-energy sequences (beat-synced comet-explosion runs,
        chain lightning, nova bursts).
      - **Hi-hats and periodic accents**: detect high-frequency percussive hits and repeating
        4/8/16-beat accents in `LiveAnalyzer` / `BeatClock` for subtle-to-pronounced director
        reactions.
      - **Acid synth, 4/4 kick surge and recurring motifs**: track resonant filter sweeps (peak
        frequency, sharpness, modulation rate) for morphing acid basslines (Syntheme's "Easy")
        and surge movement/aggression when a 4/4 kick enters over an acid riff (Syntheme's
        "Blue"); track persistent repeating narrowband synth motifs (peakgabber's "Untitled12"
        ~4-beat change, Dream 2 Science's "Breathe Deep" lead synth) to drive an organic mass
        or orb following frequency and resonance.
      - **Melody as a spatial path**: map the active melody pitch to a 3D moving target chased
        by a subset of particles to trace a visible line through the flock.
      - **A riff that changes every few beats drives a few values all the time.** The owner,
        on 2026-12-09, of Manuel Göttsching's "... Und Mittelspiel"
        (`/Volumes/music/library/Manuel Göttsching/E2–E4/03 ... Und Mittelspiel.flac`): "a
        very repetitive synthesizer that changes every 4 beats ... the pitch of that high
        frequency synthesizer is the driving force and the most interesting element of the
        song". When the `SynthMotifTracker`'s motif is confident, the motif's pitch and its
        changes on its cycle (measured in beats from the beat clock) drive a small set of
        values continuously, eased to the beat. For example: the formation's twist or the
        axis's tilt follows the pitch, a step to a new note nudges the orbs' arrangement, and
        the hue moves with the pitch class. Listening for changes in pitch and tone, not only
        in loudness, is how this track's sections are told apart, so a change in the motif's
        register or timbre also counts as a cue for the director. Tested with `FlockTrackTests`
        on that track: report how often the motif is confident, its detected cycle in beats
        (expected 4), and the range those values move over; they should step at the riff's
        changes and not drift at random.
      - **Amended 2026-12-10 (rules 12 to 15).** The riff, the acid sweep and `MelodyPath` are
        drivers of 99u2's `LeadVoice`, not new sums: each reports a confidence, moves a channel
        only while it leads it, and the values it leads stop wandering. The riff's hue and
        `MelodyPath`'s target read `PitchMap`. The song's arc opens up inside the track's
        cast, and a return brings back a look from the cast. Add to the Göttsching test: while
        the motif leads, the values it drives follow it past rule 13's bound.
- [ ] **99v2. Camera choreography across the song** (ADR 0268). The owner, on 2026-12-09: "the
      fast cutting camera in techno songs that hits every N beats is really cool ... there's so
      much that can be done with how camera cuts are sequenced and i want this to be a big
      factor in how the orchestrator works. big song-level orchestration of camera cutting has
      a big impact"; and of ambient music, a move "over about 1-2 seconds ... feels too abrupt.
      camera position should move over longer periods of time, like 5, 10, 30 second
      transition".
      - **Moves as a vocabulary.** `CameraCuts` grows from two jump patterns and one tween into
        a small set of moves, each beat-locked:
        - an instant jump;
        - a smooth beat-locked rotation (the same every-N-beats rhythm as the jumps, but each
          move eased over most of the N beats);
        - a stutter zoom (2 to 4 quick zoom steps on 16th or 8th notes), then back to where it
          started by a jump or an ease;
        - a push or pull;
        - a long drift.
        A **sequence** strings moves together by a pattern. Examples:
        - jumps every 4 beats for 16 bars, then smooth rotations creep in until they replace
          the jumps;
        - jump, ease, jump, ease;
        - a stutter, then a snap back;
        - a quick burst of 4 to 8 jumps as a fill.
        Patterns are data (a list of steps with move kind, beat length and size), not code per
        pattern, so new ones are a table entry.
      - **Chosen by the song, not by the bar.** A `CameraPlan`, beside `SongPlan`, lays out the
        song's camera from the map: which sequence each section gets, by its kind, intensity
        and hardness, how it evolves over the song (sparse early, denser toward the top
        section, a different family after the peak), and where the fills go: at a breakdown,
        at a change of rhythm after a long stretch without one, before a drop, at a section
        that returns. Without a map it chooses live, by the same rules, from the section
        finder. The ADR says how much of the variety is seeded and how much follows the music.
      - **Hard, medium and calm.**
        - Hard music gets the full vocabulary.
        - Medium music gets smooth rotations on the beat and rare jumps at section changes.
        - Calm music never jumps. Its moves take 5 to 30 s or more, the length drawn per move
          from the track's character and moved by the director, and the 0.35 to 0.75 s tween
          is kept only for hard music.
        - Every rule of the cadence holds: nothing on a burst, comet or planned event, and
          nothing within `afterBurstBeats` of one, unless the move is part of the drop's own
          sequence.
      - **Trails.** A jump clears the trails as today. An ease doesn't, and a stutter zoom keeps
        them so the zoom smears.
      - Tested: sequences land on the beat; a calm track's moves are all over 5 s; the plan for
        a mapped hard track has fills at its breakdowns; the same seed gives the same plan.
        Run `FlockTrackTests` on Caspa's "Louder" (path in ADR 0255) and "Breathe", and report
        the count of each move kind per section and the calm moves' length distribution.
      - **Amended 2026-12-10 (rule 16).** While a shape shows, a jump or a rotation lands on
        one of that shape's views that read (99u's Legibility), not anywhere on the sphere, and
        a sequence leaves the shape its time on shape: no fill inside a showing's first 8
        beats. The camera family comes from the track's cast. Add to the test: the share of a
        shape's showings whose every jump landed on a listed view.
- [ ] **99w. Stereo audio tap, stereo visuals and live vocal modeling** (ADR 0262).
      - **Part 1 — Stereo live tap and analysis**: add an optional stereo path to `PlayedAudio`,
        `LiveTap` (control thread only; the C IO proc stays untouched), `LiveAnalysis` and
        `LiveAnalyzer` computing per-group pan, stereo width and L/R onset bias; add a live
        `VocalDetector` using 300 Hz–4 kHz center vs. side dominance, 5–7 Hz vibrato and
        4–8 Hz syllable modulation. Measure separation accuracy on generated vocal/instrument
        stand-ins before wiring visuals.
      - **Part 2 — Stereo and vocal visuals**: width sets flock spread, L/R onsets fire on
        their side and orbs follow pan; when voice confidence is high, gather a voice figure
        onto a dedicated orb (dispersing in gaps), map vocal pitch to height/spread, syllables
        to soft swells, vibrato to shimmer and steer melody color from the voice. (`SoundAnalysis`
        ahead-of-time classification is deferred unless live false positives prove too high and
        the owner approves adding the framework.)
      - **Amended 2026-12-10 (rules 12 to 14).** The voice and the stereo pan are drivers of
        99u2's `LeadVoice`. While the voice is confident it leads the hue and the place in the
        frame, and the melody, the piano and the key let go of them. Its pitch reads
        `PitchMap`, so "vocal pitch to height" becomes the one place a pitch has. Pan moves the
        orbs only while no pitched driver leads the place in the frame.
- [ ] **99x. Interactive cursor orb and live performance mode** (ADR 0263).
      - **Pointer as interactive orb**: map cursor/trackpad position to a 3D orb that pushes or
        pulls the flock; clicking fires a comet along the cursor ray.
      - **Live performance keys and `?` overlay**: extend `VisualizerView` shortcuts with hold/
        freeze look, tap tempo, burst, comet, next look and accent triggers, plus `?` toggling
        a simple translucent key-reference overlay over the visualizer.
      - **Character-scaled interactions**: scale pointer force, click comets and key triggers
        to the current track's character and intensity (subtle on ambient, explosive on hard
        techno).
- [ ] **99y. Output: clip recording, multi-display spanning and AirPlay** (ADR 0264). The owner
      agreed on 2026-12-09 to AVFoundation and AVKit, system frameworks, for these.
      - **Clip recording**: record the live visualizer to video (`AVFoundation` `AVAssetWriter`
        from Metal frames) with a menu/key toggle and bounded frame-time overhead. The offline
        harness's video files moved to 99t5 on 2026-12-10; the live recording reuses its writer.
      - **Second display and multi-display spanning**: send the visualizer full-screen to a
        selected external display while the library stays on the laptop, or span coherently
        across all connected displays using their screen layout.
      - **AirPlay output**: support routing/streaming the visualizer to AirPlay displays
        (record the macOS 12+ display-routing/AirPlay mechanism and trade-offs in ADR 0264).
### 13. Release readiness

- [ ] Developer ID signing, hardened runtime and notarization in `scripts/bundle release`.
      Secrets come from 1Password at that point, so this phase adds the secrets setup it removed.
- [ ] First-run flow: choose watched folders and the output device.
- [ ] Accessibility pass: VoiceOver labels on the table, transport and palette.
- [ ] An app icon and an About window.
- [ ] Remove the **Pre-release** boundary from AGENTS.md if this is the first public release, and
      decide how stored data will be migrated from then on.
- [ ] **Hardware checkpoint (owner):** a clean install on the 2015 MacBook Pro and the DAC Mac
      from a notarized build.

## Later

Not phases yet. Each becomes one when the owner asks.

- **The matcher's memory** (phase 73, E3 and E4): after Analyze of 1,741 albums whose masters
  have 20 to 100 releases, 290 to 330 MB stays held, because each candidate keeps its whole
  scored tracklist, artists and credits, and each is decoded whole when scoring needs only
  the tracks. Keep only what the review reads; the matcher row measures it.
- **A control thread that sleeps until it's due** (phase 73, A1): while playing it wakes every
  10 ms, about 0.28% of a core; waking for the next segment boundary, half-empty ring or drain
  deadline instead needs an ADR beside 0029.

- **Mini player:** a small window with art, transport and seek.
- **Library folder:** files dropped on the window are copied into it
  ([ADR 0124](decisions/0124-drop-files-and-the-library-folder.md)), and phase 60 keeps it
  organized when tags change ([ADR 0164](decisions/0164-keep-files-organized.md)). Move and
  Consolidate Library move and rename music files from outside it, which AGENTS.md doesn't
  allow, so they need an ADR and the owner's go-ahead first.
- **LLM review of incomplete matches:** after phase 51, a model reads an Incomplete album's
  files and its candidates and proposes a release and a mapping, which lands in Likely for the
  user to review. Needs the model, its key and what is sent decided first.
- **Live visualizer (TBD):** a spectrum of what's playing, asked for on 2026-11-05 with phase 45
  and put off. The decoder thread would copy what it decodes into a second ring buffer
  (`Sources/Primitives/RingBuffer`) before the device's ring, so the IO proc and the
  bit-perfect path don't change, and do nothing while no view shows it. The view draws bars
  or a line on a log frequency axis, or a scrolling spectrogram, at the display's rate at most,
  from the track's own samples before any conversion for the device; DoP isn't shown. Bench
  rows for CPU while 24/192 FLAC plays with the view shown and hidden, and an old Mac
  checkpoint.
- **Waveform seek bar:** the analysis pass of phase 45 could also store a waveform per track
  for the seek bar.
- **Compressed sync logs:** asked in phase 44 and answered, not built. The sync design
  (ADR 0038) depends on each log being plain appended lines: a push appends the outbox's tail
  and checks that the file is a byte prefix of the outbox, a push that died mid-line continues
  from the file's size, and a reader resumes at a byte offset after the last whole line.
  Compressed, each push would append a gzip member (concatenated members are a valid gzip
  file); the writer would keep the member boundaries to check its prefix, readers would keep
  compressed offsets at member boundaries and drop a torn last member, and both would need a
  decompressor with caps against a compression bomb. About the size of phase 23's log code
  again, in the code that decides what counts twice. JSON lines compress about 8 to 10 times; a
  million plays are about 110 MB plain, so about 12 MB. Worth it when a log passes a few
  hundred MB; not before.
