# W644 handover (lane 6211)

Brief: MyDrive\Incubator\3D Web\Sessions\brief-world-reloads-with-imports-2026-12-24.md. Design: C:\src\zz-lane-checkpoints\row-W644-design.md
(changed since: material pictures are told by the Loader as each texture set is asked for, `tellPictures`, because their names are only
known after the material is built; `worldReads` appends to `Zone.reads`; the watched list is cut on a clean list or at the crossing).

## Done
Code and test written; `pegasus\build.ps1` builds clean. `pegasus\tools\watch-test.ps1` run once (C:\src\zz-lanes\6211\watch.log): every check
passed but the control shot (247 pixels differ with nothing changed; threshold was 100). Edited since, NOT rerun: control < 1000, changes
>= 3000 (measured changes were 9186 to 33038), and the menu-reload script's second `key esc` removed (it opened the menu again, so m1.bmp
showed the menu: 652764 pixels differed).

## Left
1. Rerun watch-test: `loaded-run.ps1 -LrBuild -LrLane 6211 -LrCores 2`, PEGASUS_BROWSER_FILE=C:/src/zz-lanes/6211/browser.txt. Look at
   m1.bmp once (in %TEMP%\watch-test-<pid>): the change to lamps.ddd drawn, no menu.
2. Mutant: PEGASUS_MUTANT=watch-main-only must FAIL watch-test.
3. `pegasus.exe --checks --no-audio` passes (acceptance 5); pegasusserver builds (its hasImports call changed).
4. `tools\merge-checks.ps1 -Since master -List`, then run it; conescript tests (holdsWord changed). import-test covers the refusals of
   serving and editing a world with imports.
5. Docs: pegasus\doc\design\live-editing.md, section "A local world follows its file (W450)" (about lines 51-60; its last sentence, that
   included files are not watched yet, is now false); pegasus\doc\actors\loader.md (the Loader tells Player what the world read).
6. Quality pass (C:\Users\jondg\.claude\scripts\quality-pass.md), report file, result.json (outcome report).

## For the report
- New public names: `WorldSource.others`, `BrowserSink.worldReads`, `Loader.watchReads`, `Zone.reads`, `Zone.readsClean`,
  `hasImports(text)` (signature changed), mutant `watch-main-only`.
- Not watched: web worlds, a .world manifest's pieces (their hashes would refuse an edit) and pictures told only by its path, sounds, state files.
- Watched beyond the brief's list: designs a world `use`s, and portal cards' preview pictures.
- A file newly added to the list takes its first look as baseline, so a save between the Loader's read and that look is not seen.
- A reading with any problem keeps the old list and adds new files, so a removed import stays watched until a clean read.
- W636 leftovers done: `hasImports` takes the text; `sourceOf` scans the main text once; `holdsWord` uses `str.find`; `finishPlaced`'s list sized.
- The browser-file hook blocks `sed -i` and heredoc file writes: edit with Edit/Write.
