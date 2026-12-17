# W326 handover (lane 4736)
Branch w326-callers-uni, worktree C:\src\pegasus3d-wt-w326b. Commit 8a9a561 = part A + tools. Cone branch checked: 7c5f1e922 (cone-wt-w326probe). Cone master C:\src\cone at 8a90f3041.

## Done
- Part A: trial patch applied (git apply zz-w326\trial-pegasus.patch); gen_vocab.py writes &uni (--check passes). Hand fixes:
  - pegasus: xrpanel `drawPanel` is now a free fn; xrpanel test uses a `fitted` let; playeractor lets (standingNow, done, c2 re-borrow after crossingBegins, `reports.viewUni()[i]`);
    renderactor: `dropMaterialFrom` free fn (materials, gfx, released); `scBgra` + re-borrowed swapchain for present; the off-screen colour texture is taken out of g with `<->` around drawWorld (3 sites).
  - pegasusserver: `instances.viewUni()[newest]`, `instances.uniItems()`.
  - Kept simactor `failPrepared` clone (`let why = net.refusedWhy.clone()`): failure path, borrow of a self field while lending self; nothing simpler.
- All six packages check clean on Cone's branch (logs a-m1-*, a2-m1-* in C:\src\zz-w326). On master: a-master (first five) and a3-master (pegasus) - but BEFORE the last small edits (pegasusserver uniItems/viewUni, playeractor reports.viewUni): RE-CHECK pegasusserver and pegasus on master once at the end.
- tools: interpbench and nativecheck converted by conv-uni, then SimHandles callbacks and `&mut hs.data[..]` borrows put back to &mut (handle tables). meshprobe and meshhash need nothing. nativecheck has a PRE-EXISTING Error 1011 FIXED_FUEL on origin/master (`import partbuild use *`); with a temporary `but FIXED_FUEL` it checks clean on both Cone trees (t4-master, t4-m1); that edit is not committed.

## Left
1. Part A release builds: `pegasus\build.ps1`, then `pegasusserver\build.ps1`, through loaded-run -LrBuild -LrLane N, started with the harness run_in_background as the plain command (NOT in a `( ... ) &` subshell, and no `| tail`: loaded-run then refuses "nested"). Then pegasus.exe --checks, pegasusserver.exe --checks (set PEGASUS_BROWSER_FILE to a scratch file first), `python -I pegasus\tools\conformance.py`. I started the pegasus build and stopped it (no result). sqlite lib is built (sqlite\c\out).
2. Part B: `python -I C:\src\zz-w326\conv-uni.py <worktree> browser`, then guidebrowser (counts 2857 and 2102). Fix by the brief's table (first refusals: zz-w326\final-browser.log 112x1013, 40x1034, 57x1168; final-guidebrowser.log 34x1013, 95x1034, 7x1056, 21x1168). Check with C:\src\zz-lane4736\chk.ps1 (`-snap <cone tree> -tree <worktree> -tag <t> -pkgs browser`; it is check-tree.ps1 with log names that allow `tools/x`). Release build and browser.exe --checks; guidebrowser congo check only. Handle tables stay &mut: if a `&uni hs.data[..]` gets Error 1034 put it back to `&mut`.
3. Cast check (not yet run): `git diff origin/master HEAD -- '*.cone' | grep -E '^\+' | grep -cE 'as [*][^;]* as &'` must be 0. Then the report at MyDrive\Incubator\3D Web\Sessions\lane-w326-callers-to-uni-report-2026-12-16.md (counts before/after by package via conv-uni --count, log of what stayed &mut, both Cone heads, checks, Part A started about 19:40 EST 16 Dec).

## Learned
- Edit/Write tools only: a shell command containing "sed -i" or a python write-open is blocked by a hook.
- Don't run bare `python -` with an empty heredoc (it opens a REPL error).
