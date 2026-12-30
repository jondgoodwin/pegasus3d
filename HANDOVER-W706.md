# HANDOVER W706 (skeletons 1), from lane 6569 (fourth builder; 6563, 6565, 6568 before)

Brief: `C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-skeleton-1-joints-2026-12-29.md`.
Design: `C:\src\zz-lane-checkpoints\row-W706-design.md` (its last section wins). Words: `3D Web\WI\skeletons-2026-12-29.md`.
Process: `scripts\work\code.md`, step 6. Branch `lane-6569-high-feature-skeletons-1-a-tre`, worktree `C:\src\pegasus3d-wt-6569`,
rebased on origin/master 258f3cbd (after W703; its one conflict, the mutant list in pegasus.cone, resolved).

## Done
- All the code (lanes before). `pegasus\build.ps1` builds (pre-W703 head; `C:\src\zz-lanes\6569\build1.log`).
- Design notes written: `content-language.md` ("Skeletons"), `sim.md` (design choice).
- Fixed: the horse check asked for `elbowF.L` (no such joint; now `elbowFL`, `stifleHL`); a folder's dotted `at:` is excused
  from "a folder has none" only where it names a joint (`namesSkeleton`, with a test).
- `test-conescript` passed (merge-checks, `...\6569\merge-checks\01-test-conescript.log`, head with that test).

## Failing: the next thing to fix
- `C:\src\zz-lanes\6569\checks-mutant.log` (build1's exe): EVERY line of `checkSkeleton` and `checkHorse` is WRONG, the
  first "a world with three skeletons is read". (Run with the mutant on, but reading is not mutated.) So the two check
  worlds in `simrulescheck.cone` do not read, or `refusedCount() > 0`, or slot names are not found. The checks never
  passed. I added a print of `image.problems` to both: build, run `--checks`, read the lines. (`material: stone` with a
  materials folder is what other check worlds write, so it is likely not that.)

## Then
1. Run `bash C:/src/zz-lanes/6569/run.sh all.log C:/src/zz-lanes/6569/all.ps1` with `run_in_background` and a timeout of
   7200000 (NOT a foreground call: it is stopped at 10 min). It does merge-checks, the mutant (the "two turns" line must
   fail), pictures at steps 30/90/270 (`shots\*.bmp`; look once: pieces joined, lantern in the grip, elbow held at 145 deg at
   270), worldlint and a server on `joints.ddd`. It needs the build of worldlint and server that merge-checks makes.
   It waits long for browser-turn (until 11:00 on 30 Dec); a whole run is about 30-40 min.
2. merge-checks stopped at `test-partbuild`: the `worldnoise` test printed an extra line, `build: displace: 1106 vertices
   took 81.6 ms (interpreted)` (partbuild `displace.cone` 49: told only above a time floor, so it is load, not this change).
   Run it again.
3. Quality pass (`scripts\quality-pass.md`), report, result.json (outcome report, with checks), `land.ps1 -Lane <N>`.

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
- Design line: nothing when no number changed (`Poses.apply` returns at `!any`); else the turned joints of changed
  skeletons; joints are no drawn parts, so `Sim.remember` keeps no history of them.

New public names: conescript `BONE_*`, `ROLE_NONE`, `LIMIT_*`, `STEP_TURN`, `JointInfo`, `PoseStepInfo`, `P_POSE`, `N_POSE`,
`Node.frame`, `Node.bone`, `Understood.joints`, `Understood.poseSteps`, `isSkeletonWord`; pegasuscore `PoseData`,
`PoseJoint`, `PoseStep`, `Poses`, `posesOf`, `Behaviour.poses`; mutant `pose-turns-reversed`.
