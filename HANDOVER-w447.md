# W447 handover (lane 4542 -> successor)
Worktree C:\src\pegasus3d-wt-4391, branch w447-island-parity. Built exe is current for head (pegasus/build/release/pegasus.exe, 22:44, includes cover + fog).
Done this lane: pegasus/src/islandcover.cone (lawn + marram from TerrainContent heights/path via groundcover package), renderactor.cone drawFx (renderScene -> cover.render -> renderFinish; builds cover lazily when haveLand; turns fog on at that moment, ISLAND_FOG 0.0009), pegasus.cone imports groundcover, islandbake. Gfx has cover/coverTried fields before device.
Left, in order:
1. Shots: `pwsh -NoProfile -File C:\src\zz-cone-module-tools\loaded-run.ps1 -LrBuild -LrLane N pwsh -NoProfile -File C:\src\zz-lanes\4542\shots.ps1 -Tag after2` (just fixed quoting of the path with a space; first run exited 2 'unknown argument' for that reason). Writes Sessions\w447-<view>-after2.png (beach, sea, trees, high, ground). LOOK at each (Read the png), compare with w447-old-*.png. If grass is missing, check shot-*.log for 'could not be built' and PEGASUS_COVER.
2. Fix pegasus/tools/island-sea-test.ps1: dot-source testenv.ps1 and start pegasus with Start-Process -NoNewWindow (window-away-check). Run it (pass) and with $env:PEGASUS_MUTANT='sea-frozen' (must fail), via loaded-run -LrBuild.
3. Frame time before/after: PEGASUS_COVER=off vs on (headless; no number measured yet). 
4. Mutant for cover? optional. Update checkworlds island expectation if checks fail; run pegasus.exe --checks --no-audio; tools/merge-checks.ps1 (rebuilds, hours) — dispatcher runs tests on merge.
5. Update gap list (rows 1 fog partly, 2 grass partly closed: only lawn+marram; flowers/ferns/needles wait for trees) and report Sessions\lane-w447-island-parity-report-2026-12-14.md; merge origin/master, push branch.
Shadows: nothing casts yet (no trees) -> stays open, waits on trees (gap 3).
New public names: ISLAND_FOG (const), makeIslandCover, env PEGASUS_COVER=off|full (as old browser).
Builds take ~1h on loaded machine; a bash background '&' child dies with the tool call: use run_in_background.
