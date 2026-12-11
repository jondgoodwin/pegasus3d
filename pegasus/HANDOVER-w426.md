# W426 HANDOVER (lane 4037 -> successor)
Branch w426-kit-hookup, worktree C:/src/pegasus3d-wt-4037. Brief: Incubator/3D Web/Sessions/browser-chain-split-2026-12-11.md (W426 section), parent brief-w409.
W408 not merged: real windows are allowed today (Jon), but the proof is an off-screen `--shot`, no window needed.

## Done (committed, uncompiled-clean)
- pegasus/fonts/ (Inter Regular, SemiBold, Inter-LICENSE.txt copied from browser/fonts)
- src/theme.cone (COL_*, PT_*, WEIGHT_*, themeColor, themeLinear, uiScaleFor(window))
- src/surface.cone (Hit, Label, Faces/loadFaces, Surface, Kit: make/surface/render/compose) - uses STRIP_SPIRV + Fade from strip.cone, premult blend
- src/kitproof.cone (card layout, KitProof drawn from Render.drawWorld, checkKit(mutant))
- pegasus.cone: imports (vector2d, vector2dgpu, msdftext with `use` lists), --kit-proof flag, checkKit(mutantIs("hit-not-drawn")) in --checks, Render(..., kitProof)
- renderactor.cone: RenderCore.kitProof field (before windowShot), drawWorld wraps drawWorldAndStrip then kitProof.draw
- congo.toml: no change needed (packages found by import; reaches already sdl/vulkan)

## First build (build1.log in C:/src/zz-lanes/4037) failed with only these errors
1. `Surface` clashes with gpu's Surface (import gpu use *) -> rename mine to `KitSurface` everywhere in surface.cone/kitproof.cone (say so in the report: brief's name `Surface` is taken in this module).
2. `srgbToLinear` in theme.cone clashes with partbuild's import -> rename to `themeSrgbToLinear`.
(renderactor errors 1019 are knock-on from 1.) Fix, rebuild: `pwsh -NoProfile -File C:/src/zz-cone-module-tools/loaded-run.ps1 -LrBuild -LrLane 4037 pwsh -NoProfile -File build.ps1` from pegasus/. Expect more compile errors in surface/kitproof (not yet reached by type check): Font/Atlas by-value moves, `match` as expression in Kit.render `remake`, `f.ceil()`, `.abs()`, print of f64, Option moves.
## Left
- get it building; `pegasus.exe --checks` passes (loaded-run -LrBuild); `PEGASUS_MUTANT=hit-not-drawn pegasus --checks` fails with "a hit rectangle is not the one drawn"
- shots: PEGASUS_UI_SCALE=1.0|1.25|1.5 pegasus.exe --kit-proof --shot <file.bmp> (needs a world? try default mock) -> convert to PNG -> Incubator/3D Web/Sessions/w426-kit-proof-{1.0,1.25,1.5}.png; look at each; confirm output prints "card recorded" once only (dirty rule)
- add mutant name to pegasus.cone PEGASUS_MUTANT header list; run existing --checks to confirm nothing else broke; tests command for result.json: `pwsh -NoProfile -File pegasus\build.ps1` (+ checks)
- report file Sessions/lane-w426-kit-hookup-report-2026-12-11.md; list public names (Hit, Label, Faces, loadFaces, KitSurface+methods, Kit, theme consts/fns); merge per brief (rebase on master, rerun, push)
