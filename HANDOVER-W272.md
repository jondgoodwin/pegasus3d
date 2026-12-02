# W272 HANDOVER (2 Dec 2026, 08:05 EST): setup and code reading done; NO code written, no build finished

Worktree `C:\src\pegasus3d-wt-w272`, branch `w272-select-place` = 03c7cc5 (W255 WIP) + merge of `w265-input-mapping` (4e0502b; merged with no conflict).
Scratch `C:\src\zz-w272`. Build script: `C:\src\zz-w272\build.ps1 [pegasus|pegasusserver]` (compiler `cone-wt-3dweb-dec1`, BelowNormal; writes
`build-<pkg>.out/.err/.done` there). Start it detached (`powershell -NoProfile -File ...`), watch for `.done`. A first build of the merge ran 08:00-08:05 and I
killed it still compiling (it had reached the conescript package): conescript, pegasus, pegasusserver are UNBUILT. W265's tree built with the same compiler.
Briefs read (W255, W256, W265 report, builder-tools 2.12/5.1/5.2): do not re-read; the facts needed are here.
Old notes in the tree: root `HANDOVER.md` (W265's) and `build\HANDOVER.md` (W255's).

## Facts from reading the code
- Shell `pegasus\src\pegasus.cone` `runBrowser`: `--world FILE` exists; add `--edit` beside it (flag parse ~l.254-360; the "unknown argument" message must name it). The window loop (~l.540)
  builds `InputSample` (`.pressed`, `.down`, `.levels` key bits via `deviceLevelBit(scancodeSignal(scancode))`) then `player.input(sample)`. `--press-part STEP,PATH`: `Player.script` -> `Sim.actAtPart(name, eye, ns)`.
- Player (`playeractor.cone`): `input()` ~l.705 uses W265's `InputMap` (`inputMap.out`, `intentsOf`, `stackText`, `currentMode`, `modeName`, `setMode`; Tab toggles Using/Building; in Building W gives
  `build.gizmo.move`, E `build.gizmo.rotate`; `inputMap.last`/`lastSeq`). `press()` sends `Action(VERB_PRESS, NO_PART, from, along, atNs, ORIGIN_PERSON)` to Sim, whose `admit` picks (`Sim.pick(from, along, madeNs)`).
  The eye and look come from `drawn.newest()` (eye, yaw, pitch, displayNs). Esc is the window's quit: use another key and say so.
