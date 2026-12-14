# W444 handover (lane W444, branch w444-marker, worktree C:\src\pegasus3d-wt-w444). NOTHING BUILT YET.

Brief: C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-w444-headset-marker-2026-12-14.md. Report to Sessions\lane-w444-headset-marker-report-2026-12-14.md.
Rules: build only via `pwsh -NoProfile -File C:\src\zz-cone-module-tools\loaded-run.ps1 -LrBuild -LrLane W444 pwsh -NoProfile -File pegasus\build.ps1` (PowerShell tool;
fresh worktree needs sqlite\c\out copied from C:\src\pegasus3d\sqlite\c\out; compiler snapshot C:\src\cone-wt-3dweb-compiler, else C:\src\cone: build.ps1 hard-codes C:\src\cone, edit $snap only if using the snapshot).
No sed -i / python write-mode (hooks block them): use Edit/Write. No python installed.
Checkpoint file: C:\src\zz-lane-checkpoints\lane-W444.md (write one when you resume). Dot-source tools\testenv.ps1 in tests (PEGASUS_TEST_WINDOW=away).

## Design (settled)
- Render owns the strokes (marker.cone, WRITTEN: Marker, MarkPoint, MarkCmd, MK_ADD/LIFT/UNDO/CLEAR, checkMarker(mutant)); strokes are chains of glowing balls
  (cyan left hand, magenta right), depth-tested, per zone, in the draw list. Render.mark(cmd, from, along, hand, cast) (behaviour, DONE) queues a MarkCmd;
  RenderCore.drawMarker (DONE, called in drawWith after cardArt.draw) carries them out: cast=true (desktop) stops at the first part's bounds (else 4 m), cast=false (headset) puts the pen
  MARK_TIP=5 cm ahead of the ray origin. `--panel-proof marker` (panelProof==7) draws a canned circle+line in Render (markerProof) for the desktop --shot.
- Controls: HEADSET: right B toggles marker mode; while on, the trigger (held) draws and never presses the world/cards; right A = undo last stroke; right stick click = clear all;
  the menu/sheet being open takes the trigger as before (pen lifts). Left trigger down (and not right) = left-hand colour, else right. DESKTOP: hold M + hold left mouse button and look/drag
  = draw where the pointer meets a part; N = undo last stroke; X = clear all. (Menu row for Clear: NOT DONE, optional; the brief asks for one, say in the report if skipped; menu is xrscreens.cone xsMenuCells 3x3, adding a cell needs chrome.press handling.)
- W443 owns grip: do not use grip (bit 8/2). Leave menu button alone.

## DONE (uncommitted before this note; committed with it)
- pegasus/src/marker.cone (new). renderactor.cone: fields marker/markerProof (+ constructor tail `Marker.none(), false`), drawMarker, Render.mark, panelProof==7 handling in init.
- xrsim.cone: XrSim fields held/btn/btnEnd/wave/waveStart + doc lines; playeractor.cone: simRun steps `marker toggle|undo|clear`, `hold on|off`, `wave on|off`, `shot FILE` (render.windowShot, BMP of the next window frame);
  simRay builds the hand (wave: ellipse 0.5 m ahead of the eye, 2 s period), buttons (menu 16 | btn | trigger bit 11) and `held`.

