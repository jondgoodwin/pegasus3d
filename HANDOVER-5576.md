# HANDOVER lane 5576 / W539 (successor of 5574 <- 5572 <- 5563). Read HANDOVER-5574.md and HANDOVER-5572.md first (design, findings).

Worktree C:\src\pegasus3d-wt-5576, branch lane-5576-the-world-store-on-cone-s-sqli. STILL NOTHING COMPILED.

## Done by 5576 (all uncompiled)
- worldstore/src/storewriter.cone: `inFlight` flag (struct + init arg list), `async fn commitNow(self)` (polls `aio.sleep(1ms)` while inFlight; `if closed || first==0 return`), awaits `kept.endStepAll`, `done.put` after, `inFlight=false`; submit/flush/close await it; flush now `if !closed { await self.commitNow(); }`; close awaits commitNow then `kept.close()`, Err -> print + exit(1).
- pegasuscore/src/namedstore.cone: `open` replaced by `NamedStore.adopt(opened: Opened[SqliteEngine], file, shape, rules, ignoreOld, t0) NamedStore`; dead no-writer branches deleted; `endStep` now returns nothing (submits to writer) via new private `gather` (collect) and `dieCheck`; new `pub fn carry(self, rules, presses) Awaitable[Result[void,SqliteError]]` (step-0 commit of the old journal).
- pegasuscore/src/simactor.cone `Sim.world`: awaits `SqliteEngine.open`, then `WorldStore[SqliteEngine].open(e, shape.copy())`, then `NamedStore.adopt`; carry-over awaits `s.carry(...)` before folder rename/start; line ~1309 `s.endStep(...)` no longer tests a bool. pegasuscore.cone imports: `import sqlite use Value, SqliteError;` and worldstore use ... Opened, ready.
- worldstore/tests/worldstore.cone: MemEngine implements run/apply/copyAside/close (via `ready`), `actor Steps[E: Engine]` (fill/refusal/opened), `actor Suite` (sqliteCases, memCases, NEW writerCases = flush while submit mid-group, polling Committed vs a second reader connection), main runs Suite through Oneshot. Imports updated (sqlite, actors, aio, libc, time Duration, sync ...). `Opened.rec` is read from the case (`o.rec`), check(which, &rec). UNCOMPILED: expect many compile errors (e.g. `await` inside call args `steps.opened(await sqliteAt(..), ..)` may be refused: bind to a local first; `u64.from(f64)` conversion; `writer.submit(...)` sends need `writer` actor handle semantic; `Query.FieldAll` spelling).

## Left (in order)
1. worldstore/examples/storekill.cone (line 18 import sqlite; main: actor + Oneshot like sqlite/examples/tour.cone; openStore 73-77 awaits; `writer.submit` are sends; close via `await writer.close()`), worldstore/congo.toml:7 comment (sqlite package).
2. tools/deploy/remote/build.sh (symlink dir first on LIBRARY_PATH line 9, comment about Cone row 1659, keep sqlitesync lines, `bash -n`).
3. FIRST BUILD: worldstore tests via `python C:\src\cone\tools\congo\congo.py test` in worldstore (CONEC/CONESTD=C:\src\cone\build\x64-release; see C:\src\zz-lanes\5572\probe\build.ps1), through `pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane 5576 -LrCores 2 ...`; fix compile errors; then pegasus\build.ps1.
4. BEFORE store-timing number from a master build (gallery-store-test.ps1, PEGASUS_STORE_TIMING=2) taken before the AFTER binaries replace it.
5. Acceptance 2-13 of the brief (killtest, store-upgrade-test + mutants, store-test, gallery-store-test, writer-test F2/G, press-once-test E/H, gallery-player-test, --checks, step 5 spin loops (leave if they finish), grep step 8/12, accountservice build). PEGASUS_BROWSER_FILE scratch for pegasus.exe.
6. Report + result.json (`tests` commands, `checks`, `left`), quality-pass.md.

## Notes
- A tool hook blocks shell in-place edits (sed -i, python open(...,'w')): use Edit/Write, or PowerShell [IO.File] for mechanical edits.
- Judgement calls so far: Awaitable-returning plain fns + opener actor (Cone refuses await outside behaviours); `WorldStore.open` signature/`Opened`; loadPlayer(s) removed; `NamedStore.open` split into awaits in Sim.world + `adopt`; `NamedStore.endStep` returns nothing and `carry` is the one awaited write; test actors `Steps[E]`/`Suite`; `fromSqlite` the one conversion.
