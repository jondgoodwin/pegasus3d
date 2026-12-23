# W552 handover, lane 6059 (successor of 6058; review fixes)

Worktree `C:\src\pegasus3d-wt-6059`, branch `lane-6059-code-surfaces-integration-p1-p` (origin/master 0ae450d2 + lane 6035's branch merged clean).
Verdict: `C:\src\zz-lanes\6035\review-1\verdict.json` (5 fixes). Reports: `C:\src\zz-lanes\6035\report.md`, its `result.json` (the whole checks table and
`tests` to repeat). Design: `C:\src\zz-lane-checkpoints\row-W552-design.md`; detail for fix 1 and 4 in `HANDOVER-w552-lane6058.md`.
Design chat 23 Dec 15:06: color(1,1,1) accepted, decode-each-load accepted (stale key -> W607), shiny left out (name it in `left` again).

## State: NOTHING BUILT OR RUN YET
- Checks written (run by `--checks`): `pegasus/src/imagecheck.cone` `checkImageMeshKeys`, `checkTextureSetAsks`.
- `TextureSetAsks` added (`pegasuscore/src/loadercore.cone`) and the Loader uses it, but WITHOUT fix 3 on purpose, so the check fails first:
  `worldOpened` does not yet do `problems = List[String]();`, `failed` does not yet drop `key` from `sent` (`sent.remove(i)`, key != 0)
  nor return `None[String]` at its top when `of.view() != world.view()`. (`of`/`world`: adjust if Cone refuses the comparison.)
- Fix 1 not written: `pegasuscore/src/worldimage.cone` `fillImage` (about line 603).

## Next
1. Build: `pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane <N> -LrCores 2 pwsh -NoProfile -File pegasus\build.ps1`,
   then the same wrapper on `pwsh -NoProfile -File C:\src\zz-lanes\6059\checks.ps1` (log `checks.log`; copy it to `checks-before.log`).
   Expect both new checks FAILED (equal mesh keys; problems not cleared).
2. Fix 3: the three lines above. Fix 1: in `fillImage`, after `flatten(w, &w.units[slot].make, &uni args)`, if args holds 6. followed by a tool
   index (`< w.vocab.tools.len()`) whose `appendToolName` is uvBox/uvPlanar/uvCylindrical/uvSpherical: make one `PartBuilder` lazily
   (`PartBuilder.make(w, toolImports(&w.vocab, &w.names))`, `fuelCap = fuel`, then `buildPart(s, Kind.Material)` for every Material node in
   `w.order`, as `loaderactor.cone` line 110-118 does) and push `buildMaterial(slot).material.surface.tileMetres` when > 0.
   `fillImage` gets a `fuel` argument (`readPrefix` passes FIXED_FUEL). (Vocabulary calls inside function bodies flatten the same way, SX_VAL.)
3. Rebuild, checks ok; then partbuild/test.ps1, conescript/test.ps1, `pegasus/tools/w552-test.ps1`, `mh.ps1`, `shoot5.ps1`, `coldwarm.ps1`
   (scripts already copied to `C:\src\zz-lanes\6059\` with paths changed; check them; set PEGASUS_BROWSER_FILE; all through loaded-run).
   Re-shoot and commit `browser/shots/surfaces-*.png` (fix 5; planks and images too).
4. Fix 4: island pictures of flagstone and bark (see lane 6058's note and `HANDOVER-w552-lane6022.md`), or say why not and put it in `left`.
5. Quality pass, then result.json (outcome report) with the whole checks table and `tests` as 6035 had them.
