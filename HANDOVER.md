# W261b HANDOVER (2 Dec ~03:15 by `date`; deadline 10:30). Build works, dump hook works, inspector.cone NOT yet written.

## Done and verified
- Build: `pegasus\build-w261.ps1` now points at `C:\src\cone-wt-3dweb-dec1` (LIB also names `C:\src\cone\deps\openssl` read-only; the dec1 tree has no deps).
  `C:\src\cone-pkgs-w261` deleted. Baseline and hooked builds link (`pegasus\build\release\pegasus.exe`), ~2 min at below normal.
- Hook: `PartBuilder.keepPieces/pieces` (partbuild builder.cone), `dumpPolyOn()/dumpPoly()` (pegasuscore meshhash.cone, appended), called in loaderactor.cone
  beside dumpStl. Run: `set PEGASUS_DUMP_POLY=C:\src\knight-inspector\polys` then `pegasus --steps 300 --world C:\src\knight-inspector\stages.ddd --no-audio`
  (17 s, 37 .poly files, 43 MB; it prints "FAILED" only from the generic key-count checks, harmless). The mesh cache must miss (it did: 38 built).
  .poly format as built: `poly 1`, per piece `piece N V F`, V lines `v x y z` (float TEXT by appendF32, may read like 1e-5), F lines `f d i0 i1 ..`.
  **Decision pending**: switch the `v` lines to `q.x.bits()` decimal integers (edit meshhash.cone dumpPoly: 3 appendF32 -> appendUInt(u64.from(q.x.bits()))) so the
  Cone reader needs no float parser; then re-dump and fix tools/knight-inspector/prov*.py (they read float text). Preferred.
