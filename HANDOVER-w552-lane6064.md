# W552 handover, lane 6064 (successor of 6059; review fixes done, only finishing left)

Worktree `C:\src\pegasus3d-wt-6064`, branch `lane-6064-code-surfaces-integration-p1-p` (origin/master 0ae450d2 + 6059's branch).
Review fixes 1, 2, 3 done in 13a530e8; fix 4 and 5 pictures committed in the commit that holds this note. No code change since the runs below.

## Done, with logs in `C:\src\zz-lanes\6064\` (all on head code)
- `checks-before.log`: both new checks FAILED without the fixes; `checks.log` (`checks.ps1`): exit 0, 0 FAILED, both ok.
- `suite.ps1` -> `suite.txt`, all exit 0: `pb.log` partbuild/test.ps1; `cs.log` conescript/test.ps1 (23/23); `w552.log` ok;
  `mh.log` board, lineup, home, guide2, studio identical to master's baselines; `s5.log` five worlds exit 0, 0 problems;
  `cw.log` cold 1727 ms (0 read, 1 baked), warm 1693 ms (1 read, 0 baked), cpu 54 %; `srvbuild.log` pegasusserver builds.
- Fix 1 design as in HANDOVER-w552-lane6058.md: `worldimage.cone` `callsProjection`, `tileOf`, `fillImage(..., fuel)`.
- Island pictures: `browser/shots/surfaces-island-flagstones.png` (porch steps, eye 1.5 m) and `-bark.png` (specimen maple, 2.2 m),
  shot list `zz-lanes\6064\island\g.shots.toml` (+ `island.ps1`; browser.exe exits 1 with "Script: FAILED a shot failed or the state was
  late" but writes the PNGs, 0 validation messages).

## Difference in words (for the report; looked at once)
Flagstones: same pattern family and 2 m tile; the island lays them on small porch steps (under half a tile wide each, so a few large
stones with the joints running off the edges, lighter, warmer in the noon sun), the world on an 8 m floor seen grazing (whole tiling,
darker under its own sun). Seed note: the island's stone seed is CT_SEED+3 = 1931 and growth 0.25, as surface-flagstones.ddd says.
Bark: same redMaple seed 4101; both show vertical furrows; the island's trunk tapers, is lit warmer with leaf shadows across it and looks
lighter and tan, the world's cylinder is a straight 1 m-diameter trunk, darker, the tile repeating every metre.

## Left
1. `python pegasus\tools\conformance.py` (drawing / ConeScript could differ; not run by 6035/6064) if it applies; pegasusserver `--checks`
   (pegasuscore changed; server built, checks not run): through loaded-run, PEGASUS_BROWSER_FILE set.
2. Quality pass (`C:\Users\jondg\.claude\scripts\quality-pass.md`), report `C:\src\zz-lanes\6064\report.md` (start from
   `C:\src\zz-lanes\6035\report.md`: its rows still hold; add the fixes, this note, "merge-checks: left to the merge"), result.json outcome report
   with the checks table and `tests` as 6035's result.json (`partbuild/test.ps1`, `conescript/test.ps1`,
   `pegasus/build.ps1 && pegasus/tools/w552-test.ps1`; run each exactly as `pwsh -NoProfile -Command <text>` once) and `left` naming `shiny`.
New public name since 6035: `TextureSetAsks` (methods `worldOpened`, `ask`, `failed`).
