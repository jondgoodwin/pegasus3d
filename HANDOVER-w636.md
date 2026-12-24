HANDOVER W636 (lane 6159): conescript side written, not yet compiling cleanly or tested. Context budget reached.
Design and corrections: C:\src\zz-lane-checkpoints\row-636-design.md (read its end section "Corrections after the design check").

DONE (in this branch)
- conescript\src\imports.cone (new): importsIn, importPlace, normalPlace, placeFolder, placeName, placeKey, isFullUrl, relativeFolder.
- parser.cone: `import "p";` / `import NAME: "p";` lines (PartDecl.importPath, kindWord N_HOLDER); refused in loops; parse() drops them with a message.
- worldfiles.cone: addAt(name, place, text), finishPlaced (compose, walls, per-file folders, rule order, wall explanation, onceEach).
- lexer.cone Names: walls/wallFiles/folders, sees(), folderOf(). expand.cone: cloneDecl keeps importPath; isPaint takes holders.
- understand.cone: wall in the lookups and player fields; holders transparent to arrivals; pathFrom() for imageFile, portal to:, preview:.
- builder.cone imageNameOk allows '..'; imagecheck.cone updated.

NEXT, in order
1. Build/test: pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane <N> -LrCores 2 pwsh -NoProfile -File conescript/test.ps1
   First build stopped on one duplicate name (`visit`, now `visitImports`); log C:\src\zz-lanes\6159\conescript-first-build.log. Expect more errors.
2. Write conescript\tests\imports.cone + .out (model files.cone): acceptance 2, 3, 4, 5, 7, ring, imported world, URL, two names, arrivals
   in a piece, rule order against the same text in one file, two copies of an item. Mutant runs: sees() always true; folderOf() "".
3. Walls still missing in expand.cone (design item 5): findDesign's first path segment, fnInReach/onlyBelow, Reach/onlyHeld, plainParts
   `lines`, `each X.parts`. Without them a walled file can still copy its importer's designs and read its values.
4. Loader (design item 8): WorldSource folder->imports and place; read the closure with importsIn (each place once, a log line each);
   refuse visit/serve/edit/state file; URL world refuses '..' in image and preview names; remove the folder form (isFolder,
   readFolderSource, siblingOf's branch and users listed in the design; folder-test.ps1, world-folder-test.ps1, splitworld.py).
5. Docs (content-language.md, isolation.md, arrival.md, loader.md), then acceptance 1, 4, 6, 8, 9 with pegasus.exe
   (set PEGASUS_BROWSER_FILE to a scratch file in the lane folder).
   Note: Island's 4a2ee3dd (C:\src\pegasus3d-wt-642, read only) has pegasus\marketplace\ and pegasus\worlds\island.ddd only; there is no
   worlds\island\island.ddd as the brief says.

New public names: WorldFiles.addAt, importsIn, importPlace, normalPlace, placeFolder, placeName, placeKey, isFullUrl, relativeFolder.
(Several are pub only for the loader: make private what it does not use.)
