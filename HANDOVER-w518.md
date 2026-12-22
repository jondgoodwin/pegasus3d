# W518 HANDOVER (lane 5342 -> next). Supersedes the 5340 note.
Brief: C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-pegasus-solid-parts-2026-12-21.md. Design: C:\src\zz-lane-checkpoints\row-W518-design.md.
Worktree C:\src\pegasus3d-wt-5342, branch lane-5342-solid-parts-stand-in-the-world (from origin/master f109befa). Scratch C:\src\zz-lanes\5342.
Hook note: it blocks in-place sed, python file writes (even those words in a heredoc): use Edit/Write only.
Build: `pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane <N> -LrCores 2 pwsh -NoProfile -File pegasus/build.ps1` (~3 min). The worktree needed `sqlite/c/out/sqlite3.lib` copied from C:\src\pegasus3d\sqlite\c\out (untracked).
`--checks`: `pwsh -NoProfile -File loaded-run.ps1 ... pwsh -NoProfile -File C:\src\zz-lanes\5342\runchecks.ps1` (writes checks.log, sets PEGASUS_BROWSER_FILE and testenv). Exit 0 and all ok with the code below (commit "W518: compiles").

## Done, compiles, `pegasus.exe --checks` passes (log C:\src\zz-lanes\5342\checks.log)
- messages.cone: SolidSpec, MeshShape, ContentShapes.tris, `ContentShapes.boxes()` (copy without tris: used where the wire copies shapes), SOLID_* consts, PartDecl.solid.
- worldimage.cone: ImagePart.solid, solidSpecOf, distinctKeys adds level-0 key of needsMesh parts (the doc comment above `distinctKeys` still says coarsest only: update).
- loadercore/loaderactor: solidKeys, teachSolid, deliver fills tris, inReading counts level-0 key.
- walker.cone: Physics gains `partShapes`, `partBodies`, `hasPart`, `addPart(id, &spec, key, placement, &mesh)`, private `shapeFor`; `PartShape`; `quatOfAxes(c0,c1,c2)`. Box and cylinder stand on their bottom middle (offset `up*b/2`, up = sign of scale); sphere centred; scale rounded to 1e-5 and put into mesh verts; negative scale flips winding.
- simactor.cone: SimPart.solid; `SolidMesh{key, mesh}` and Sim field `solidMeshes` (after `phys`); `shapes()` (client too) moves tris into solidMeshes, pushes pick shapes to heldShapes only for a server/whole and only for a key that is some part's simKey; `makeBody(i)` (stand-in at declare, own-mesh when its level-0 tris arrive); declareParts asks the Loader for level 0's key of needsMesh parts and makes bodies for stand-ins; correctEarly copies solid and asks level 0's key.
- NOT yet done in Sim: S_SHAPES (wire) untouched (good); `phys.solid` still turns true only at addLand (job 2 rule).

## In progress: pegasuscore/src/solidcheck.cone (written, UNCOMPILED, NOT registered, NOT committed before this note)
Has Site (physics + patch), walkAhead, addBox/boxMesh/doorWall, findSite(isl, spread), checkSolids (trunk, rocks), checkPorch(land,o,real) (cottage block, deck, steps, off-end, deck end), routeReaches/checkRoutesClear, checkDoorway(land,o,coarsest), checkSteps. Known fixes needed before it compiles:
- no `"a" + name` string concat in Cone: print the two pieces separately (checkSteps); closures `|r,h| ...` do not exist: use plain fns `cylinderSpec(r,h)`, `boxSpec(w,h,d)`; `&MeshShape.none()` temporaries: bind `let none = MeshShape.none();` and pass `&none`; arrays: `let t: Array[u32, 36] = [...]`, `var levels: Array[bool, 3] = [false,false,false]` (as browser/src/solidchecks.cone:109).
- Walk conventions (netplay.cone walkDelta): yaw 0 faces -z; strafe +1 at yaw 0 goes +x, -1 goes -x; WALK_SPEED 1.4 m/s, 60 steps/s; eye 1.6, walker radius `w.ch.s.radius`. `printF`, `absDiff` (landcheck.cone) exist. `Walker.place`, `w.feet`, `w.ch.grounded` exist. In checkPorch the "east wall" walk is from x=6 with strafe -1 (toward the wall). Remove the odd comment there.
- Island.empty() has no heights: the checks use the real baked island (`bakeLand()` -> LandGround{island,...}) with a flat patch from findSite(&land.island, 0.02) (patch middle o; y of the returned Vec3 is 1 when found, 0 when none: the check must fail with a message when none; print the spread found). Parts sit at ground height of their own centre (Site.add).
- Still to write: checkKinds (solid:false part -> addPart returns false, walker passes; stand-in smaller than the mesh: walker passes at x=2 where only the mesh blocks, stopped by the stand-in at x=0; one shape shared by two parts of one key/scale: `phys.partShapes.len()`; a second scale makes a second), checkTurned (quatOfAxes against Mat4.fromQuat for rotations in all four branches; a yawed wall; a scale -1 wall with a doorway at +1.5 passes at -1.5; a hull), checkAgree (two Physics built apart from the same parts, each walked into box, sphere, cylinder, hull, mesh: end positions within 1e-3).
- Register: `checkSolidParts()` in pegasuscore.cone `checkShared` (line ~214-232; add `&& solidOk`), with `checkDoorway(land, o, mutantIs("solid-coarsest"))`; the mutant must fail it (run `PEGASUS_MUTANT=solid-coarsest pegasus.exe --checks`). Add the file to the package if the build needs listing (check congo.toml/pegasuscore.cone `mod`/include lines).

## Still to do after that
5. Acceptance 5: client and server agree: look at pegasus/tools/net-test.ps1 and make a small test world with each kind (box, sphere, cylinder, hull, mesh) walked into on both; report mismatches/corrections before (master) and after. A hull kind has no world form (SolidSpec HULL is for the check only).
6. Run door-test.ps1, chess-test.ps1, gallery-test.ps1, net-test.ps1, landcheck/netcheck (via --checks), PEGASUS_PAD_AT / DOOR_AT / FLY_AT headless runs; say which walk into parts that they used to pass through. Also build and run `pegasusserver --checks` (pegasusserver/build?).
7. Measure on pegasus/worlds/pamela.ddd: physics build time (<1 s), memory (<100 MB), step time with 8 walkers (<1 ms). If missed: top-10 parts by triangle count, what the time is spent on, stop (do not add stand-ins). NB `World.createBody` calls `shape.massProps()` per body, even for static (may be slow for a mesh; measure, report).
8. Docs: pegasus/doc/actors/sim.md, loader.md (level-0 collision shapes, stand-in, a client builds its own, the "two kinds of code" paragraph ~:189), design/isolation.md :35. Leave understand.cone's "'solid' is not built yet" message alone and report.
9. quality-pass.md, then result.json (outcome report; `tests` with cores; `checks` rows; left []), final report with judgement calls.

## Judgement calls so far (report)
- Solidity.Other (old-form `solid(self,...)`) -> SOLID_OWN; SOLID_HULL exists for the check only (World designer's call).
- A stand-in with non-number args, or not box/sphere/cylinder, falls back to OWN.
- Scale read from the placement matrix (column length, signed by determinant), rounded to 1e-5.
- Suggestion: solid-ness is not in `definitionSum`, so a client whose copy differs in `solid:` is not refused at join.
- correctEarly: a body already made for an early-declared part keeps its old placement/shape (rare; whole run only).
