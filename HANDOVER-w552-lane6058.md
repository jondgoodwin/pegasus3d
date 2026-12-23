# W552 handover, lane 6058 (review fixes; no code changed yet)

Worktree `C:\src\pegasus3d-wt-6035`, branch `lane-6035-code-surfaces-integration-p1-p`, reviewed head `8dee2bc47`
(this note is the only commit on top). Verdict: `C:\src\zz-lanes\6035\review-1\verdict.json` (5 fixes). 6035's report:
`C:\src\zz-lanes\6035\report.md`; its `left` (shiny) must be named again.
Design chat (23 Dec 15:06) accepted: `color(1, 1, 1)` (no colour names), decode-each-load (stale-image key goes to W607),
shiny left out.

## First
`git merge origin/master` (4 commits behind: W577 cut the world list and moved pegasus/worlds files to tools/fixtures;
check whether it has a rule or list the new `surface-*.ddd` worlds must follow).

## Fix 1, mesh key (design, read from code)
- `pegasuscore/src/worldimage.cone` `fillImage` (about line 603): `args` = `flatten(units[slot].make)`; the key is
  `keyOf(&recipe)`, levels `levelKeysOf` (both hash `args`, so pushing one f32 covers both). Nothing reads `args`
  positionally for `cs.*` shapes (the Loader builds by slot).
- The builder lays a projection with `p.material.surface.tileMetres` (`partbuild/src/builder.cone` `shapeInto`,
  about line 700). `PartBuilder.buildMaterial(slot).material.surface.tileMetres` (about line 625) gives the same number
  with no mesh work (it also runs `resolveImage`, which zeroes it for a refused name, as the build does).
- Which parts carry a projection: the flattened `args` hold each tool call as `6., tool, nargs, ...` and `flatten`
  follows function bodies, so scan `args` for 6 followed by a tool whose `appendToolName` is `uvBox`, `uvPlanar`,
  `uvCylindrical` or `uvSpherical` (NOT `uvSphere`, a mesh). A chance match only adds the size to a key that did not
  need it. Do not add a marker to `flatten`'s `seen` list: tags 16/19 index into it, so keys of other parts would change.
- Only for those parts: make one `PartBuilder` lazily (`PartBuilder.make(w, toolImports(&w.vocab, &w.names))`,
  `fuelCap = fuel`; give `fillImage` a `fuel` argument, `readPrefix` passes FIXED_FUEL), and push the tile size when > 0.

## Fix 2, lasting check
`pegasus/src/imagecheck.cone` `checkImageSpelling` (run by `--checks` at `pegasus/src/pegasus.cone` about line 675):
`readImage("w.ddd", text)` (as `loadercheck.cone` does) of two parts with the same `uvBox(box(...))` and sizes 1 m and
2 m: `image.parts[i].key` differ; with equal sizes they are equal. Show it FAILED without fix 1 (save the log), ok with it.

## Fix 3, image problems across worlds
`pegasuscore/src/loaderactor.cone`: `openWorld` (about line 667), `imageProblem` (about 1437), `setJob`, and the
material branch of `deliver` (`setsSent`, about line 1500). In practice one Loader opens one world: each later zone
gets a new Loader (`playeractor.cone` 1096-1107), so no drive script can reach a second world on the same Loader.
Suggested: move `setsSent` + `imageProblems` into a small plain struct in pegasuscore (world opened: clear problems;
set failed: drop its key; ask once), have the Loader use it, and drive that struct from `imagecheck.cone`
(open A, fail a key, open B, no problems, open A, asked again). Run it failing without the clearing first.
(Or clear in `openWorld` and remove the key in `setJob` when `why.len() > 0`; then a test needs a mock RenderSink
and a Sim, which is much more work.)

## Fix 4, island pictures of flagstone and bark
Existing island pictures: `browser/shots/surfaces-island-{wall,wall3,roof2}.png` (lane 6022; see HANDOVER-w552-lane6022.md
for how they were taken). Need the island's flagstone and bark from the viewpoint of `surfaces-flagstones.png` and
`surfaces-bark.png`, and the difference in words. If it can't be done, say why and put it in `left`.

## Fix 5, after fix 1
Re-shoot the `surface-*.ddd` pictures and re-run meshhash, partbuild/test.ps1, `pegasus.exe --checks --no-audio`,
conescript/test.ps1, w552-test. 6035's scripts are in `C:\src\zz-lanes\6035\` (`shoot5.ps1`, `coldwarm.ps1`, `mh.ps1`,
`checks.ps1`); copy them to your lane folder and change the output paths. Run each through `loaded-run.ps1 -LrBuild
-LrLane <N> -LrCores 2`, and set `PEGASUS_BROWSER_FILE` to a file in your lane folder before anything starts pegasus.exe.
The result needs the whole checks table again, and `tests` as 6035's result.json has them.
