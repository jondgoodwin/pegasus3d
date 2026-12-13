# W438 handover (lane 4291)
Branch lane4291-w438, worktree C:\src\pegasus3d-wt-4291, based on lane4267-w436 (W436 is NOT on master; merge needs W436 first).

## Done (edited, NOT YET BUILT or tested; expect compile errors to fix)
- Tab settled: Tab in a world is the input map's `browser.mode.toggle` (data/input-bindings.map line 65), so F6 (Shift+F6) enters the strip; once the strip has focus Tab/Shift+Tab walk it, Enter acts and gives the keys back, Esc gives them back. The shell (pegasus.cone key handler, var stripFocus) keeps the focus; InputSample.stripFocus tells Player; StripView.focus draws the ring (strip.cone focusRing, drawn last).
- strip.cone: STRIP_ADDRESS=6, pure stripStep(cur, back, hasPill, hasBadge), a check in checkStripLayout (order, Shift+Tab, skipping a missing address/badge).
- playeractor.cone: SCANCODE_F6, SCANCODE_ENTER, InputSample.stripFocus (3 constructors updated: pegasus.cone, inputcheck.cone, playeractor.cone), Player.stripFocusIs, stripTell passes and stamps it.
- drive.cone: key f6.
- desksheet.cone: PK_ROW (left-aligned 38pt menu row, navy3 band on hover/focus, 8pt in from the card edge); cardGeo uses it.
- SHEET_ACCOUNT and SHEET_OTHERS removed (sheet.cone, chromeart.cone, deskcheck.cone, xrscreens.cone, desksheet.cone, playeractor.cone); closed-door-test no longer shoots "account".

## Left
1. Build from the worktree root: `pwsh -NoProfile -File C:\src\zz-cone-module-tools\loaded-run.ps1 -LrBuild -LrLane 4291 pwsh -NoProfile -File pegasus\build.ps1`; fix compile errors. (Hooks block in-place sed and python file writes: use Edit/Write.)
2. `pegasus.exe --checks` (strip check; sheet check with PK_ROW).
3. New tools/drive/circle-keys.drive: f6, tab x4 (F6 lands on back; four Tabs reach the circle), enter, wait-log "browser: sheet: account card", then Down/Enter as needed; wire into account-circle-test.ps1. circle-restore.drive (Down Down / Up Up) should still work.
4. Compares: tools/w436-compare.py and C:\src\browser-look\look.html: render the picture at the same scale and size as the real shot; output to Sessions\look-2026-12-13\; look at each.
5. Run account-circle-test, sheet-desk-test, signin-test, closed-door-test, xrsim-test, merge-checks (all via loaded-run -LrBuild -LrLane 4291; PEGASUS_TEST_WINDOW=away).
6. Report Sessions\lane-w438-strip-keyboard-report-2026-12-13.md. New public names: STRIP_ADDRESS, stripStep, StripView.focus, InputSample.stripFocus, SCANCODE_F6, SCANCODE_ENTER, drive key f6; removed SHEET_ACCOUNT, SHEET_OTHERS. Merge/push per brief only once W436 is on master.
