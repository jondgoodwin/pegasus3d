# HANDOVER W706 (skeletons 1), from lane 6563

Brief: `C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-skeleton-1-joints-2026-12-29.md`.
**It changed at about 23:35, after lane 6563 started; re-read it** (item 2: the spine rule, nothing uses it; new acceptance: the horse skeleton).
Design (read it, its last section wins): `C:\src\zz-lane-checkpoints\row-W706-design.md`. Words: `3D Web\WI\skeletons-2026-12-29.md`.
Work process: `scripts\work\code.md`. Steps 1-5 are done (design checked by a fresh Sonnet agent); you are in step 6.
Coding rules for Cone: `Incubator\Skills\Coding in Cone.md`. The repo has no CLAUDE.md. A hook blocks scripted file writes: use Edit/Write.

## Done (first commit; NOT built or tested yet)
- `conescript\src\lexer.cone` `opensBlock`: `skeleton|joint|socket` lines open a `{` block (compared by text, no new reserved names).
- `conescript\src\parser.cone`: `pub fn isSkeletonWord`; `isKindWord` takes the three words when a name follows; new field `inside`
  (the holder's word); a `skeleton` under a plain part, material, light or arrival is told. The part's `kindWord` is the word's name number,
  and expand.cone copies `kindWord`, so templates and copies should carry the tree.

## Next
1. New file `conescript\src\skeleton.cone` (`mod conescript;`), free functions taking `c: &uni Checker` (as handlers.cone does). Data:
   `JointInfo{slot, skeleton slot, role code, limit code, axis x/y/z, from, to}` for joints (not sockets) and
   `PoseStepInfo{kind, joint index, axis x/y/z, at: Spot}`. Lists in `Checker` (add at the END of the struct and of its positional constructor in
   `newGrowing`, ~understand.cone 1440) and in `Understood` (~356; `newWorld` ~1429; `swapLists` ~1402).
2. understand.cone:
   - `Node` (~320): add `pub frame: usize = 0usize;`, set `node.frame = parent` in `place` (~2058; the only other `Node(` is 1218).
   - `contents` (~2894), before `checkKindWord`: if `line` and the text of `d.kindWord` is a skeleton word, check it in skeleton.cone,
     set `units` at slot, check children, return (keep the copy's `takeBack`/`claimed` steps at the function's end in mind).
     Tell: skeleton with options, make, fields, functions, not exactly one joint, non-joint child; joint outside skeleton/joint; socket outside a
     joint or holding anything; other parts inside them; duplicate joint/socket names in one skeleton (siblings are already told by `place`).
     `at:` three fixed numbers (`self.value(item, Ty.Length, slot)` must give `Val.Num`; first refuse `readsChange(e, true)`), stored in
     `options[OPT_AT]` as `Val.Tuple` so `worldimage.placesOf` reads it. Unit options follow `optionsOf(Kind.Group, scaleName)`
     (~874; rotation param type is `Ty.Rotation`). Socket `rotation:` fixed. Joint has no rotation (told). `role:` a one-name Path among
     leg arm neck head tail wing (told with the list). `limits:` a Call `hinge(about:, from:, to:)` / `ball(within:)` (angles `Ty.Angle`).
   - The option loop (~3040, `while line && i < d.options.len()`), BEFORE the `label == N_VAR` / formula branches:
     `at:` with an `Expr.Path` that reaches a joint/socket (part, folder, light only) sets `nodes[slot].frame`, `given[OPT_AT]`;
     `skeleton:` (Shape or Group part, not folder) sets frame = skeleton slot; `pose:` read after the loop (needs `skeleton:`).
     With `skeleton:`, `at:`/`rotation:` are told (and their derives from `derivesFrom` killed).
     Lookup: first name by `self.partRead(name, at, slot)` (~4141), then `childNamed` (~4082); inside a skeleton search all descendants
     for the last name (`bones.X`, no full paths). Fall through to the old handling when no skeleton/joint is met. Target slot above the
     part's slot: told "written after this".
   - `pose:`: `Expr.Call` turn(...) or `Expr.Items` list of them (parser.cone ~62-140); args: positional joint path, `by:`, `about:` (nonzero
     fixed tuple, `Ty.Pure`). Joint must be of this skeleton. A second `pose:` for one skeleton: told naming both file and line
     (`self.names.lineOf(spot)`). Each `by:` -> `self.addDerive(Target(P_POSE, stepIndex), expr, at, slot)`.
   - `P_POSE = 1031u32` (beside `P_LUX` = 1030, ~195). `addDerive` (~5381): want `Ty.Angle`, `owner = slot` (index is a step, not a slot).
     Name it in the cycle message (~8902) and the print (~9916).
   - Frame dependencies: ~9780 (`alive`: dead frame kills the part) and ~9793 (`deps` push frame for `order`).
3. pegasuscore:
   - New `pose.cone` (the only file that knows steps): `PoseData{joints, steps}` as a field of `Behaviour` (behaviour.cone; `Behaviour(...)`
     is built at worldimage.cone ~1132, look for other constructors: guidebrowser build.cone, checks). Runtime `Poses`: `set(step, amount)`
     marks the skeleton changed; `apply(slots: &uni Slots)` per changed skeleton composes `q = Quat.angleAxis(amount, axis) * q` per joint
     in step order, then holds limits and calls `slots.setTurn(jointSlot, q)`. hinge: sum of amount*(axis . hinge) unwrapped, clamped
     [from,to], about the hinge axis. ball: if all the joint's steps lie on one line, sum signed angles clamped to ±within (no wrap snap);
     else compose and clamp the total angle. `jointSlots()` for movable.
   - simrules.cone: apply at the end of `deriveFor` (~2299); in `derivePass` accept P_POSE in the condition at ~2327 and call `set` (~2348);
     `findMovable` ~1129 and `placedByFormula` ~1155 must mark the pose joints' SLOTS (not the step index). That gives kinematic bodies,
     server-to-client part sync, and client parts awaiting their place.
   - A client of a shared world: a pose derive that reads `me`/a client field runs on the client only and stays at rest (`placeOf` shows the
     server's places): print one log line saying so. Other poses run on the server and reach clients as part placements (existing partsync).
   - worldimage.cone: use `nodes[s].frame` for `SlotFrame.parent` (~1013), `fillImage` places/ImagePart parent/`formulaPlaced` (~872),
     light and look parts (~639, ~731), arrivals feet unchanged. `pathOf` stays textual. Also worldlint.cone ~189 and worldedit.cone ~369
     (`frameOf(s, w.nodes[slot].parent)`); look at worldedit ~240-260 for what dragging a part with `at: bones.x` does (should refuse, not
     overwrite). `namedstore` paths follow `SlotFrame.parent`; that is fine.
4. Tests: `conescript\tests\skeletons.cone` + `.out` (see changes.cone for the form; example accepted, each telling by file and line);
   Sim checks (see `pegasuscore\src\simrulescheck.cone` ~965 for how checks are written and run): chain of 3 turned joints within 0.1 mm of a
   hand-worked socket, limit holds, two turns add in order. Horse test world from `C:\src\procgen\motion\rig\gen\horse.rig` (read only;
   format: `chain NAME KIND parent=CHAIN[@bone]`, default the last bone, -1 the last; bone offsets from the bone before in the chain, a
   chain's first from the parent bone; `mirror` negates x): pelvis top at (0, 1.56, 0.72), forelegs on withers, hind legs and tail on pelvis,
   names made unique; rest places within 1 mm; turning `back` moves only what is beyond it. Also test: a part called `ball`; a skeleton in a template
   copied twice; `at: walker.bones.rightGrip`.
5. `pegasus\worlds\joints.ddd` (new form): three-joint arm, stiff piece on each (`at: bones.x`), a `part ..., skeleton: bones, pose: [...]`,
   swinging, lantern on a socket, elbow hinge stopping at its limit. Pictures at three moments (see `pegasus\tools\shot-test.ps1`,
   `around-shot.ps1`), looked at. `worldlint` it, start a `pegasusserver` on it. Set PEGASUS_BROWSER_FILE to a file in your lane folder.
6. Notes: `pegasus\doc\design\content-language.md` (words and rules), `pegasus\doc\actors\sim.md` (where a pose is worked out, and why).
7. `tools\merge-checks.ps1 -Since master -List`, run what it picks (builds through loaded-run.ps1); conescript tests are `conescript\test.ps1`.
   Quality pass, then land.

## Judgement calls so far (for the report)
- Words are read as words only where they mean something; `skeleton` allowed only under world/folder/template (and imported file tops).
- Joint/socket names unique within a skeleton; `bones.X` finds X at any depth; no full paths. Socket rotation fixed.
- A hinge counts a turn about another axis by the cosine between the axes (a perpendicular turn does nothing).