- Stage world: `make-stages.py src/knight5.copy.ddd stages.ddd stages.txt` ran fine (37 stages; copy of knight5.ddd at `C:\src\knight-inspector\src\`).
  Stage sizes (verts/faces): lowerHalf 899/840 (cage), closed 27763/27688, parts/bridge1/bridge2/head 46707 (faces 45876/46326/47464/47518),
  relaxed 58261/77559, browed 58805/78663, final 91079/136200 (ONE piece: the final joinMeshes collapses pieces).
- Provenance measured (tools/knight-inspector/prov.py, prov2.py, on the dumps):
  * final = [whole 79430 verts][eyeR 362][eyeL 362][earR 3282][earL 3282][maneCut 2535][turned 1826]; those six blocks match their stage dumps 100% exactly
    (identical positions, offsets 79430, 79792, 80154, 83436, 86718, 89253).
  * inside whole: parts = [body 8827][face 20064][sheetsTrim 17816] (=46707); parts->bridge1->bridge2->head keep ALL 46707 vertices bit-identical (only faces added).
    facetR->facetL prefix 98.9% identical; relaxed (smooth/flatten) moves 86% of vertices, median 0.004, p90 0.023, max 0.17 units;
    browed vs relaxed 98.4% identical (max 0.29); browed is 58805 verts (brow +544); final's first 58805 verts match browed 96.3% (max 1.37);
    the nostril loop adds 20625 verts (58805..79430) and shifts some.
  * So a vertex-INDEX range table gives names that are exact for the six blocks and "approximate (>=96% unmoved, max 1.4 units)" inside whole:
    ranges in whole: body 0-8827, face 8827-28891, sheetsTrim 28891-46707, facetR 46707-52496, facetL 52496-58261, brow 58261-58805, nostril 58805-79430.
    An exact answer needs a per-face origin channel in sculpt (a proposal for the report; not added).
- Labels: cardart.cone HAS text: `FaceCanvas.make(r,g,b)`, `.text(str,x,y,scale,wide,r,g,b)` (5x7 font, letters A-Z 0-9 . : - / _ , space; 256x179 px), `.image()`,
  then `renderer.addTexture(device,&img)`, `Material.textured(color,tex)` via `renderer.addMaterial`, plane `Mesh.plane(1,1.)`, placed by `CardArt.place(right,up,normal,at,halfW,halfH)`.
  Plan: a billboard label plane at the hit point (works desktop and XR). `removeTexture/removeMaterial` exist.
- Controller buttons ARE read: `xrHands.hands[h].primary/secondary/menu` (.down, .pressed; left X = primary of hand 0 is flight), `squeeze`, `stickX/Y`, `stickClick`
  (xrhands.cone ~445). Plan: right A next stage, right B previous, left Y toggle the layer at a cursor, left menu moves the cursor, right trigger held draws a mark.
  Blind (no headset testing possible); say so in the report.

## Design settled for inspector.cone (not written; ~600 lines)
- `--inspect DIR [--inspect-stage NAME] [--inspect-layers N]` in pegasus.cone (parse near --reference-stl, line ~328); `InspectSpec`; Render gets the spec + a
  `StateReader[InspectInput]` (main thread -> Render; `InspectInput{ counts: Array[u32,12]; drawing: bool }`, a count per command so no key is lost; stateSlot pattern
  at pegasus.cone ~405). Main thread (pegasus.cone key loop ~545) bumps counts: SDL scancodes 1..5 = 30..34 layers (surface, wire, cage, pieces, seams), 6 = 35 label,
  `]`=48/Right=79 next stage, `[`=47/Left=80 prev, Z=29 undo last stroke, P=19 report pick; left mouse down = drawing.
- Render side: `RenderCore.inspect: Inspector` (positional ctor at renderactor.cone ~259, add one arg); call `inspect.frame(g, eye, ahead)` in drawWith right after
  `drawReference` (renderactor.cone ~1128, before `if g.xr`). XR: in `finish` (line ~727) before `self.draw`, copy `head.hand` (valid, from+feet, along, held) and button edges.
- Data: parse `DIR\s_NAME.poly` (stage names from DIR\stages.txt minus its "stages: N" first line), merge pieces into one PolyMesh via `PolyMesh.fromPolygons(positions.view(),counts.view(),indices.view(),&mut problems)`;
  origin table from `DIR\origins.txt` (`STAGE START COUNT NAME`; write it with a small python from the measured ranges above; fallback: piece number / stage name).
  Per-origin triangle meshes (all vertices + `pm.vertexNormals()` shared, only that origin's fan triangles) tinted by a `Material.plain` palette in the pieces layer, grey otherwise;
  wireframe = `polyEdges(&pm)` -> `renderer.addLines`; seams = boundary edges + edges whose faces' first-vertex origins differ (two colours) via `list.addLines(mesh, model, color)`;
  cage spheres = `Mesh.sphere(1,8)` scaled per vertex: all vertices when the stage is a cage (name ends Half/Raw/Cage or <=1200 verts), else those within 4 cm of the hit, cap 800.
- Placement: model scale s = 1.2 / largest extent of the FIRST loaded stage (final: x +-17, y 8..43, z -57..9 units), model matrix `Mat4.fromTrs(anchor - center*s, Quat.identity(), Vec3(s,s,s))`,
  anchor (0,1.3,-1.2) in a plain room world (write `tools\knight-inspector\inspect-room.ddd`: floor, sun, arrivals at (0,0,3) as in worlds\lamp.ddd without the lantern).
- Picking: CPU ray vs fan triangles in model space (o'=(o-anchor)/s+center), box rejection first, recompute only when eye/look/stage changed; Pick{hit,t,face,point}.
- Marks: a stroke while drawing and hitting, a sample when moved >1.5 mm world; on release write `DIR\marks\mark-<unixSeconds>-<n>.json`:
  stage, started/ended RFC 3339 (`import calendar use rfc3339; import time use Timestamp`; `rfc3339(Timestamp.now())`), points {x,y,z,tMs,face,vertex,element}, elementsCrossed (unique), facesCrossed.
  Z removes the last stroke and its file (`fs.removeFile`). Log a line per click/P/stroke end: `inspect: pick stage=... face=... element=... vertex=...`.
- Test with `--shot FILE --inspect DIR --inspect-stage final --inspect-layers 9 --world inspect-room.ddd` (a headless shot of the model). `--checks` must still pass.
- Run .bats to write: dump (stage world -> DIR), inspect on the laptop, inspect --xr. Scratch dir `C:\src\knight-inspector\{stages.ddd,stages.txt,polys\,marks\,run1.log,tools\}`;
  make DIR a `bundle` folder: move polys there, add stages.txt and origins.txt.

## Report still to write
`C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\lane-w261-knight-inspector-report-2026-12-02.md`: what works / how to run (.bat laptop + headset) / measured (above) / new names
(InspectSpec, InspectInput, Inspector, dumpPoly, dumpPolyOn, PartBuilder.keepPieces/pieces, PEGASUS_DUMP_POLY, --inspect*) / what is left. The final message is a few lines.

## Learned
- Hooks block `sed -i`, a write-mode file open inside a shell command, and even that phrase in a heredoc; use Edit/Write (Read the file first) or `>>`. `rm` on a `dir/*` glob is refused.
- Cone: the hook compiled unchanged on the first try; `fs.writeFile(&Path, s.view())` accepted a String view.
- Render facts: `StateReader.newest()`, `Mesh.sphere(r, nseg)`, `Mesh.plane(n, uv)`, `DrawList.addLines(mesh, model, color)`, `addTinted`, `Renderer.addLines(device, positions, indices)`,
  `Material.plain(Color)`, `Mat4.fromTrs(t, q, s)`; Mesh vertex `colors` are flutter data, not a tint, so per-piece colour = one mesh per piece.

---
# W261c HANDOVER (2 Dec ~03:50 by `date`), written by the W261c lane at its context limit

## Done
- Step 1 DONE: `dumpPoly` writes `v` lines as decimal IEEE bit integers (`q.x.bits()`); built (build1.log ok) and re-dumped to `C:\src\knight-inspector\bundle\`
  (37 `s_NAME.poly`, plus `stages.txt` (names only, no header) and `origins.txt` (`STAGE START COUNT exact|approx NAME`, from the measured ranges, 46 lines)). This folder is the `--inspect` DIR.
  `tools/knight-inspector/prov*.py` still read float text from the old dump `C:\src\knight-inspector\polys\` (untouched).
- `pegasus/src/inspector.cone` WRITTEN (~560 lines) but NEVER COMPILED and NOT yet wired in. It has: InspectSpec, InspectInput, Inspector (attach, xrFrame, frame), parsePoly/finishModel/applyOrigins/rayPick/originOf,
  layers 1-5 (surface, wire, cage spheres, pieces, seams: boundary cyan + origin-change magenta), pick + label billboard (FaceCanvas text placed with CardArt.place), marks (JSON to spec.marks or DIR\marks, undo removes the file),
  stage stepping, `spec.demo` (scripted stroke, frames 20-60, for a headless test), XR buttons in `xrFrame`.
  Likely first-compile fixes: `Instant - Instant`, the `taken <-> stroke` swap, `match strokes.pop()`, f32 array literals in pieceColor, `String.from(&str)`, imports (add `import calendar use rfc3339;` and `Timestamp` to the `import time use` line in pegasus.cone),
  `FaceCanvas` and `CardArt.place` are private to cardart.cone (sources are one module, believed visible; `place` may need `pub`), `Mesh.plane(1, 1.)`, `model.tris.clone()`.

## To do, in order
1. Wire in (pegasus.cone + renderactor.cone):
   - pegasus.cone arg parse near line 328: `--inspect DIR`, `--inspect-stage NAME`, `--inspect-layers N`, `--inspect-marks DIR`, `--inspect-demo` -> InspectSpec; `var inspect = InspectSpec.none();` near line 243.
   - `inspW, inspR = stateSlot[InspectInput](InspectInput.none())` beside the other slots (~line 405); pass `inspect` and `inspR` to `Render(...)` (line ~497), add two params to `Render.init` (renderactor.cone ~1575) which does `core.inspect.attach(spec, reader)` when `spec.set`.
   - `RenderCore.inspect: Inspector` field at the END of the struct, and `Inspector.none()` as the last arg of `RenderCore.make` (renderactor.cone ~259-266).
   - In `drawWith`, right after `if refSpec.set {...drawReference}` (~line 1128): `if inspect.spec.set { inspect.frame(g, eyeOrShotEye, dir); }`, eye/dir = shot-view eye and normalised (look-eye) when `shot.len()>0 && self.view.set`, else `eye`, `ahead`.
   - In `finish` (~line 727) before `self.draw`: `inspect.xrFrame(&head.hand, plan.feet, &xrHands.hands)`; head.hand.from is relative to feet.
   - Main thread key loop (pegasus.cone ~545): on KEY_DOWN (not repeat), scancodes 30..34 -> counts[0..4], 35 -> counts[5], 48/79/17(N) -> counts[6], 47/80/5(B) -> counts[7], 29(Z) -> counts[8], 19(P) -> counts[9];
     `inp.drawing = mouseDown`; after any change `inspW.put(&inp)` (only when inspect.set).
2. Build: `powershell -File pegasus\build-w261.ps1` (below normal, ~2 min). Fix compile errors.
3. Write `pegasus\tools\knight-inspector\inspect-room.ddd` (floor, sun, arrivals at (0,0,0.8) facing (0,0,-1), as worlds\lamp.ddd without the lantern); the model anchor is (0,1.3,-1.2), 1.2 m tall.
4. Write the .bat files in `pegasus\tools\knight-inspector\`: inspect-laptop.bat (`pegasus --inspect C:\src\knight-inspector\bundle --inspect-marks C:\src\knight-inspector\marks --world inspect-room.ddd --no-audio`), inspect-headset.bat (same plus `--xr`), dump-stages.bat (PEGASUS_DUMP_POLY=bundle, `--steps 300 --world stages.ddd`).
5. Test: `--shot FILE --inspect bundle --inspect-stage final --inspect-layers 9 --world inspect-room.ddd` (one small screenshot), one with `--inspect-demo --inspect-layers 3` for marks (a JSON must appear in marks\), then `--checks` at 0.
6. Report to `C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\lane-w261-knight-inspector-report-2026-12-02.md` (what works, how to run, measures incl. the W261b provenance numbers above, new names, the per-face origin proposal, what's left; headset parts compiled-untested).
   New names so far: Inspector, InspectSpec, InspectInput, StageModel, OriginRange, InspectPick, MarkPoint, MarkStroke, Tok, parsePoly, stageNames, rayPick, originOf, applyOrigins, the `--inspect*` flags, PEGASUS_DUMP_POLY, dumpPoly, dumpPolyOn, PartBuilder.keepPieces/pieces.
   Per-face origin proposal for sculpt: a `List[u32]` origin channel on PolyMesh (one tag per face, set by a `tag(name)` call on the part builder, kept through join/subdivide/smooth), replacing the vertex-range guess.
   Pick cost: a linear scan of ~270k triangles, only when the ray changes; a BVH is left for later if the headset stutters.

## Learned
- Hooks block shell-run python that opens a file for writing; use the Edit tool for every change (Read or Write the file first).
