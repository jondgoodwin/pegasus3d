# W635 lane 6146 -> HANDOVER (successor of lane 6143)

Brief: Sessions/brief-browser-fixes-from-jons-walk-2026-12-24.md (A menu, B run, C walk jolt). **Part D is dropped**: Browser architecture (brief owner) said on 24 Dec it is a job of its own now and changed the brief; lane 6146 had not started it.
Worktree C:/src/pegasus3d-wt-6146, branch lane-6146-code-the-browser-fixes-from-jo, head 04e28033 (holds 6143's commits). Lane folder C:/src/zz-lanes/6146 (logs; sim/ has run.ps1 -Script -Log for a PEGASUS_XR_SIM run on pamela.ddd; a `done` line in the script does NOT quit pegasus, so leave it out; pp2.ps1 takes --panel-proof menu here|travel shots).
Set PEGASUS_BROWSER_FILE=C:/src/zz-lanes/6146/browser.txt before pegasus.exe. Every build/test through C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane <N> -LrCores 2.
zz-lanes/6146/build.ps1 builds pegasus and pegasusserver (run it from loaded-run); both are built at head 04e28033.

## Done (part A)
- Built clean; --checks exit 0 (checks-a.log); mutant beam-ignores-screens fails --checks, exit 1 (checks-a-mutant.log).
- Sim beam run (sim/beam.log, key.log, sheet.log): "xrsim: aim point" equals "xr: beam on a screen at" at menu tile, keyboard key, sheet field (0.00 mm apart); aim away says "beam on no screen".
- Pictures in Incubator\3D Web\Sessions\menu-m3-2026-12-24\: here.png, travel.png, beam-tile.png, beam-gold.png. The dot is about 3 px in a 1440x810 window (5 mm at 0.8 m, white in a dark ring), visible but small.
- Spelling: no "avourit" check still to grep once; strip name/address cut to c.w-112 so never reach the compass.
- Vulkan push-constant error (range [0,92] vs [0,80]) is on master's exe too (sim/pp-master-*.err): not ours.
- xrhands-test.ps1 got check 4 (menu Reload in a shared world; wantChecks 11). NOT yet run.

## Done (part B), code and checks
- run speed check (netcheck.cone checkRunSpeed) ok: 1.400 / 4.500 / diagonal 4.500 / 0 / flight 0 (checks-b.log, exit 0); wire input fly+run round trip ok.
- net-test.ps1 run: exit 0, RUN-CHECK runner 0 corrections, walker 0: MATCH (net-run.log). PEGASUS_MUTANT=server-ignores-run: exit 1, 87 mismatches (net-run-mutant.log).
- Sim speeds (sim/speed.txt, speed.log): 60 steps move 1.400 m walking, 4.500 m pressed, 1.400 m let go. New sim step `stickpress on|off`.
- Pad: left stick press = SDL button 7 -> new device level pad.lstick.click (bit 37). Untested with a real pad.

## Left
1. B acceptance 3: running up lodge's front steps/porch (lodge.ddd: stepsFront steps(8.6,11.4,13.7), stepsGreat steps(3.2,4.8,12.2), porchFloor), against a wall, through a portal, into the sea on island.ddd; compare run with walk (temp world copies with the arrival moved, sim `stick up` + `stickpress on`). Report failures, don't lower speed.
2. B docs: pegasuscore/pegasus doc/actors/player.md and sim.md where walk speed/input sample are described; 3D Web\pegasus-controls.md (headset: left stick held in = run; keyboard: Shift; pad: left stick held in; also A's Reload, compass, Favorites); pegasus/doc/design/headset-panels.md (beam, Reload, Travel).
3. C: brief-walk-jolt-bridge-basket-2026-12-24.md (not started). Test the mend at both speeds.
4. Once at the end: build, --checks, net-test.ps1 (loop and `run`), xrhands-test.ps1; grep "avourit"; `tools\merge-checks.ps1 -Since master -List` and run its picks (merge master first if it moved); quality-pass.md; result.json.
tests for result.json: pwsh -NoProfile -File tools\merge-checks.ps1 -Since master ; plus pegasus\tools\net-test.ps1 run and pegasus\tools\xrhands-test.ps1 if merge-checks doesn't list them.

## Judgement calls (for the report)
- walkDelta, applyPointBody, Walker.step, Predictor.sample take `run: bool = false`; MoveIntent/BodySample/Intents have `run` with default false.
- Names: RUN_SPEED, world.walk.run, pad.lstick.click, PEGASUS_RUN_AT=STEP (headless script), mutant server-ignores-run, net-test scenario `run` (10% loss, B walks as control; exits 1 on DIFFER), sim `stickpress`.
- legacyIntents (map missing) has no run.
- Part A report items (from 6143): spelling list = Favorites x5 (menuscreens x4 incl. keys page, overlay.cone), chromeart "YOUR FAVORITES", pegasus.cone usage errors centimeters/meters; log/check lines ("cancelled", "frame colour") left. The beam's last stretch in front of a panel stays hidden under the panel; only the dot shows (suggestion).
