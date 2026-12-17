# W326 handover (lane 4738, after 4736)
Branch w326-callers-uni, worktree C:\src\pegasus3d-wt-w326b. Cone branch checked earlier: 7c5f1e922 (cone-wt-w326probe); Cone master C:\src\cone.

## Part A: DONE and verified (on the commit before Part B edits, 8b3919d)
- pegasus and pegasusserver release builds OK (logs C:\src\zz-lane4738\build-pegasus.log, build-server.log); `--checks` exit 0 for both (checks-pegasus.txt, checks-server.txt); conformance.py: 21 worlds, 0 differences (conformance.txt). Headset not tried.
- Still owed for Part A: re-check pegasusserver and pegasus with `congo check` on master AND on Cone's branch once at the very end (the last small edits came after the earlier master checks); chk.ps1 below.

## Part B: browser in progress (guidebrowser not started)
- `conv-uni.py` applied to browser (2857). Commit "W326 part B wip" holds the script conversion + index fixes; later edits (hoist.py, viewsurface) are uncommitted/ in the tree: commit them.
- Check: `pwsh -NoProfile -File C:\src\factory\tools\loaded-run.ps1 -LrBuild -LrLane N pwsh -NoProfile -File C:\src\zz-lane4736\chk.ps1 -snap C:\src\cone -tree C:\src\pegasus3d-wt-w326b -tag bN-master -pkgs browser` (takes ~15 s). Then `python -I C:\src\zz-lane4738\errs.py C:\src\zz-w326\bN-master-browser.log` lists each error compactly. Edit/Write tools or script FILES only (a shell command with sed -i is blocked); files are CRLF.
- Helper scripts in C:\src\zz-lane4738: fixidx.py (log root names: NAME[ -> NAME.viewUni()[ on 1013/1034 lines), globidx.py (root names: `&uni a.NAME[` -> viewUni everywhere), hoist.py (log root: hoists h.addMesh/h.addMaterial/door.defineSkinnedMesh out of h.part/door.send calls into lets), fix_vs.py (done, don't rerun).
- Errors went 210 -> 78 (b3-master-browser.log) -> since then hoist.py (28 statements: bakedworld/*, personview, creaturelook) and viewsurface (wanted/makeView/materialFor made free fns wantedSize/surfaceView/surfaceMaterial) applied; NOT yet re-checked. Re-run the check first.
- Known remaining, with the planned fix (from reading the code):
  * heavy.cone 217-220: `self.stat(&uni frameNs[p], q)`: make `stat` a free fn (it uses no field) and call it without self.
  * hud.cone 397..439: `uilayout.panel(&uni ui, ui.root, ..)`: `let root = ui.root;` above, use `root`; the `uilayout.hotbarBind(&uni ui, uilayout.hotbarSlot(&ui, bar, k), ..)`: hoist hotbarSlot into a let. hud 668: `relayout(.., atlas: &uni Atlas ..)` captured by a closure that calls extern `layoutText(.., &mut Atlas ..)` (error 1490): change the parameter to `atlas: &mut Atlas` (callback: stays &mut; log it).
  * ragdoll.cone 140/141 and physics.cone 318/331: `phys.rigs[i]` elements: add `rigs` to globidx names (`&uni phys.rigs[` -> viewUni) ; also `looks` (viewactor 1556), probably `threads`, `puppets`, `peers`, `history`, `batches`, `props`, `birds`, `parts` if errors say 1034/1013.
  * physics.cone 202,229-231,241: `x.push(self.boxBody(..))`: `let b = self.boxBody(..); x.push(b);` (unique names per fn).
  * props.cone 273: `makePin(phys, p, ..)` reads only `p.pinShape` (u32): make it `makePin(phys, pinShape: u32, at, rot)`, callers (props.cone 125 and 273) pass `p.pinShape`.
  * creatures.cone 342: `self.replay(&uni out)`: add free fn `rosterInto(on: bool, guards: &List[usize], bull: usize, wormUp: bool, wormSince: u64, dest: &uni List[CreatureInfo])` with replay's body; replay calls it; line 342 calls it with `&uni out`.
  * creaturethink.cone 72: `let to = patrolPlace(c.patrolK);` above, then `bullPlan(c, pos, to)`.
  * spellsim.cone 184: add `let casterAt = caster.body.position;` before `var p`, use it at 186 (check later uses of `caster`).
  * parts/events.cone 110: `let wid = wheel.insert(Instant.fromNanos(atNs), tokenOf(h));` then `self.setId(h, wid)`.
  * script.cone 431: re-borrow `let cast = &uni st.cast;` right after `asmDrive(st, f);` (the first `cast` is used again at ~435).
  * ridescript.cone 200: `let basket = st.world.basket(); let rp = rider(st).part;` above, then `st.scene.isInside(basket, rp)`.
  * viewactor.cone 1297: `let ob = &uni cast.beings.viewUni()[b];` before the `if`, use `ob.figure` / `ob.body` (two args into one being).
  * checks.cone 1142: `let now = s.now();` above `lights.tick(&uni s.door, now, mats)`.
  * solidchecks.cone 328, 340: `let bw = &uni c.beings.viewUni()[w];` then `bw.figure.step(&uni c.phys, &uni bw.body, go, 1. / 60.)`.
  * support.cone 81 and creaturethink.cone 282 (`b.figure.carried(&c, ..)` 1034): see where `b` is bound; probably an `&mut`/`&` binding from a List: use viewUni.
  * after the browser passes on master: check against Cone's branch (`git -C C:\src\cone-wt-w326probe fetch origin; git -C ... checkout --detach origin/lane4719-uni-m1`, write the head down), then fix new refusals.
- Then: browser release build (`browser\build.ps1`? check the folder) + `browser.exe --checks` (set PEGASUS_BROWSER_FILE; use `Start-Process -NoNewWindow` and dot-source pegasus\tools\testenv.ps1: see C:\src\zz-lane4738\runchecks.ps1). Then guidebrowser: conv-uni, check master + Cone's branch (congo check only, no build).
- Handle tables, callbacks, FFI stay &mut: if `&uni hs.data[..]` gets 1034, put it back.
- Never add `as *T as &uni T`. Cast check at the end: `git diff origin/master HEAD -- '*.cone' | grep -E '^\+' | grep -cE 'as [*][^;]* as &'` must be 0.
- Report: C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\lane-w326-callers-to-uni-report-2026-12-16.md (counts before/after via conv-uni --count, log of what stayed &mut: so far nativecheck's SimHandles callbacks, `hs.data` borrows, simactor failPrepared clone, hud relayout atlas param; both Cone heads; each check result; Part A about 19:40 to 20:15 EST 16 Dec builds+checks done; Part B start time).
- tools\nativecheck.cone has a pre-existing Error 1011 FIXED_FUEL on master (not committed fix).
- Run loaded-run builds through the PowerShell tool in the background, plain command (not `&` in bash).
