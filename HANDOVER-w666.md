# W666 handover (lane 6367, 25 Dec)

Brief: `C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-shadow-reach-fits-the-view-2026-12-25.md`. Fix work (`scripts\work\fix.md`).
Worktree `C:\src\pegasus3d-wt-6367`, branch `lane-6367-fix-shadows-reach-only-as-far`. Lane folder `C:\src\zz-lanes\6367`.

## Done
- Code: `pegasus\src\shadowreach.cone` (box of drawn caster/receiver parts, reach steps 10/15/22/32/45/65/90/120 with a 0.85 margin back,
  `PEGASUS_SHADOW_TUNE` = "off" or "REACH,LAMBDA,CASTERS,TAPS,RADIUS"); `renderactor.cone` (box filled in `chooseDrawnAt`,
  `followShadowReach`, `applyShadowReach` called in `drawWith`, `MaterialResident.shader`); `shadowcheck.cone` + `pegasus.cone` (--checks).
  Mutant `PEGASUS_MUTANT=reach-fixed` = today's 120 m. A land or sea part drawn keeps 120 m (no room rule yet). Builds clean (build-2.log).
- Seen failing: `checks-mutant.log` (mutant): room/house lines 120 m, FAILED; island ok.
- `casterDistance` left at 150: render pancakes casters upstream of the near plane (`shadowcasting.slang casterClip`), so no tall caster is lost
  at any reach. `setShadows` remakes the maps only on size/layers/slopeBias, so changing `distance` is free (`render.cone:922`).
- Numbers (python `casc.py`, fov 60, 16:9, 2048, 4 cascades; mm per texel at 2/5/10 m): 120 m lambda .75 (today) 9.2/9.2/20.4;
  .85 5.8/13.8/35.6; .90 4.1/10.5/31.6; .95 2.4/7.3/27.6 (but 24-38 m goes 43.7 -> 138.7: far shadows not "as before");
  1.0 .7/4.0/23.6. 15 m lambda .75: 3.2/7.0/17.3 (mm at 2/5/10; see casc.py output). So lambda alone does not give far shadows as before.
- Baseline exe (unchanged master) kept in `zz-lanes\6367\base\`; its shots in `shots\base-{room,lodge}-{a,b}.bmp` (eyes 1 cm apart in x):
  room view `180,160,200,-30,30,0,60` / `181,...,-29,...`; lodge-outdoor view `-1300,620,34500,-1500,500,33000,60` / `-1299,...,-1499,...`.

## Left
1. Rebuild (`loaded-run.ps1 -LrBuild -LrLane 6367 -LrCores 2 pwsh ... pegasus\build.ps1`): the check used `takeContent`, which keeps no bounds with
   no GPU; now `residentForCheck` (just edited, not yet built). Run `zz-lanes\6367\run-checks.ps1 -Mutant reach-fixed -Log ...` (must fail) and
   without mutant (must pass, all checks).
2. Measure with `zz-lanes\6367\shot.ps1` (-Exe -World -Out -View [-Tune] [-Bench]; run inside loaded-run, sets browser file) and `edges.py OFF_A ON_A ON_B`
   (changed > 8 overall and at shadow edges). Shadows-off = `-Tune off` on the new exe. Also run the same eye twice (determinism, should be 0).
   - Acceptance 2: room before (base exe) / after (new) two eyes; look at pictures (`shadow-room.ddd` in lane folder).
   - 3: lodge by the raised path, today / new / off. Today `new` = 120 m on land, so also try lambda .95 and `15,0.75` with `-Tune`
     to see whether shadows are in the flicker at all; decide the room rule from that. The brief prefers lambda if it gives near edges enough;
     if edges still flash with a short reach, stop and report. Room-in-land detection by part bounds is weak (lodge parts are big joins).
   - 4: island.ddd two views, base vs new (land keeps 120: expect identical).
   - 5: shadow pass time on lodge before/after with `PEGASUS_EYE_BENCH` (W595), not more than 5% slower (a timed run: `-LrTimed` or dispatcher request).
3. Design note: a line in `pegasus\doc\design\worlds-and-scenes.md` on how far shadows reach. Root-cause file
   `C:\src\zz-lane-checkpoints\row-666-design.md` (fix.md step 2: competing causes, two-eye/shadows-off evidence).
4. `tools\merge-checks.ps1 -Since master -List`, run its picks, quality-pass (`scripts\quality-pass.md`), report, result.json.

## Judgement calls
- Room rule not written yet; land or sea drawn -> 120 m. A camera screen or mirror uses the main eye's reach.
- New names: `PEGASUS_SHADOW_TUNE`, `PEGASUS_MUTANT=reach-fixed`, `ShadowBox`, `shadowReachFor`, `tuneShadows`, `followShadowReach`,
  `applyShadowReach`, `checkShadowReach`, `SHADOW_REACH_MIN/MAX`; no world word added. Prints `render: shadows reach N m` on a change.
