HANDOVER W636 (lane 6161, 24 Dec): conescript side DONE and tested; the loader, docs and acceptance runs are not started.
Design and corrections: C:\src\zz-lane-checkpoints\row-636-design.md (design item 8 is the loader; read the end section too).

DONE
- conescript compiles; conescript/test.ps1: 25/25 tests, leaf check ok. Import tests are in conescript/tests/files.cone (+ .out).
- Walls in understand and expand (designs, functions, values, a holder's numbers put into plain parts); an outside file's
  mistake is told at its own file and line with why it is walled; an imported holder is no arrival.
- Mutants (C:\src\zz-lanes\6161\mutant-walls.log, mutant-paths.log): Names.sees always true, and folderOf always "", each fail the tests.
- Not explained: "no part of that name is beside this loop" (a loop through parts behind a wall) holds no name, so gets no
  wall explanation. The brief says the message says so when the name is beyond the wall: fix if cheap.

NEW REQUIREMENTS from Browser architecture, who owns the brief (message of 24 Dec, after the brief; additions to acceptance 8)
1. The wall holds for local names too. A `let h` or a parameter `h` in an item's function is refused when any field `h`
   stands outside it (`clashes`, understand.cone ~2230). Beyond the wall this must not count. `clashes` already skips fields
   the line cannot see, but its second check, `placeNumber(&self.placeNames, name)`, is the whole world's: make it respect
   the wall (self.placeFields has slot and at per field). Two tests are asked for. Within one item, and between a world and
   its own pieces, the rule stays.
2. A fuller real case IN PLACE OF `marketplace-items`: branch `marketplace-lighthouses`, fae414cf, worktree
   C:\src\pegasus3d-wt-644 (only read from it). If it gives "there is no '...' to call" for a function that is there, that is
   a fault on master with its own row, W645 (`keepBeside`, expand.cone): say so in the report and go on.

NEXT, in order
1. Addition 1 above (test first, in files.cone beside importWalls).
2. Loader (design item 8): WorldSource folder->imports and place; read the closure with conescript.importsIn and importPlace
   (each place once, a log line per file read), add with WorldFiles.addAt(name, place, text); refuse visit/serve/edit/state file
   for a world with imports; a world opened by URL refuses '..' in image and preview names, and imports there get one plain
   message; remove the folder form (isFolder, readFolderSource, siblingOf's folder branch and the users listed in the design;
   pegasus/tools folder-test.ps1, world-folder-test.ps1, splitworld.py).
3. Docs (pegasus/doc/design/content-language.md, isolation.md, arrival.md, pegasus/doc/actors/loader.md).
4. Acceptance 1, 4, 6, 8, 9 with pegasus.exe (set PEGASUS_BROWSER_FILE to a scratch file in the lane folder). Note: on
   4a2ee3dd there was pegasus\worlds\island.ddd, no worlds\island\island.ddd; check what fae414cf has.

New public names: WorldFiles.addAt, importsIn, importPlace, normalPlace, placeFolder, placeName, placeKey, isFullUrl,
relativeFolder. (Several are pub only for the loader: make private what it does not use.)
The written form `import "p";` / `import NAME: "p";` is the brief's (Jon's, 24 Dec).

Judgement calls so far: a file's set is walled if any importer walls it; a single-thing file's top-level imports go inside the
thing; `WorldFiles.add` still merges files added without import; an outside design's mistake is told at its own line rather
than as "cannot be made from the design it copies"; reader tests went into files.cone to reuse its dumper.

---- lane 6169 (24 Dec) ---- (read this over the NEXT list above)
DONE since 6161
- BA addition 1: clashes() now asks `seen` of each place field (understand.cone); tests importLocals in conescript/tests/files.cone
  (failing before: C:\src\zz-lanes\6169\t1.log; passing: t4.log, 26/26 after merging master with W639).
