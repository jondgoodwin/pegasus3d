# HANDOVER: W613 step 1a, after the six orders (head before this note: 566a8a5f)

Brief: C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-world-files-1-order-2026-12-23.md
Design: C:\Users\jondg\MyDrive\Incubator\3D Web\WI\world-files-arriving-2026-12-23.md
Lane setup: conescript only, no push, touch no other worktree; build and test with
`pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrCores 4 <command>`; scratch in C:\src\zz-lanes\w613a.
No separate review agent. Reports under 300 words, numbers and head commit. Commit messages end
`Co-Authored-By: Claude Code <noreply@anthropic.com>`.

## Done
- 5e1e73ba: a copy finds a material or function kept beside its model in a holder not in the world (expand.cone `keepWanted`).
- 566a8a5f: `WorldFiles` (make, add, finish) in conescript/src/worldfiles.cone; uses collector in src/files.cone; "below" is
  per file (`notYet` in expand.cone, `arrival`/`meant` in understand.cone); FILE_STATE = 0xFFFFFFFF. tests/files.cone.
- Suite 24 passed, 0 failed, test.ps1 exit 0 (C:\src\zz-lanes\w613a\suite.log).
- One test only: `C:\src\zz-lanes\w613a\test.ps1 files`.

## Stopped 23 Dec after item 3: an order differs
- Items 1-3 done and committed. Items 4-7 and the kit mend's questions are not started.
- Animators of rules written inside parts of two different files fire in the order the files arrived, not the one-file
  order: orders 02, 20 and 21 of six differ. Test: C:\src\zz-lanes\w613a\files.inparts.cone (fn inParts), log probe.log.
  `merged` sorts only outermost rules by file name and place; rules inside parts follow their part's going-through order.
- `usesDecl`/`usesFn` in src/files.cone now come from the need records (`needs()`).

## The list as given (1-3 done)
1. Who waits for whom, first: for each declaration a record of what it still waits for and who waits for it, so an arrival
   looks only at what waited for the names it brought. Add a count of declarations looked at, and a test with many files
   showing it grows with what was waiting, not with everything already in.
2. Record needs at inner levels too (brief points 3 and 4); outermost declarations still go through whole.
3. Harder six-order test: add to the three files a formula reading a field in another file, a zone with a rule on it, and an
   animation; compare those too.
4. Refusals: same outermost name in two files, two worlds, or none, each naming the files, with lines for the names. File
   names and lines in every message, second line numbers included.
5. Two files that need each other; a name that never comes; the parse count.
6. The lodge cut into at least four files, ten shuffled orders (same 153 parts, no problems).
7. The whole conescript suite.
In the report, the kit mend: does adding the holder to the world as a group change the parts, or their number, of any
existing world (pegasus\worlds, guidebrowser\worlds) with something marked `inWorld: false`? If it does, find a way that
keeps the holder findable without putting it in the world (brief point 9). Say what happens to shapes and fields beside a
model: if a copy can't find those either, mend them the same way or say why not.
"An unrecognised word waiting until `finish` is fine for this job."

## What I learned
- `goThrough` rescans every item at each add (`waits` is linear over items too); `group` is Tarjan over ready items. Replace
  with a name -> waiters table; a name can be declared by several items; names below `known` are never waited for.
- Items are outermost only; `uses` subtracts every name declared anywhere inside the item, which can drop a real edge.
- The dump in tests/files.cone covers parts (make, options, solid), fields, `moves` click rules and problems. Not derives,
  areas, `rules` (keys animators): add them for step 3. Its vocabulary is only box(w,h,d) and matte(number).
- `set` in a rule takes a part or None (or a player field), not a bool: the test's `lit` is a part field.
- Rules (behaviors) are sorted by file name then place in `merged`; fields and parts follow going-through order.
- Two worlds: the first is silently used now. No world: refused without file names. `showProblemsIn` knows only two files;
  `fileNames` in WorldFiles has no public accessor. Messages with a second line number include expand.cone `refuseLate` and
  understand.cone `tellShadows`.
- Kit mend, not measured on real worlds: a node is added only where a copied design lies under a marked holder and names a
  `material` (or folder of them) or function kept beside it. Old-form materials, shapes and fields beside a model are not
  kept; whether a copy can find those has not been tried.
- `.ddd` files with `inWorld: false`: pegasus\worlds chess, gallery, island, pamela, pamela-night, room, stress;
  guidebrowser\worlds board; pegasus\tools\fixtures first, maths, portala. Compare part paths before and after on these.
- Hooks block `sed -i`, write-mode `open()` and some words in heredocs; use Edit/Write.
- names-check: C:\src\factory\tools\names-check.ps1 (reported 0 added). merge-checks: left to the merge.
