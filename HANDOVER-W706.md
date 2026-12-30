# HANDOVER W706 (skeletons 1), from lane 6565 (second builder; 6563 was first)

Brief: `C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-skeleton-1-joints-2026-12-29.md` (the 23:35 version: spine rule, horse check).
Design (read it, its last section wins): `C:\src\zz-lane-checkpoints\row-W706-design.md`. Words: `3D Web\WI\skeletons-2026-12-29.md`.
Work process: `scripts\work\code.md`, step 6. Coding rules: `Incubator\Skills\Coding in Cone.md`. No CLAUDE.md in the repo.

## Done
- conescript: lexer (`opensBlock`; new standard name `N_POSE`), parser (words; skeleton under a plain part told), **new `src\skeleton.cone`**
  (public: `BONE_*`, `ROLE_NONE`, `LIMIT_*`, `STEP_TURN`, `JointInfo`, `PoseStepInfo`; no `mod` line, as handlers.cone), `understand.cone`
  (`Node.frame`, `Node.bone`, `Understood.joints`/`poseSteps`, `P_POSE`, `at: bones.x`, `skeleton:`, `pose:`, order/alive by frame,
  folder with `at: bones.x` allowed), `expand.cone` (`pose:` follows changing names as `at:` does; a path into a skeleton is not refused).
- `conescript\tests\skeletons.cone` + `.out`: **passes** (brief's example, two copies of a template, outside path, every telling by line).
  The proof-first run of it on master was not made (it cannot compile there: `Understood.joints` is new).

## Next
0. **`conescript\test.ps1`: 34 pass, `files` and `given` panic** (last log `C:\src\zz-lanes\6565\cs-test.log`; `given`'s trace:
   worldfiles.cone:1296 finishPlaced -> judge.cone:65 readParts). Run those two alone to get the panic message. Suspects, not checked:
   the new standard name `N_POSE` = 262 (something may assume the count or number names of its own from 262), the two new fields of
   `Checker`/`Since`/`Understood` in a second reading, or `rewind`.
1. pegasuscore (nothing done): new `pose.cone` (the only file that knows steps): `PoseData{joints, steps}` as a field of `Behaviour`
   (behaviour.cone; built at worldimage.cone ~1132, `none()`, and twice in simrulescheck.cone ~38/~67). Runtime `Poses`: `set(step, amount)`
   marks the skeleton changed; `apply(slots)` per changed skeleton composes `q = Quat.angleAxis(amount, axis) * q` per joint in step order,
   then holds limits and calls `slots.setTurn(jointSlot, q)`. Normalise axes here (conescript keeps them as written, nonzero). hinge: sum of
   amount*(axis . hinge) unwrapped, clamped [from,to], turn about the hinge axis. ball (`to` = within): if all the joint's steps lie on one
   line, sum signed angles clamped to +-within; else compose and clamp the total angle. `jointSlots()` for movable.
   - simrules.cone: apply at the end of `deriveFor` (~2299); `derivePass` accept P_POSE in the condition at ~2327 and call `set` (~2347);
     `findMovable` ~1129 and `placedByFormula` ~1155 must mark the pose joints' SLOTS (the derive's index is a STEP, not a slot: check every
     `.index` use of a DeriveDecl). P_POSE must be imported in pegasuscore.cone ~72.
   - A shared world: a pose derive that reads `me`/a client field runs on the client only and stays at rest: print one log line saying so.
     In a `pointed` world a formula written in the world file that reads nothing of the client is refused like any shared value (understand's S5 check).
   - worldimage.cone: `w.nodes[s].frame` for `SlotFrame.parent` (~1013), `fillImage` places/ImagePart parent/`formulaPlaced` (~872),
     light and look parts (~639, ~731). `pathOf` stays on `parent`. Also worldlint.cone ~189 and worldedit.cone ~369
     (`frameOf(s, w.nodes[slot].parent)`); worldedit ~240-260: dragging a part with `at: bones.x` should refuse, not overwrite.
2. Sim checks (form: simrulescheck.cone ~965): chain of 3 turned joints puts the socket within 0.1 mm of a hand-worked place; limit holds;
   two turns of one joint add up in order. Horse test world from `C:\src\procgen\motion\rig\gen\horse.rig` (read only; `chain NAME KIND
   parent=CHAIN[@bone]`, default the last bone; offsets from the bone before, a chain's first from the parent bone; `mirror` negates x):
   pelvis top at (0, 1.56, 0.72), forelegs on withers, hind legs and tail on pelvis, names made unique; rest places within 1 mm; turning `back`
   moves only what is beyond it.
3. `pegasus\worlds\joints.ddd`: three-joint arm, a stiff piece on each (`at: bones.x`), a `part ..., skeleton: bones, pose: [...]`, swinging,
   lantern on a socket, elbow hinge stopping at its limit. Pictures at three moments (`pegasus\tools\shot-test.ps1`, `around-shot.ps1`), looked
   at. `worldlint` it, start a `pegasusserver` on it. Set PEGASUS_BROWSER_FILE to a file in your lane folder.
4. Notes: `pegasus\doc\design\content-language.md` (words and rules), `pegasus\doc\actors\sim.md` (where a pose is worked out, and why).
5. `tools\merge-checks.ps1 -Since master -List`, run what it picks (builds through loaded-run.ps1). Quality pass, then land.

## Judgement calls so far (for the report)
- The words are words only where they mean something; `skeleton` only under world/folder/template (and imported file tops).
- Joint/socket names unique within a skeleton; `bones.X` finds X at any depth; no full paths. Socket rotation fixed.
- `at:` on a joint or socket may be left out (0, 0, 0), as on a part; a `let` or template value is allowed, a `var`/`calc`/clock is told.
- A part that follows a skeleton still takes `scale:` (the brief forbids only `at:`/`rotation:`); W708 should decide.
- `pose: []` is accepted and is no pose.
- A hinge is to count a turn about another axis by the cosine between the axes (a perpendicular turn does nothing).