- Loader (design item 8): worldfetch.cone sourceOf / hasImports / importsRefusal / goesUp, WorldSource{imports, files[].place};
  folder form removed (readFolderSource, readSourceNow, folderRefusal, siblingOf's folder branch, watchFolder). isFolder stays
  only to say "a folder: open the main file in it". loaderactor openWorld reads the closure after worldUses; pegasus.cone count,
  simactor edit refusal, pegasusserver refusal; '..' refused for web worlds (image names, card preview).
  Mutant renamed: import-workers-main-only. parser: a one-text world tells "imports cannot be fetched yet" once.
  Renamed importKey (was placeKey, clashed with partbuild); placeFolder, placeName private.
- pegasus and pegasusserver BUILD (build-peg.log, build-srv.log in C:\src\zz-lanes\6169). NOTHING has been run with pegasus.exe yet.

NEXT
1. Replace pegasus/tools/world-folder-test.ps1 (tests the removed folder form, will FAIL now; merge-checks picks it) with
   import-test.ps1, "# Covers: pegasuscore/src/worldfetch.cone": reuse its harness (Open-World, Same-World, Check, worldserve https);
   cover lodge main + 4 pieces, two in a subfolder (acceptance 6: 0 left out, same parts/keys/mesh hashes, opening times, shots with
   --shot); acceptance 1 (two worlds, a marketplace, one item 3 times, a shot each), 2, 4 (one "loader: imported" line per file),
   7, 8 (two main files in one folder), refusals (folder, --join, served, edit, worldState, https imports told once), the mutant.
2. Real case: C:\src\pegasus3d-wt-644 (read only; copy to scratch): pegasus/marketplace/{furniture.ddd,lighthouses.ddd,...},
   items each with try/try.ddd, pegasus/worlds/island.ddd (and worlds/island/). 0 problems, parts as today's one file.
3. Run pegasus/tools/drive-address-test.ps1, uses-test.ps1, manifest-test.ps1; meshhash + messages on three one-file worlds (acc. 9).
4. Docs: content-language.md, isolation.md, arrival.md, pegasus/doc/actors/loader.md (W615 entry at line ~109 is now false).
5. Cheap if possible: "no part of that name is beside this loop" gets no wall explanation.
6. Then quality-pass.md, merge-checks -Since master.
Watch: with imports only the main file is watched (judgement call).

---- lane 6176 (24 Dec) ---- (read this over the NEXT lists above)
DONE since 6169
- Branch lane-6176-code-a-world-brings-in-other-f = 6169's 0beda23c merged onto origin/master 2302fac4.
- pegasus/tools/import-test.ps1 replaces world-folder-test.ps1: acceptance 1, 2, 4, 6, 7, 8 and the refusals, all PASS
  (C:\src\zz-lanes\6176\import-test.log, run on the build before the loop-message commit). Acc 6: lodge cut in main + 4 pieces (2 in a
  subfolder), same keys and mesh hashes, 0 pixels differ (the shots share a warm cache: a cold one draws rocks before textures
  are baked), opening times in the log. Acc 8's real case: wt-644 copied to C:\src\zz-lanes\6176\real; island/island.ddd 272 parts,
  0 problems, 0 left out; all 27 try worlds 0 problems (tries-pre.txt, run with 6169's exe: rerun tries.ps1 -Exe with this tree's).
- A loop through parts beyond the wall says so (the old open item); conescript/test.ps1 26/26, leaves ok (ct.log; failing before: ct-loop-before.log).

NEXT
1. Rebuild (C:\src\zz-lanes\6176\build.ps1 through loaded-run) if build-peg.log / build-srv.log are older than 85e9b51f; rerun import-test.ps1
   and `pwsh -File C:\src\zz-lanes\6176\tries.ps1 -Exe C:\src\pegasus3d-wt-6176\pegasus\build\release\pegasus.exe` (its refus filter also matches the audio line: ignore).
2. Acc 9: tools\meshhash --dump on three one-file worlds (e.g. pegasus/worlds lodge.ddd, island.ddd, halfbroken.ddd, which tells problems),
   built at origin/master (temp worktree) and on this branch; outputs identical. Then pegasus/tools uses-test.ps1, manifest-test.ps1,
   drive-address-test.ps1. Set PEGASUS_BROWSER_FILE to a file in the lane folder.
3. Docs: pegasus/doc/actors/loader.md line ~110 (the W615 "a folder is one world" entry is false now: rewrite it as W636, naming import-test.ps1
   and mutant import-workers-main-only); content-language.md (new section after "A thing written only to be copied" W637: the written form,
   rules 1-9 of the brief, refusals); arrival.md "What exists today" (imports are read from disk before anything; not over https yet);
   isolation.md only if a sentence fits (it is about actors and data, not names: likely nothing; say so).
4. merge-checks -Since master (-List first), quality pass, result.json (checks, tests, left). Report BA additions and judgement calls
   (above and in row-636-design.md), and new public names (WorldFiles.addAt, importsIn, importPlace, normalPlace, importKey, isFullUrl,
   relativeFolder, sourceOf, hasImports, importsRefusal, goesUp; WorldSource.imports, WorldSourceFile.place).

---- lane 6180 (24 Dec) ---- (read this over everything above)
STATE: merged master (2d02aa6e), docs written, all acceptance run and merge-checks PASS at d7786f51 (report: C:\src\zz-lanes\6180\report.md;
result rows: C:\src\zz-lanes\6180\result-d7786f51.json; logs beside it). Then the quality check (C:\src\zz-lanes\6180\asks.json, 74 asks) ran and I
was fixing its list. The LAST COMMIT'S EDITS ARE NOT COMPILED OR TESTED:
- goesUp splits on '\' too (+ a line in worldfetchcheck.cone, run by pegasus --checks)
- playeractor says when a web world's preview goes up (check the Cone `else if ... { var got = await ... }` compiles)
- rule 7 moved: imports.cone `seenFrom` (new pub name; add it to pegasuscore/conescript export list only if needed), understand.cone pathFrom calls it
- worldfiles fileAt is a Dict (placeIds); lexer.cone uses Dict without an import, so none added
- files.cone importPieces also reads the files backwards (ask 17); files.out should not change

LEFT ON THE ASK LIST, then rebuild (C:\src\zz-lanes\6180\build.ps1), tests.ps1, mesh.ps1 (make C:\src\pegasus3d-wt-6180m again first:
git worktree add --detach origin/master; remove after), asmerge.ps1 (runs the three result.json test commands as the merge does), result.json:
- ask 43/44: drive "a rule in one piece reads a var in a neighbouring piece and follows it". Scratch C:\src\zz-lanes\6180\acc3 (w.ddd imports hearth, gauge).
  Tried and refused: set() on a number field (part fields only); keys/transition on a number (rotation/offset only); derive onto offset (field or tint only);
  `if` in a formula; a dotted field in at: or in transition(hearth.held.offset). NOT tried: `on(created/clicked, start(stepAnimator(grate, step: grow)))`
  with `fn grow(p: part, dt: duration) bool { set(p.fire, p.fire + 1); ... }` in one piece and `derive(lever.tint, hearth.grate.fire)` in the other
  (see worlds/gallery.state.ddd line 131), then a drive window with two shots. If that works, add to import-test.ps1; else say so in the report.
- ask 62: show the real case's island.ddd (272 parts) has the parts of a one-file form: join C:\src\zz-lanes\6180\real\pegasus\worlds\island\island.ddd
  by script (each import replaced by `folder NAME { file }`, or the thing itself for a one-thing file, imports first) and compare sorted mesh hashes
  (PEGASUS_MESH_HASHES=1; see Open-World in import-test.ps1).
- web '..' refusal has no driven test (ask list, rules): in import-test.ps1's https section add a world with textured(by: imageFile("../x.png"), ...) and look
  for "cannot name a file above its own folder" in the output.
- stale folder-form comments: pegasus/src/pegasus.cone:29-31, pegasuscore/src/worldimage.cone:216, loaderactor.cone:118.
- content-language.md says the working rules are kept "together in imports.cone", as does imports.cone's header: not true. Each is in one place:
  5 and 7 imports.cone; 6 worldfiles oneThing; 8 worldfetch sourceOf; 9 worldfiles wallsFrom (+ namedForFolder, within in imports.cone).
- isolation.md (a named design note, ask 33): add under "What exists today" that the walls between a world's files keep names apart only; an imported file runs as the world's own, no isolation of code.
- Answer in the report, not by change: design 3's per-file need tables (ask 16: composed instead); sounds (ask 22: no world file writes a sound's path; show by grep
  of the vocabulary); isFolder stays only to say "open the main file in it" (ask 25); HANDOVER*.md is left out of the merge; import in a loop refused (judgement call);
  firstSeen walks the table as findDesign beside it does, only when there are walls.