## TODO (in order)
1. playeractor.cone: add `pen: Pen` field after `xsim: XrSim;` (line ~298) and `, Pen.none()` at the end of the `*self = Self(...)` constructor (after `xs`); define `pub struct Pen { on: bool; down: bool; buttons: u32; levels: u64 }` + `Pen.none()` in marker.cone.
   Add `fn penStep(self: &mut, i: &InputSample, ray: &HandRay, panelOpen: bool) bool` (returns true when the pen owns the trigger/click):
   - xr: fresh = ray.buttons & (0xFFFFFFFFu32 ^ pen.buttons); pen.buttons = ray.buttons; bit 7 fresh toggles pen.on (print "marker: on/off"); if pen.on && !panelOpen: bit 6 fresh -> render.mark(MK_UNDO..), bit 9 fresh -> MK_CLEAR;
     if ray.valid && ray.held -> render.mark(MK_ADD, ray.from, ray.along, hand, false) pen.down=true (hand 0 if bit5 set and bit 11 not, else 1); else if pen.down -> MK_LIFT, pen.down=false; a tap (ray.pulls != seenPulls, not held) = ADD then LIFT. has = pen.on && !panelOpen.
   - desktop: levels i.levels, fresh edges via pen.levels; key.m held (has = m && !panelOpen); with mouse.left level held -> render.mark(MK_ADD, d.eye, aimedAlong(d.yaw,d.pitch,i.aimOn,i.aimX,i.aimY), 1, true); key.n fresh = undo, key.x fresh = clear (not while panelOpen).
   Call it in `input()` after `let panel = self.chromeStep(...)` with panelOpen = chrome.open; in the sheet.up early-return branch call it with panelOpen=true (lifts). When it returns true: set seenPulls = ray.pulls; `pulled` false; in the xr card `down` use `!pen`; in `g = InputSample(...)` use `i.pressed && !off && !pen`, `i.down && !off && !pen`, and levels minus deviceLevelBit("key.m") and "mouse.left" bits.
2. inputmap.cone: add to deviceLevelName bits 34 "key.m", 35 "key.n", 36 "key.x"; DEVICE_LEVELS = 37u32; scancodeSignal: sc 16 -> "key.m", 17 -> "key.n", 27 -> "key.x". Check inputcheck.cone / any test counting DEVICE_LEVELS.
3. pegasus.cone: `--panel-proof marker` -> panelProof 7u32 (line ~371; and line ~644 size rule `panelProof != 0` already covers); call `checkMarker(false)` in --checks next to checkXrPanels (~l.593) and a mutant name (e.g. "marker-zone-leak" via mutantIs -> checkMarker(true) must fail) like the others do; add `marker` to the doc comment list.
4. Build (see rules above); fix compile errors (unbuilt: marker.cone, drawMarker, penStep). Run `pegasus --checks` (exit 0).
5. pegasus\tools\marker-test.ps1 (copy the shape of xrsim-test.ps1 but NO server/account: run `pegasus.exe --no-audio --world worlds\first.ddd` with PEGASUS_XR_SIM script, away window):
   script: `wait 3000`, `marker toggle`, `wave on`, `hold on`, `wait 2500`, `hold off`, `wave off`, `shot <path>.bmp`, `wait 1500`, `done`; then parse the BMP in PowerShell (System.Drawing can't read all BMPs: read bytes; BGRA 32bpp or 24bpp, bottom-up)
   and count pixels near the magenta glow (R high, G low, B mid-high); expect > some hundreds. A second run with an extra `marker clear` before the shot must have ~0 such pixels (clear works); a third with `hold on` but NO `marker toggle` must have ~0 (trigger alone does not draw). Add a mutant if cheap.
   Then a desktop shot: `pegasus.exe --world worlds\first.ddd --panel-proof marker --shot build\drive\w444-marker.bmp` (PEGASUS_TEST_WINDOW=away), convert/look once (one small screenshot only), copy to Sessions\w444-*.png|bmp.
6. Add the marker test to the merge-checks `tests` list in the report (tools\merge-checks.ps1 mentions xrsim-test.ps1: see how it is wired and add a step for marker-test.ps1 if the pattern is simple). Run `pwsh -NoProfile -File tools\merge-checks.ps1` via loaded-run (long) -> PASS needed.
7. Report file + result.json if the prompt names one (it did not name one: just SubagentHandback report): controls and why, files changed, test lines, merge-checks result, head hash, new public names:
   MK_ADD MK_LIFT MK_UNDO MK_CLEAR MARK_BALL MARK_STEP MARK_MAX MARK_TIP MARK_FAR MarkPoint MarkCmd Marker(add lift undo clear count draw none) Pen checkMarker Render.mark; xrsim steps marker/hold/wave/shot.
Do not push or merge. Commit message ends with `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`.

## Turn 2 (done): steps 1-6 complete, merge-checks PASS, head see git log. Only the report remains (given via SubagentHandback).
