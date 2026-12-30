# HANDOVER W706 (skeletons 1), from lane 6568 (third builder; 6563 and 6565 before)

Brief: `C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-skeleton-1-joints-2026-12-29.md`.
Design: `C:\src\zz-lane-checkpoints\row-W706-design.md` (its last section wins). Words: `3D Web\WI\skeletons-2026-12-29.md`.
Process: `scripts\work\code.md`, step 6. Branch `lane-6568-high-feature-skeletons-1-a-tre`, worktree `C:\src\pegasus3d-wt-6568`.

## Done
- conescript side (lanes before). The `files`/`given` panic is fixed (`boneOf` met `N_HOLDER`); `files`, `given`,
  `skeletons` pass (`C:\src\zz-lanes\6568\cs2.log`; failing before: `cs1-before.log`).
- pegasuscore: new `pose.cone` (PoseData, PoseJoint, PoseStep, Poses, posesOf); `Behaviour.poses`; SimRules applies it after
  the derives, marks posed joints movable and formula-placed, and logs a pose that reads `me` in a shared world. Image,
  worldlint and worldedit measure places by `Node.frame`; worldedit refuses to drag a part hung from a joint.
- `simrulescheck.cone`: `checkSkeleton` (chain, hinge, ball, two turns, a var) and `checkHorse` (43 joints from horse.rig;
  generator `C:\src\zz-lanes\6568\horsegen.py`), both in `checkRules`. Mutant `PEGASUS_MUTANT=pose-turns-reversed`.
- `pegasus\worlds\joints.ddd` written, NOT yet opened.
- `pegasus\build.ps1` built clean (`C:\src\zz-lanes\6568\build1.log`), BEFORE `checkHorse` was appended to
  simrulescheck.cone: the horse check has never been compiled.

## Next
1. Build (browser-turn until 11:00 on 30 Dec: `sh C:/src/zz-lanes/6568/run.sh <log> <script.ps1>` wraps browser-turn and
   loaded-run), then `pegasus --checks --no-audio` from `pegasus\` (dot-source `pegasus\tools\testenv.ps1`, set
   PEGASUS_BROWSER_FILE, `Start-Process -NoNewWindow`). Then once with `PEGASUS_MUTANT=pose-turns-reversed`: the "two turns"
   line must fail (save both logs).
2. `joints.ddd`: pictures at three moments (`--world worlds/joints.ddd --shot F --shot-after N --no-audio`, N about 30, 150,
   400), small, look once: pieces joined, lantern in the grip, elbow stops at 145 deg by step 220. Adjust the camera if
   needed. `worldlint` it; start a `pegasusserver` on it.
3. Notes: `pegasus\doc\design\content-language.md` (the words and rules), `pegasus\doc\actors\sim.md` (where a pose is worked
   out, and why there: Sim, so a hat, a press and a wall know where the head is).
4. `tools\merge-checks.ps1 -Since master -List` picks: library tests conescript, partbuild; builds and --checks of guide,
   pegasus, server; scripts marketplace-test, pickmove-test, unbuilt-test, uses-test, values-test, tools\checkhashes.py,
   worldlint\test.ps1. Run the whole thing without `-List` through run.sh (a wrapper .ps1).
5. Quality pass, report, result.json (outcome report, with checks), land.ps1 -Lane <N>.

## Judgement calls so far (for the report)
- The words are words only where they mean something; `skeleton` only under world/folder/template.
- Joint/socket names unique within a skeleton; `bones.X` finds X at any depth; no full paths. Socket rotation fixed.
- `at:` on a joint or socket may be left out; a `let` or template value is allowed, a `var`/`calc`/clock is told.
- A part that follows a skeleton still takes `scale:`; `pose: []` is accepted.
- A hinge counts a turn about another axis by the cosine between the axes.
- A ball whose turns are all about one line adds the signed angles and clamps; else composes and clamps the total.
- Shared world: the server works out poses (places sync, as a formula's `at:` does); a pose reading `me` leaves the
  skeleton at rest and logs it.
- `SlotFrame.parent` is now the frame (joint), so names made from frames (the server's store, a loader message) spell a
  hung part through its joint; glide, click and tint "inside" follow the joint, as "hangs from it" means.

New public names: conescript `BONE_*`, `ROLE_NONE`, `LIMIT_*`, `STEP_TURN`, `JointInfo`, `PoseStepInfo`, `P_POSE`, `N_POSE`,
`Node.frame`, `Node.bone`, `Understood.joints`, `Understood.poseSteps`; pegasuscore `PoseData`, `PoseJoint`, `PoseStep`,
`Poses`, `posesOf`, `Behaviour.poses`.
