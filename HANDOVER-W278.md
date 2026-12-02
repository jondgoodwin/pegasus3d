# HANDOVER W278 (lane stopped on the context warning; nothing pushed or merged)

Worktree `C:\src\pegasus3d-wt-w278`, branch `w278-server-journal` (pegasus3d master b566baa + `w268-world-journal` merged, commit 0bf519d).

## Step 1 done
Merge builds; `pegasusserver\build.ps1` OK (5 min, BelowNormal); `pegasus-server --checks` exit 0 (43 s, log `C:\src\zz-w278-checks0.log`). (That first build may have compiled some of the step 2 edits to simslots.cone; they were consistent.)

## Step 2 written, NOT yet compiling (uncommitted edits in the worktree)
- `pegasuscore\src\simslots.cone`: `SlotAt`, `SlotAts`, `Slots.landed`, `startGlide` records the glide's target, `takeLanded()`, `glidingSlot(slot)`.
- `pegasuscore\src\simrules.cone`: `SimRules.fieldCount/setField/pfieldCount/pfieldWord/setPfieldWord` (reads `h.hs.payload(RULE_PFIELDS)`; if `hs` is private to RuleHost the compiler will say so, then add `RuleHost` accessors).
- `pegasuscore\src\serverstore.cone` (new): `ServerStore` (open = recover into SimRules before admitting anyone; `endStep` = committed records per step flushed once, checkpoint records every 60 steps, snapshot every `--journal-snapshot-every` commits, env `PEGASUS_JOURNAL_DIE` = die after writing a snapshot before rotate). Mutant `journal-skip-recover`.
- `pegasuscore\src\pegasuscore.cone`: `import worldjournal use Journal, Recovered, Record;`
- `pegasuscore\src\netplay.cone`: `NetStart.journal`, `NetStart.journalEvery` (whole() updated).
- `pegasuscore\src\simactor.cone`: Sim field `store: Option[ServerStore]`; open after `SimRules.makeFor` for a server; `store.endStep` just before `sendSnapshots`.
- `pegasusserver\src\pegasusserver.cone`: flags `--journal DIR`, `--journal-snapshot-every N`; only instance 0 keeps the journal.
- `pegasus\tools\journal-test.ps1` (new): scenarios A-E (see its header), `-Mutant journal-skip-recover`. Not run yet. It needs `pegasus\build\release\pegasus.exe` built from this worktree (`pegasus\build.ps1`, long) or a copy of a master build (the client is unchanged on the wire).

## The first build failed: 12 duplicate global names (Error 1011)
My free functions in serverstore.cone clash with netplay.cone/meshcache.cone/meshcachecheck.cone: `putU32 putU64 getU32 getU64 sameVec` (and probably `putVec getVec`; check the log `C:\src\zz-w278-build1.log`). FIX: rename all of them in serverstore.cone with a prefix, e.g. `sjPutU32`, `sjGetU64`, `sjSameVec` (Edit tool; sed -i is blocked).

## Next, in order
1. Rename, rebuild the server, fix other compile errors (likely candidates: `f64.bits()` / `f64.fromBits` on f32 conversions `f64.from(f32)`, `libc.exit`, one-line `match` with two `case`s, `each ... in &rec.records` giving `&Record`, `Instant` print of `u64.from(i64)`, `st.fields.set`). `print <- "..", a, b` style on a String (`said <- ...`) is copied from simactor and may need `line <-`.
2. `pegasus-server --checks` exit 0; commit step 2.
3. Build pegasus.exe (`pegasus\build.ps1`), run `pegasus.exe --checks` (exit 0), run `pegasus\tools\journal-test.ps1` and with `-Mutant journal-skip-recover` (must FAIL), run `chess-test.ps1`, `gallery-test.ps1`, `net-test.ps1` (old path unchanged).
4. Step 3 (gallery score as the second kind): already covered in code by the checkpoint tier (place fields' words = birds' shot counts, at most 1 s old; step-function offsets). Needs a gallery test (gallery-test.ps1 as a template: shoot birds, kill, restart, scoreboard digits) and an honest report that the gallery's score is checkpointed (1 s), not committed, because ConeScript cannot yet say which tier a field is in (D4).
5. Step 4: the rejoin path is the existing join (recovered state is in `rules` before `declareParts`, so the first snapshot to a joiner carries the pieces); journal-test shows it.
6. Report to `C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\lane-w278-server-journal-report-2026-12-02.md` (commands, recovery time from the server's "journal DIR: recovered ... in N us" line, journal size, stand-ins, new pub names: `ServerStore` (`open`, `endStep`, `recoveredSteps`, `recoveredUs`), `SlotAt`, `SlotAts`, `Slots.takeLanded`, `Slots.glidingSlot`, `SimRules.fieldCount/setField/pfieldCount/pfieldWord/setPfieldWord`, `NetStart.journal/journalEvery`; flags `--journal`, `--journal-snapshot-every`; env `PEGASUS_JOURNAL_DIE`; mutant `journal-skip-recover`; left: positions and loose physics, other worlds, Linux folder fsync, the torn-record mutant is w268's crc mutant not a server one, async flush off the Sim thread, snapshot on a copy). Then set row W278's Status in `C:\Users\jondg\MyDrive\Incubator\3D Web\lane-queue.md` to start `review — `.

## Judgement calls
- A "move" in the chess world is two commits (pick: `held` field; place: `held` None plus the glide's landing offset). A glide is committed at the step it starts (its target), so the piece lands even if the server dies mid-glide.
- No turn field exists in chess.state.ddd, so "whose turn" is not recorded (the world has none).
- A server asked for a journal that cannot open it exits 1 rather than serve without one.
