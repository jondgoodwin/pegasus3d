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
