# W629 handover (lane 629, 24 Dec, first agent; context limit)

(The HANDOVER.md beside this belongs to an older lane.)

Brief: C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-lighthouse-climb-2026-12-24.md (read it whole).
Worktree C:\src\pegasus3d-wt-629, branch w629-lighthouse-climb. Lane 629 for loaded-run.ps1 (-LrBuild -LrLane 629 -LrCores 2). No result.json or checkpoint (started by the Island session). No push, no merge.

COORDINATOR CORRECTION (applies now): start Pegasus only from C:\src\pegasus3d-wt-629\pegasus\build\release\pegasus.exe (same build, copied there). Never the one in C:\src\pegasus3d\pegasus\build\release (another job's merge test refuses while it is open). C:\src\zz-lanes\629\run.ps1 and walk.ps1 already point at the worktree. The first walk (old path, pid 27004) was stopped by me; it has not been rerun from the new path.

## Done
- Assumptions tried in tiny worlds: `difference()` cuts doorways cleanly and a body walks through (lathe `angle:` not needed); `sweepMesh` with `rails` gives exact ring wedges (track order (i,l),(o,l),(o,h),(i,h); reversed is inside out). No list building in the world language, so the stair is joined 2-value sweepMesh pieces. A union of box + cylinder is refused by the boolean (the arch is now one loftAlong prism).
- Commit 484349b0: lighthouse() rewritten: hollow walls, lining, door and leaf, stair, rail, 5 windows, 3 wall lanterns + pointLights, landing, gallery doorway, both towers. Opens with 34 parts, 0 problems, 0 parts dropped, 0 left out (C:\src\zz-lanes\629\o1.log). The stone tower is already switched over (untested; no ramp or causeway, so its door at 131 deg does not yet meet the OLD rock stair).
- bandsLight raised 4.2 -> 5.1 (ground inside the old tower foot is up to 5.47, floor is now 5.5). A departure to report. Measured with probe.ps1.
- Radii: lantern glass 1.0 -> 1.30 (plinth 1.15 -> 1.36), gallery outer 2.2/2.25 -> 2.4; tower h/rF/rT unchanged.
- Red tower: door 0.5 rad, stair starts 35 deg past it, 56 risers of 0.191, 30 deg a step, landing middle 303.6 deg.

## Where it stands: first walk of the red tower (C:\src\zz-lanes\629\b1.out)
In at the door (feet 709.40, 5.50, 624.24), climbed to 9.33 world (about step 20). A push at the stair rail toward the well did not get through. Then STUCK for good at (708.43, 9.329, 626.10): tower-local r 1.19, angle 291 deg; passing sticks also at (709.13, 7.22, 625.84) and (707.19, 8.95, 626.07). The walker sits at the inner edge (allowed centre r there about 1.20-1.42).
Not diagnosed. Candidates: (1) headroom: the upper tread's bottom is 2.09 over the feet; capsule 1.82 plus the walker's 0.4 step-up may not fit -> thinner treads (0.12 instead of rise+0.02, in treads()), (2) the wall lantern at step 19 is at angle 288.6 (groups 2 and 10, y = tread+1.86) -> move higher or flatten, (3) rail posts/bars catching. Test by dropping parts from the scratch world one at a time.

## How to run (in C:\src\zz-lanes\629)
    python routes.py bands      (writes r-bands.json and w-bands.ddd from the worktree's world)
    pwsh -NoProfile -File C:/src/factory/tools/loaded-run.ps1 -LrBuild -LrLane 629 -LrCores 2 pwsh -NoProfile -File C:/src/zz-lanes/629/walk.ps1 -World 'C:\src\zz-lanes\629\w-bands.ddd' -Route 'C:\src\zz-lanes\629\r-bands.json' -Tag b2 > b2.out
walker.py steers closed-loop through --drive's `more FILE` and takes shots. A full walk is several minutes (run in background). After a STUCK it carries on and the rest is noise: make it abort. run.ps1 is a one-off open with a plain drive script.
Tower block: edit tower.ddd.part, then `python splice.py` (replaces the block in the worktree's world; keep the two in step).
A geometry change in the ddd must be matched in routes.py (class Tower) and the light positions in stoneLight/bandsLight.

## Left
Fix the stick; finish the red walk (up, once round the gallery, four railing pushes, down to the grass); stone tower route; ramp (brief item 10, same seg/wedge primitive) and causeway (11); evening copy (LAMPS in make-lighthouse-evening.py: stone 12.12+1.65=13.77, bands 11.12+1.65=12.77, then run it; it is NOT updated, so lighthouse-evening.ddd no longer matches); pictures in C:\src\zz-lighthouse\climb\; costs before/after; report C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\lane-lighthouse-climb-report-2026-12-24.md; quality pass. No picture of the new towers has been looked at (lantern light 500 cd, lining textures, window frames, door leaf, brackets all unjudged).

## Second agent, 24 Dec: stage 1 DONE (stick cured)
Causes: (1) the lining leans in (draws to 1.25 near the top); a head against it, or a wall lantern, stops a body; (2) a body pressed to the wall stops at any riser (the walker's step-up fails).
Cures: skirting along the wall at walkR (head clear), lanterns flat and solid:false (group 11/10), treads solid:false with a hidden ramp (group 12, part stairWalk, the walked surface), landing 45 deg thin plate.
Walks s20 (middle) and s21 (hugging the wall) both reach the landing, feet y 16.198 (= 5.1 + 11.12). walker.py aborts at a stick (shots stick-*.png). bash go.sh WORLD ROUTE TAG. routes.py: upb, hug, slide, bands.

## Stage 2 DONE (second agent). Handed back here.
Full red walk b3 (w-bands, r-bands.json): grass, door, stair, landing, gallery once round, 4 railing pushes held, down, grass. Pictures C:\src\zz-lighthouse\climb\. Evening copy remade (LAMPS 13.77 / 12.77). Both open 38 parts, 0 problems, 0 dropped, 0 left out.
Left: stage 3 stone walk (routes.py class Tower style 0; needs a scratch arrival on the stack top; door sill is 0.65 above the rock with no steps, so it cannot be entered until the ramp or two steps), 4 ramp + causeway, 5 costs before/after, report, delete this file.
Quality-pass fixes: middle outside step (rises 0.2 at most), ramp/landing faces 1.2 cm inside, stale comments. Re-walked: b4 (full), s22 (hugging) reach the landing.
Still open from that pass: no window above step 38 (top turn and a half); walls ~0.5 m and treads ~1.08 m wide in the draw-in; C:\src\zz-lanes\629\asks.json.
