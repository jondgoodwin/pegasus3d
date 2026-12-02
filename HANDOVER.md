# W261 knight inspector: HANDOVER (2 Dec ~03:30). Investigation done, one tool written, no Cone code yet, nothing built.

## Blocker and compiler
- `C:\src\cone-wt-3dweb-compiler` is too old (congo refuses `reaches`). `C:\src\cone` master is too new (netmsg 847f35332 broke
  pegasuscore). The coordinator is building `C:\src\cone-wt-3dweb-dec1` (Cone 12f5b1081). When
  `C:\src\cone-wt-3dweb-dec1\build\x64-release\conec.exe` exists, edit `pegasus\build-w261.ps1`: set `$pk` and the CONEC and CONESTD
  paths to that tree (its own `tools\congo\congo.py`). Stop and delete `C:\src\cone-pkgs-w261` (my git-archive of old packages, now unused).
  Build at below-normal priority (the script does). No full suite before 11:00.

## What I learned (route and reasons)
- The knight is `fn knightMesh() shape` in knight5.ddd, a straight run of `let NAME = sculpt call(...)` statements at 6-space indent
  (stages: lowerHalf upperHalf faceHalf lower upper face neckRaw headRaw pipes bandOnly bodyRest bandCut body sheets welded closed
  sheetsTrim parts bridge1 bridge2 head baseTurned turned facetR facetL relaxed browed eyeR eyeL earCage earR earL maneCage maneM
  maneRoofR maneCut, then the nostril loop on `var whole` and the final `joinMeshes([whole, eyeR, eyeL, earR, earL, maneCut, turned])`).
  Cage stages (control points): *Half, *Raw, *Cage (sweepMesh outputs, before subdividePinned/subdivide).
- Written: `pegasus\tools\knight-inspector\make-stages.py SRC OUT.ddd [stages.txt]` makes a world with one part `s_<stage>` per stage
  (the function body cut after that statement) plus `s_final`, no public sculpt change. Stage order list goes to stages.txt. Not yet run
  after my last fix (the `face` stage sits at 12-space indent; regex now handles it). Run it, then check the world builds.
- A shape is `List[PolyMesh]` (pieces, quads kept). `partbuild\src\builder.cone` `shapeInto` reads `pieces`, then triangulates and
  welds (quads lost). Hook plan: add field `pub pieces: List[PolyMesh]` to `PartBuilder` (struct line 147, one constructor at line
  179), filled in `shapeInto` only when env `PEGASUS_DUMP_POLY` is set. In `pegasuscore\src\loaderactor.cone` (beside
  `dumpStl(leaf[slot], &p.mesh)`, ~line 217) write `FOLDER\<part name>.poly`, a plain text file: per piece, `piece N`, vertex count and
  positions, face count and each face's vertex indices (use `faceVertices(f)`). Part name is `leaf[slot]`. PolyMesh API:
  positions, faceCount, faceVertices, polyEdges (render package, wireframe indices), isBoundaryEdge.
- Show: Render-local like W189's `referencestl.cone` (`drawReference` in `renderactor.cone` ~line 1079; `g.list.add(mesh, material, place)`;
  `g.renderer.addMesh`, `addPbrMaterial` (emissive for flat layer colours), `g.renderer.addLines(positions, indices)` and
  `g.list.addLines(mesh, model, color)` for wireframe/seams). Add `--inspect FOLDER` (parse in pegasus.cone near `--reference-stl`, line ~328)
  and an `inspector.cone` module. Control points: a small uvSphere mesh added with `list.add` at each cage vertex (scale in the model matrix).
  Seams: boundary edges of each piece, plus edges whose two faces are of different pieces/stages.
- Picking: existing `rayPlaced` is box-based only, so mesh picking is new CPU code in the inspector (ray vs triangles of the shown stage).
  Mouse ray: from the eye and look in `drawWith`; controller ray: `xrHands` (hands aim, `hit`, `beam`); labels need text drawing:
  none found yet (check `cardart.cone` / `cardart` for a text-to-texture path); fallback is to print the label to the log and write it into the marks file.
- Keys: the main thread pumps SDL to Player (pegasus.cone); Render is an actor, so inspector keys need a small state channel
  (`StateWriter` like `rays: StateWriter[HandRay]`). Controller button: see `xrhands.cone` buttons (only triggers seen so far).
- Provenance (key assumption): sculpt calls give no per-face source name. Honest v1: the final shape's pieces are exact (whole, eyeR,
  eyeL, earR, earL, maneCut, turned). Inside `whole`, join keeps vertex order (`parts = joinMeshes([body, face, sheetsTrim])`, offsets
  nB, nR, nS), so a vertex index prefix can be traced stage to stage when the vertex count only grows; check empirically by comparing the
  dumped stage files (prefix positions close). Smooth/flatten/displace move vertices, so say "approximate". No new public sculpt name is
  needed for this; an exact answer would need a per-face origin channel in sculpt (a proposal for 3D Web, not added).
- Marks: JSON files under `C:\src\knight-inspector\marks\` (folder exists), one per stroke: points (x,y,z in model mm), timestamp, element names passed.

## Left (all of it)
Build env, hook, stage run and dump, `inspector.cone` (layers, picking, labels, marks, stepping), a .bat to run
(`pegasus --inspect C:\src\knight-inspector\bundle --world C:\src\knight-inspector\stages.ddd`), the report at
`Incubator\3D Web\Sessions\lane-w261-knight-inspector-report-2026-12-02.md`. Deadline 10:30 EST.
Committed so far: make-stages.py, build-w261.ps1, this note. `C:\src\knight-inspector\{stages.ddd,stages.txt,marks\}` is scratch output.
