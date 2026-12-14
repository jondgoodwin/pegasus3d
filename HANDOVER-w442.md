# HANDOVER w442 (lane 442), written at ~122k context

Worktree C:\src\pegasus3d-wt-w442, branch w442-clock-remainder-errors. Brief: Sessions\brief-w442-clock-remainder-visible-errors-2026-12-13.md.
Run every build/exe through (PowerShell tool, NOT the Bash tool: bash nests and loaded-run refuses):
  pwsh -NoProfile -File C:\src\zz-cone-module-tools\loaded-run.ps1 -LrBuild -LrLane 442 <command>
with $env:PEGASUS_TEST_WINDOW='away'. Checkpoint also in C:\src\zz-lane-checkpoints\lane-442.md.

## Done (committed)
1. `%` on numbers (conescript, pegasus3d's own, not Cone): conescript/src/understand.cone (the '%' case in stepExpr Binary),
   steplower.cone (emits a - b*trunc(a/b) from existing ops; no new opcode), expand.cone (written-number fold now truncates:
   dividend's sign), steps.cone comment; tests added to conescript/tests/loops.cone (9 checks, interpreter and native).
   Proof: before-log C:\src\zz-lane-checkpoints\w442-cs-before.log (loops fails, "this operator does not take"), after
   w442-cs-after.log (17 tests passed, check_leaves ok). Run: pwsh conescript\test.ps1.
2. Clock: pegasus/src/renderactor.cone: `draw` sets some.renderer.time = real seconds since firstDrawnNs when not a shot;
   `shoot(file, shotStep)` sets time = shotStep / STEP_HZ (60) from `--shot-after` (called with shotAfter at the one call site).
3. Toast: RenderSink.worldProblems(text) (pegasuscore.cone; implemented in renderactor.cone Render, zonerender.cone forwards,
   pegasusserver.cone no-op), loaderactor.cone imageOf builds "This world has N problem(s); M part(s) left out\nfile:line:col: msg"
   (only when !simOnly and there are problems or dropped parts), overlay.cone toastWorld (15 s, WORLD_TOAST_NS in desksheet.cone),
   desksheet.cone paintNoteToast now draws two lines when the text has '\n', each cut with fitText.
   pegasus/build.ps1 build OK (log w442-build1.log). sqlite3.lib copied into sqlite\c\out (untracked build prerequisite).

## Shots made (C:\src\zz-w442\, script shots.ps1 there; run it in the PowerShell tool through loaded-run)
sea-a100.png, sea-a400.png, sea-a100-again.png (island.ddd), broken.png (halfbroken.ddd, exit 1 is the left-out-fails rule of a
driven run, picture written), clean.png (lamp.ddd). sha256 prefixes: sea-a100 67da4b3c, sea-a100-again 9a941fc6, sea-a400 46f6a7c3.

## Problem found, next steps
- **sea-a100 and sea-a100-again DIFFER** (same step twice must give same picture). Find why: view both (Read the png, small),
  compare logs (*.png.log); is it the time (the shot may run at a step other than shotAfter; time is from shotAfter so should be
  fixed), or other nondeterminism that the island already had (try the same on master's exe C:\src\pegasus3d\pegasus\build\release
  \pegasus.exe if it exists, or a non-island world like lamp.ddd twice for a baseline)? If the island's own picture is not
  reproducible for other reasons, say so, and use a smaller test (a world whose picture only depends on time) or compare
  pixel-diff counts. Also check a100 vs a400 differ (sea moving) and that the island's sea actually reads viewport.z.
- View broken.png: toast must show two lines; clean.png: no toast. (Shots happen at step > 30; toast lasts 15 s from the loader's word.)
- `%` check in a world: W440's scene (branch w440-pamela-trial, worktree C:\src\pegasus3d-wt-w440, pegasus\worlds\pamela-trial.ddd)
  with q(k) swapped back to `%` should load with no dropped parts: copy to a test world, run --world with --steps, read the
  "parts dropped" line. Maybe add a small tracked test world instead.
- Run: pegasus.exe --checks; conformance, arrival-test, https-test, manifest-test, portal-server-test (find them in pegasus\ or
  tools\; see tools\merge-checks.ps1 for the exact commands); `pwsh -NoProfile -File tools\merge-checks.ps1` once at the end.
- Make `tests` list for result: e.g. `pwsh -NoProfile -File conescript\test.ps1`, `pwsh -NoProfile -File pegasus\build.ps1`,
  merge-checks command. Check git status for stray build outputs (conescript/build is probably ignored).
- Write Sessions\lane-w442-clock-remainder-errors-report-2026-12-13.md, commit, then write result file if the prompt names one.
- New public names: RenderSink.worldProblems, Render.worldProblems, OverlayArt.toastWorld, WORLD_TOAST_NS, Core `shoot(file, shotStep)`.
