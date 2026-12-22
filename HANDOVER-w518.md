# W518 HANDOVER (lane 5345 -> next). Supersedes 5344's note (its "Done" and judgement calls still stand; see "Judgement calls" below).
Brief: C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-pegasus-solid-parts-2026-12-21.md. Design: C:\src\zz-lane-checkpoints\row-W518-design.md.
Worktree C:\src\pegasus3d-wt-5345, branch lane-5345-solid-parts-stand-in-the-world. Scratch C:\src\zz-lanes\5345 (runchecks.ps1, logs). sqlite/c/out/sqlite3.lib copied in (untracked).
A hook blocks in-place file rewrites by script (the sed in-place flag, python writes), even as words in a heredoc: use Edit/Write only. Run loaded-run through the PowerShell tool, not bash (bash eats the backslashes).
Build: pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane 5345 -LrCores 2 pwsh -NoProfile -File pegasus/build.ps1   (~3 min; pegasusserver/build.ps1 likewise)
--checks: same wrapper with pwsh -NoProfile -File C:\src\zz-lanes\5345\runchecks.ps1 [-Mutant solid-coarsest -Log <path>]. Set $env:PEGASUS_BROWSER_FILE to a scratch file before any pegasus run.

## Done and shown (logs in C:\src\zz-lanes\5345)
- All 34 `check: solid` lines ok, --checks exit 0 (checks.log); mutant solid-coarsest FAILS "the walker goes through the doorway" (mutant.log, exit 1). Fixed: checkAgree uses unturned parts; the real-porch patch is found by findSite (spread 0.1..1 m, whole island) -> spread 0.199 m.
- pegasusserver builds; `pegasusserver --checks` exit 0 (server-checks.log; 34 solid lines; I started that one directly, not through loaded-run: say so).
- door-test, chess-test, gallery-test all pass (door-test.log, chess-test.log, gallery-test.log). net-test loop (first.ddd, net-loop-head.log) ok; net-test fly (net-fly.log) ok, 0 mismatches 0 corrections.
- net-test.ps1 new scenario `solid -Tag box|sphere|cylinder|mesh|free` (acceptance 5): the island's land + beach arrival + one blocker 1.5 m ahead; client A walks into it; server feet == client feet to 3 decimals, 0 mismatches, 0 corrections in all four (net-solid-*.log). A hull has no world form: covered by checkAgree only.
- FINDING to report: a world with no island land (room.ddd, any world without `islandLand()`) has phys.solid == false, so the walker uses the point rule and NO part stops anyone (job 2's rule: no land, it walks its plane). The brief says job 2's rule stands; report for design chat (a world with no land: what does the visitor stand on?). My first net-test world had no land and the walker passed through.

## Committed but NOT compiled: measuring instruments
Physics (walker.cone) got fields buildNs, triangles, walkNs, walkMaxNs, walkSteps, noteWalk(), summary(); Sim.makeBody times addPart; Sim.moveServer times applyAll (noteWalk); `phys.summary()` is printed after "sim: N steps" at the two end-of-run lines in simactor.cone => "sim: solid parts: B bodies, S shapes, T triangles, made in X ms; N steps of the clients' bodies, average A ms, longest L ms". Build, fix compile errors (Instant.now().nanos() is i64; printF takes f32; `each b in &partBodies` / b.isNone()). The `self` of summary is `&`; phys in Sim is a field.

## Still to do
1. Build; --checks still exit 0 (nothing on the wire changed, netcheck pins sizes).
2. Master baseline: worktree C:\src\pegasus3d-wt-5345m (detached origin/master f109befa, sqlite lib copied) exists; build pegasus + pegasusserver there (I killed my background build; nothing builds now). It has no summary line: for "before" read net-test's `check prediction` line (mismatches/corrections) on Pamela; for memory use the server's peak working set (Get-Process in a script), head vs master.
3. Pamela: `pwsh -NoProfile -File pegasus/tools/net-test.ps1 loop worlds\pamela.ddd -Tag pamela` (PEGASUS_BROWSER_FILE set), on head and on master (net-test uses its own tree's exes, so run the script from the master worktree for master). Targets: build <1 s (summary "made in"), <100 MB (peak working-set difference of the server, head vs master), step with 8 walkers <1 ms (needs 8 clients: write a scenario/script: server + 8 clients; summary's average is per Sim step over all clients). If a target is missed: report the top 10 parts by triangle count, where the time goes (BVH vs shape count vs bodies); do NOT add stand-ins. Give the CPU load beside each number.
4. PEGASUS_PAD_AT / DOOR_AT / FLY_AT: DOOR_AT = door-test (pass), FLY_AT = net-test fly (pass); PAD_AT has no script: run pegasus.exe --world worlds\cardshub.ddd --steps 900 --no-audio with PEGASUS_PAD_AT=60 (headless; dot-source pegasus\tools\testenv.ps1; Start-Process -NoNewWindow) and read the log; cardshub has no land, so the point rule applies (expected pass).
5. Docs: pegasus/doc/actors/sim.md, loader.md (:189 "two kinds of code": the server decides, a client predicts and is corrected), design/isolation.md :35 ("none: checked" if it still holds); the doc comment above worldimage distinctKeys says "coarsest only": update. Leave understand.cone's "'solid' is not built yet" message alone, report it.
6. quality-pass.md, result.json (outcome report; branch, head, worktree, report path, tests [{cmd, cores}], checks rows [{check,on,command,log,result}], left [] or what is left), final report with judgement calls. merge-checks: "left to the merge". At the end remove worktree 5345m (`git worktree remove --force C:\src\pegasus3d-wt-5345m`).
   tests for result.json: pegasus\build.ps1 (2), pegasus\tools\door-test.ps1, chess-test.ps1, gallery-test.ps1 (2 each), `pwsh -NoProfile -File pegasus\tools\net-test.ps1 solid -Tag box` (and sphere, cylinder, mesh) (2).

## Judgement calls so far (report)
- Solidity.Other (old-form `solid(self,...)`) -> SOLID_OWN; SOLID_HULL exists for the check only (World designer's call).
- A stand-in with non-number args, or not box/sphere/cylinder, falls back to OWN.
- Scale read from the placement matrix (column length, signed by determinant), rounded to 1e-5; a uniform negative scale mirrors y too.
- Checks run on a level slab (the island's heights are never flat to 0.02 m); only the real-porch case uses the baked island (a 24 m patch, spread 0.199 m, tolerance 0.06).
- Suggestion: solidness is not in `definitionSum`, so a client whose copy differs in `solid:` is not refused at join.
- correctEarly: a body already made for an early-declared part keeps its old placement/shape (rare; whole run only).
- No-land worlds: parts do not stop anyone (see finding).
- Measuring line added to Sim's end-of-run output (new public names: Physics.summary, noteWalk, buildNs, triangles, walkNs, walkMaxNs, walkSteps).
