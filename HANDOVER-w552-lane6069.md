# W552 handover, lane 6069 (merged and checked; left are the quality check's "not met" asks)

Worktree `C:\src\pegasus3d-wt-6069`, branch `lane-6069-code-surfaces-integration-p1-p`: origin/master a2621c9b (W558) + lane
6064's branch, conflicts resolved (58389344; `Pattern` is handle kind 14, W558 has 13). All checks ran and passed on 58389344.
`C:\src\zz-lanes\6069\report.md` and the checks table in `result.json` (keep its rows and `tests`) are ready to hand in.
Scripts there: `suite3.ps1` (everything, through loaded-run), `checks.ps1` (pegasus --checks), `astests.ps1` (tests as the
merge runs them), all with 6069 paths. Never name a PowerShell function `Ps` (alias of Get-Process).
The Island session (orders the 3D queue) asks: hand in as soon as the brief is met; conformance's 32 load diffs are not ours.

## Left: `C:\src\zz-lanes\6069\asks.json` (fresh Sonnet read of 58389344; 30 not met)
1. `partbuild/tests/surfaces.cone` `refusals()`: a wrong-argument case for each of the ten `patterns.*` names, `pbr` (and read
   it once with `metal:`), `twoSided`, `uvPlanar`, `uvCylindrical`, `uvSpherical`. Also add `uvBox(<a function's shape>)` and
   `textured` with no `size:` (both "not shown").
2. `shades:` of `patterns.bricks.standard`: BrickParams has it, the row doesn't. Add it if a Ty can carry it, else report why.
3. `pegasus/tools/w552-test.ps1`: W445's `w445-test.ps1` (b70d0f3b) ran `PEGASUS_MUTANT=image-ignored` and needed a flat floor;
   put that run back. Also show a missing/oversized image's part is plain.
4. Brief step 2 says the Loader puts sets into W548's `TextureSetSource`; `loaderactor.cone` `SetMaker` calls
   `render.textureSet` directly. Read both; route it through the source, or say in the report why not.
5. Review fix 3 asked for a drive (surface-images, another world, surface-images again); `checkTextureSetAsks` only drives the
   struct. See `C:\src\zz-lanes\6035\review-1\verdict.json`.
6. Docs: `pegasus/doc/actors/loader.md:289` stale (test registry, "nothing reads the tile size"); manual `textures.html:44,64`
   drop `paintedBy` and finish :64's new names; `sculpt.html:233`. The manual repo has other lanes' uncommitted edits in
   shape-tools/terrain/values: commit only your own hunks.
7. `///` doc comments: `surfacetools.cone:214` noProjection, `imagefile.cone` 6,7,15,34, `lexer.cone` 681, 687.
8. Pictures (review fix 4, acceptance 3): island and world viewpoints differ for planks, shingles, flagstone, bark. Re-shoot
   each world with `--shot-view` at the island camera's distance, height and fov (island shots:
   `C:\src\zz-lanes\6064\island\g.shots.toml`, and 6022's notes), or put it in `left` with why.
9. Report additions: the `Recipe` collision is settled by qualifying through the import (`surfacepatterns use Recipe`; check
   the Loader's side and say it). Build timing: brief says `-LrTimed`, and also that the busy reading is the result unless above
   70 % of a budget line (none is given), so the busy reading (cold 1603 ms, warm 1578 ms, cpu 41 %) stands, or run once with
   `-LrTimed`. Main checkout not changed, manual not published, first-frame stall not measured.

No processes of mine running.
