# W518 HANDOVER (lane 5344 -> next). Supersedes 5342's note (its "Done" list still stands: messages/worldimage/loader/walker.cone Physics.addPart/simactor Sim.makeBody all compile and are in this branch).
Brief: C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-pegasus-solid-parts-2026-12-21.md. Design: C:\src\zz-lane-checkpoints\row-W518-design.md.
Worktree C:\src\pegasus3d-wt-5344, branch lane-5344-solid-parts-stand-in-the-world. Scratch C:\src\zz-lanes\5344. (sqlite/c/out/sqlite3.lib copied in, untracked.)
A hook blocks in-place sed and python file writes (even those words in a heredoc): use Edit/Write only. Cone keywords to avoid as names: by, at, into; `near` and `checkSteps` clash with simrulescheck.cone (renamed within / checkStepHeight).
Build: `pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane 5344 -LrCores 2 pwsh -NoProfile -File pegasus/build.ps1` (~3 min).
`--checks`: same wrapper with `pwsh -NoProfile -File C:\src\zz-lanes\5344\runchecks.ps1 [-Mutant solid-coarsest -Log <path>]` -> checks.log (grep "check: solid").

## State
pegasuscore/src/solidcheck.cone is written, registered in checkShared (`checkSolidParts(mutantIs("solid-coarsest"))`), COMPILES, and runs on a level slab (Site.level) plus the real island (Site.onIsland, porch only). Last run (C:\src\zz-lanes\5344\checks.log): ALL solid checks ok (trunk, rocks, porch, routes, doorway, steps 0.39/0.41 for box and own mesh, kinds, shared shapes, turned / -1 scale / hull, two worlds agree to 0.000 m) EXCEPT two:
1. "each of the five stops it short of its middle" (checkAgree `stopped`: wa.feet.z < -4.9 on the head-on walk): find which kind passes (print per kind); maybe the sphere (y 0.8, radius 0.8, climbed over?) or the turned mesh/hull; fix the check's expectation or geometry (it may be a real finding: report it).
2. "a patch of the island's ground, not level": findSite(&land.island, 0.04, 0.2) finds none (needs lo > 1 over a 24 m patch). Loosen (smaller patch, spread 0.03..0.3, `lo > 0.7`) or print spreads found; the real porch (checkPorch real=true) has not run yet.
Then: run the mutant (runchecks.ps1 -Mutant solid-coarsest) -> must FAIL "the walker goes through the doorway" (checkDoorway coarsest branch); keep the log as evidence. The rest of `--checks` passed in the last run (exit 1 only from these two).

## Still to do (brief)
5. Acceptance 5: client and server agree in net-test (pegasus/tools/net-test.ps1): small test world with each kind walked into; report mismatches/corrections before (master) and after. (checkAgree covers two Physics built apart; a hull has no world form.)
6. Run door-test.ps1, chess-test.ps1, gallery-test.ps1, net-test.ps1, PEGASUS_PAD_AT / DOOR_AT / FLY_AT headless runs; say which now walk into parts they passed through. Also pegasusserver build and `--checks`, and conformance.py if relevant.
7. Measure on pegasus/worlds/pamela.ddd: physics build time (<1 s), memory (<100 MB), step 8 walkers (<1 ms). If missed: report top-10 parts by triangles, where time goes; do not add stand-ins. NB World.createBody calls shape.massProps() per body even for static.
8. Docs: pegasus/doc/actors/sim.md, loader.md (:189 "two kinds of code"), design/isolation.md :35; the doc comment above worldimage distinctKeys says coarsest only: update. Leave understand.cone's "'solid' is not built yet" message alone, report it.
9. quality-pass.md, result.json (outcome report; tests with cores; checks rows; left []), final report with judgement calls.

## Judgement calls so far (report)
- Solidity.Other (old-form `solid(self,...)`) -> SOLID_OWN; SOLID_HULL exists for the check only (World designer's call).
- A stand-in with non-number args, or not box/sphere/cylinder, falls back to OWN.
- Scale read from the placement matrix (column length, signed by determinant), rounded to 1e-5; a uniform negative scale mirrors y too (checkTurned stands the part 3 m up).
- Checks run on a level slab (the island's heights are never flat to 0.02 m over 24 m, and Island.empty() makes a heightfield the walker falls through); only the real-porch case uses the baked island.
- Suggestion: solidness is not in `definitionSum`, so a client whose copy differs in `solid:` is not refused at join.
- correctEarly: a body already made for an early-declared part keeps its old placement/shape (rare; whole run only).
