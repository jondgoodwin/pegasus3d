# Addendum from lane 6012 (successor of 6008); read after HANDOVER-w552.md. Worktree C:\src\pegasus3d-wt-6012, branch lane-6012-code-surfaces-integration-p1-p (continue here; 6008's worktree is dead).

Done and verified: partbuild compiles, `newform` passes; `pegasus/build.ps1` builds pegasus.exe (log C:\src\zz-lanes\6012\b2.log, 1m13 warm) with: every MaterialRec constructor fixed (`noTexture()`); Render twoSided (renderactor.cone uploadLook / surfacePbr); pegasuscore: imagefile.cone (W445's caps, ported), the `SetMaker` actor, `Loader.setJob/setCounts/imageProblem`, `worldSetKey` (loadercore.cone), the deliver hook (a material with texture.kind != TEX_NONE asks once per setKey; an image's key is mixed with the world's address), the Worker rebuilds a cached material whose setKey != 0, imports in pegasuscore.cone.

Just written, NEVER RUN: `partbuild/tests/surfaces.cone` (registered in partbuild/test.ps1). Next command:
`pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane <N> -LrCores 2 pwsh -NoProfile -File partbuild\test.ps1 surfaces > C:\src\zz-lanes\<N>\s1.log 2>&1`
then fix the test or the code (the words in `refuses(...)` are guesses: adjust them to what the checker says). Hooks block in-place rewrites by shell or python: edit with the Edit/Write tools.

Still to do:
1. surfaces test green.
2. A check that an image missing / over the cap leaves the part plain and says why (pegasuscore has no tests dir; checks live in pegasus/src/*check.cone run by `pegasus.exe --checks`; add one for `imageRefusal` (4096 px, 16 MB) in pegasus/src, and a world run with a missing png shows the toast "imageFile: x.png: the file could not be fetched").
3. Example worlds in pegasus/worlds (planks wall, shingles roof, flagstone floor, bark cylinder, image + cutOut card, two-sided leaf + backlit); port W445's pngs, make-texture-pngs.ps1, texturehost.ddd, textures.ddd from b70d0f3b (`git show b70d0f3b:<path>`), adapted to imageFile + textured.
4. `pegasus.exe --checks --no-audio` once (set PEGASUS_BROWSER_FILE to a scratch file first); `--shot` pictures beside the island's (C:\src\pegasus3d\browser\), described in words; the cutOut card against two backgrounds.
5. tools\meshhash before/after on three worlds; build times cold and warm (the log line "loader: pattern set <key>: N read from the cache, M baked").
6. Docs: manual textures/materials/shape-tools + every paintedBy page, design notes content-language.md, actors/loader.md, render.md, strangers-worlds.md / isolation.md (decode caps 4096 px, 16 MB).
7. quality-pass; result.json with `left`.

Judgement calls added: image sets are NOT cached with loadOrMake (decoding a bounded PNG is cheaper than writing raw pixels to disk; the brief said loadOrMake: say so in the report); `SetMaker.image` fetches siblingOf(world, name) for colour / normal / orm, a map not named = noMap() (Render leaves it out); a failure answers "imageFile: name: why" for the toast; the texture request lives in `p.material.texture` and is never cached; no `shiny` row (MaterialRec has no Blinn-Phong highlight / shininess).
