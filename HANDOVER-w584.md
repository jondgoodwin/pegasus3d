# W584 handover (lane stopped at its context limit)

Brief: C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-menu-m1-structure-2026-12-22.md

Done: the three screens, named actions, checks and their two mutants, the three design notes, shots, xrsim 3 of 3,
xrhands all pass.

Left to do:
1. pegasus\tools\drive\menu.drive and tools\drive-test.ps1 (lines 90-105) still click the old list menu ("Go to a world"
   at 1100,138; "menu row 33 by Enter"). Not run; will fail. At 1280x720, scale 1, the card is at x 312..968, top 138;
   mark (356,182), world strip (640,182), person (924,182).
2. pegasus\tools\home-xr-test.ps1 presses the old menu's Home button: now 'aim menu Travel', 'aim menu Home' tab, then
   the Home card. Not run.
3. portal-test, home-test, pamela-test not run.

Not mine: strip-test.ps1's three stop cases fail because the script expects 80 keys resident and portala now has 17
(fixtures changed by b324a2c4). Its Back case passes.

Note: tools\xrsim-test.ps1 and xrhands-test.ps1 need pegasusserver and accountservice built in the worktree; the main
checkout's server is older than master and refuses the world.

Helper scripts: C:\src\zz-lanes\w584 (b.sh build, c.ps1 checks, s.ps1 shots, t.ps1 tools tests, comp.py composites).
