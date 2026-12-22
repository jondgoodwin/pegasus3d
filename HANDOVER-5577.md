# HANDOVER lane 5577 / W539 (successor of 5576 <- 5574 <- 5572). Worktree C:\src\pegasus3d-wt-5577, branch lane-5577-the-world-store-on-cone-s-sqli.

EVERYTHING COMPILES NOW. Read HANDOVER-5572/5574/5576 for the design; this adds what changed.

## Done by 5577
- worldstore `congo test` PASSES (output `184 checks passed in 13 cases`; `worldstore/tests/worldstore.out` updated, it has CRLF line ends; the new case is `writerCases`: flush while submit mid-group). Log C:\src\zz-lanes\5577\ws6.log (run from wstest.ps1).
- pegasus.exe (release) builds in my worktree (C:\src\zz-lanes\5577\b5.log): pegasuscore/namedstore/simactor compile. pegasusserver release builds (ba.log). NOT built/run yet: accountservice, storekill release, any acceptance script.
- Fixes made at first compile: `ready[R]` is now an actor `Ready[R]` in engine.cone (a closure cannot move out its capture, Error 1166); `StoreWriter.commitNow` and test `*Cases` return `bool` (an `await` needs a reply, Error 1274: calls are `_ = await self.commitNow()`); `Opened.store` is `Option[WorldStore[E]]` with `takeStore(self: &uni)` (cannot move a field out of a struct); test-only `sqliteAt` moved into actor `Suite` (module-level `async fn` is refused, Error 1273); storekill is `actor Kill` (append/verify) + Oneshot main, imports `actors`; `StoreWriter(...)` takes 5 args (kept, done, floor, slowMs, timing).
- build.sh: symlink dir `$T/sqlite-link` first on LIBRARY_PATH + comment; `bash -n` clean. NOTE for the report: with `libsqlite3.so` first, accountservice/sqlitesync tests on the box will then link the system libsqlite3 dynamically rather than the static libsqlite3.a it built (the brief orders it first; say so).
- Greps (acc 8, 12): `import sqlite` only in pegasuscore (pegasus, pegasusserver), worldstore (src/tests/storekill); `import sqlitesync` only accounts/src, accounts/tests, sqlitesync/tests; accountservice imports `accounts` only; pegasusserver does not import accounts: no exe links both. (git grep done at 2fbd33c8.)

## Environment finds
- A fresh tree needs sqlitesync's `c\out\sqlite3.lib`: run `sqlitesync\build-lib.ps1` in each tree that builds sqlitesync users (master pegasus+server, accountservice). That is why `accountservice` and MASTER pegasus/pegasusserver failed to link in ba.log (LNK1181 sqlite3.lib), not a code fault.
- killtest wants `worldstore\build\release\examples\storekill\storekill.exe`: build it with `congo test --release --no-run` in worldstore (plain `congo build --release` does not build examples).
- Master worktree for the BEFORE store-timing: C:\src\pegasus3d-wt-5577-master (detached origin/master 54cb295f); remove it (`git -C C:\src\pegasus3d worktree remove`) at the end.
- Edit tool/pwsh for edits (a hook blocks python/shell file writes); files are CRLF, so a pwsh `.Replace` with `\n` multi-line strings misses; use the Edit tool for multi-line.
- Queue wait on loaded-run is 5-15 min per turn: batch. Waiting loops must stay under 4 min (tool timeout 240s moves them to background; that is harmless).

## NEXT (in order)
1. `pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane <N> -LrCores 2 pwsh -NoProfile -File C:\src\zz-lanes\5577\build3.ps1 > build3.log` (builds sqlite3.lib x2, worldstore release incl. storekill, accountservice (acc 13), MASTER pegasus + pegasusserver for the BEFORE).
2. BEFORE: run `pegasus\tools\gallery-store-test.ps1` in the MASTER worktree (set PEGASUS_BROWSER_FILE to a scratch file; it sets PEGASUS_STORE_TIMING=2 itself) and record the `store: N commits, mean .. us, p99 .. us, max ..` line(s); then the same in my tree (AFTER; needs pegasusserver release built there: yes, built).
3. Acceptance 2-8 of the brief (killtest.ps1 and -Late; store-upgrade-test + 2 mutants; store-test; gallery-store-test; writer-test + `PEGASUS_MUTANT=writer-skip-close` (G fails) and `sim-waits-for-commit` (F2 drops more); press-once-test (-LrCores 8) incl. E and H; gallery-player-test + `-Mutant player-drop-on-leave`; `pegasus.exe --checks --no-audio`, `pegasus-server.exe --checks`). Each with a timeout. Step 5 (spin loops simactor.cone ~1310): leave as is if F2/E/H finish; else make the Sim yield. Write the finding.
4. Report (judgement calls above; `fromSqlite` is the one SqliteError->AnyError conversion), result.json (`tests`, `checks`, `left`), quality-pass.md, remove master worktree.