- Sim (`pegasuscore\src\simactor.cone`): `SimPart{id,name (dotted path "pieces.whiteRook"),key,material,look,placement,slot}`; a part stands at `placeOf(p)` = `rules.slots.place(p.slot)` when `p.slot < rules.slots.count()`.
  `Slots` (`simslots.cone`): place = parent's frame * (`at` + offset, turn); `setOffset(slot, v)`, `setTurn(slot, q)` mark dirty, `refresh()`; `atOf`, `parentOf`, `place`, `worldPoint`, `turnOf`, `offsetOf`.
  Picks and the picture use `placeOf`, so after `setOffset`/`setTurn` they follow (W256's A4 and A5 look true). "Sim told" = new offset = newAt - atOf(slot) (check that `refresh` runs each step).
  Sim -> Player goes through `BrowserSink` (`pegasuscore.cone` l.69, an `actor trait`, Player implements it): add e.g. `picked(zone, part, path, hit)` for the label.
- The reading: `worldimage.cone` `readImageWith` does `var names = Names.standard(); var vocab = vocabulary(&mut names); read(text, names, vocab)`: copy it to get a `Reading` for `origin`.
  `ImagePart.slot` = index into `reading.understood.nodes` = Sim's slot; `pathOf(w, slot)` (private, same package) is the dotted path; `placesOf(w, &mut problems)` gives each slot's `Placed{at, turn}`;
  a calculated `at:` is `!writtenOut(&w.units[slot].options[OPT_AT])` (private fn): refuse it. Rotation: option `rotation:` with `rotation(180 deg)` or `rotation(92.8 deg, about: (x,y,z))` (chess.ddd, `conescript-manual\chess-1.html`); refuse one with `about:`.
- Loader (`loaderactor.cone`): `openWorld` l.461 reads the file with `fetcher.text`, adds used files with `designFilesOf` + `resolveUrl` + `withDesign(text, design, stem)`, then `self.begin(...)`. It keeps no world text field. Add a `pub async fn edit(...)` that re-reads the
  file from disk each time (find `readWorldNow`'s home with grep), joins used files the same way, reads, outlines, finds the part by PATH (never a saved slot), `origin()`, splices, `spliceRefusal(was, wasProblems, now, nowProblems, &splice, FILE_RENDERING)`,
  writes a temp file and renames, tells Sim; time each phase with `Instant.now()`.
- W255 API (`conescript\src\outline.cone`): `outline(src, FILE_RENDERING)`, `o.marks[i].{kind,name,parent,start,end}`, `o.childOf(mark, MarkKind.X, name)`, `o.firstByte(i)`, `o.pastByte(i)`,
  `origin(&reading, &o, slot) Option[Origin{part, how: Written.Own|Loop|Design|UsedFile, via, file, line, column}]`, `replaceValue(src, &o, firstMark, lastMark, "text")`, `addOption(src, &o, partMark, "rotation", "rotation(30 deg)") Option[Splice]`,
  `applySplice(src, &splice)`, `spliceRefusal(...) Option[String]` (None = allowed). The children of an `at:` Tuple are `Number, Unit, Number, Unit, Negative, Unit` in order (a bare number has no Unit; a negative is ONE `Negative` mark, replace it whole).
  Replace only the coordinates that change (x and z on the ground) so y stays byte for byte. `conescript\tests\splice.cone` shows every use. A used file's text is appended after the world's, so an Own part's byte offsets are the file's own: splice the file bytes with the same `Splice` after checking `removed` matches.
- Palette = parts with `inWorld: false` (find `Part` marks whose Head has a `PartOption` named `inWorld`, as `origin()` does; path from the marks' names up `parent`). A copy line: `part NAME: path.to.design, at: (x, y, z)` (first.ddd `part whiteRook: chess.rook, at: (0, 0, 0)`).
  Place: anchor = last Own non-loop part line with an `at:`; insert a new line after the end of its block (same indent and line ending); the new `at` is in the anchor's PARENT's frame (invert the parent's world place); name = design's last name + a number unused among siblings.
  A new part must exist in Sim: easiest honest route is a Sim message that declares it (`declareParts`, `parts.push(SimPart(...))`, a slot beyond `frames`), or if that is more than a round or two, write the file and say the part shows on the next open, and prove the file side. Report which.
- `pegasus\worlds\room.ddd` not written: ~40 copies of ~5 box designs (`inWorld: false`) in a furnishings group, with comments, one continued line, one `each` part, one copied design with children, one calculated `at:`; it must also `--shot`.
- Tests: `--checks` (pegasus.cone ~l.381-400) calls `checkInputMap(mutantIs("..."))` etc.; add `checkWorldEdit(...)` the same way, each mutant via `PEGASUS_MUTANT=name` must exit 1. Template: `pegasus\src\inputcheck.cone` (any new file under `src` is built).

## Left (all of it)
1. Build pegasus and pegasusserver; `conescript\test.ps1` (19 passed at 591ad34); `pegasus.exe --checks`; time splice+check; commit.
2. W256: `--edit`; grab and drag on the level plane (PoC may call Sim's setOffset each poll); release writes the `at:` splice; 100 ms gate on room.ddd (over: stop and report).
3-7. As the brief: building mode wiring (`inputMap.currentMode()`), select with label, rotate, palette and place, refusals; the five tests with mutants; `--shot` evidence; report to
   `C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\lane-w272-select-place-report-2026-12-02.md`; edit only the Status cell of row W272 in `...\3D Web\lane-queue.md` (start `review — `).
Nothing pushed or merged. No process of mine is running.
