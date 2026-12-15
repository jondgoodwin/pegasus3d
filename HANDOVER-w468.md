# W468 handover (lane 4530 -> successor)
Worktree C:\src\pegasus3d-wt-4530, branch lane4530-w468 (from master f1e533f). The build WORKS (pegasus\build\release\pegasus.exe built 21:15). It needed sqlite3.lib copied from C:\src\pegasus3d\sqlite\c\out into the worktree's sqlite\c\out (gitignored). The first full worktree build took about 2 h under gate load; an incremental one should take minutes.
Run builds and tests: `pwsh -NoProfile -File C:\src\zz-cone-module-tools\loaded-run.ps1 -LrBuild -LrLane <N> pwsh -NoProfile -File pegasus/build.ps1` (FORWARD slashes for the script path; bash eats backslashes). Tool calls are moved to the background after about 120 s: start long jobs with `&` into a log, poll with `timeout 60 bash -c 'until grep -q ^done LOG; do sleep 5; done'`.

## Done (commit c8fa034, plus the cardshub fix committed after it)
- chrome.cone `readDirectory`: after PEGASUS_DIRECTORY, ~\.pegasus\directory.txt and worlds\directory.txt (cwd) it also tries <exe dir>\worlds\directory.txt and <exe dir>\..\..\worlds\directory.txt (SDL_GetBasePath, as W465). It logs "chrome: directory read from PATH: N world(s)". Each non-web, non-absolute address that is not a file from the cwd is resolved against the list's folder, else the folder above it (private fns `directoryAddress`, `isWholeAddress`).
- hub-refresh.ps1 copies pegasus\worlds\* into C:\src\pegasus-hub\worlds, so the headset's exe finds the list and the worlds. Not run yet: only the main checkout writes the hub, at its next build.ps1 after merge.
- New: tools\pamela-test.ps1, tools\drive\pamela-find.drive.

## Measured (run from C:\src\incubator; logs in pegasus\build\drive\pamela-*.log)
- Directory read OK: "directory read from ...\release\../../worlds/directory.txt: 14 world(s)".
- The hub card (`--card-press 120,50,3`) crossed, but to ...\worlds\worlds/pamela.ddd, "cannot be opened". W458's card `to: "worlds/pamela.ddd"` resolves against the hub's own folder. FIX: cardshub.ddd's card is now `to: "pamela.ddd"`. Not re-tested yet (a world file only, no rebuild).
- Find: Ctrl+L opened the portal ("browser: portal opened"), but `type pamela` + `key enter` opened nothing, and no drive log file was written. Unknown whether typed text reaches the Find field on the desktop. Try `type pamela` then `click 190 296` (first row at UI scale 1.0, per portal.drive) instead of Enter, and check whether `--drive-log` needs to be given as in drive-test.ps1.

## Still to do
1. Rerun pamela-test (both folders: C:\src\incubator and C:\) with the fixed card and a working Find drive.
2. Headset: an xrsim script (see tools\xrsim-test.ps1; `aim at 84 112 -100` is the card's world point in cm) on cardshub, then `pull`. The log must show "pamela.ddd: ... 0 parts dropped".
3. Sign: the server portalhub.ddd is not in the repo (copies in C:\src\zz-knight-world\portalhub; deployed to web3d.jondgoodwin.com), so no card can be added here. A card from an https world to a local file is another origin by design, and I will not weaken it. Report: Pamela is reached from the sign through the strip's Find a world, which now lists her from both shortcuts. Ask whether pamela.ddd should be published on the server with a card on the server hub.
4. `--checks` exit 0 and merge-checks PASS (via loaded-run). Then the report Sessions\lane-w468-pamela-garden-on-jons-sign-report-2026-12-14.md (choices, public names, one line each for desktop and headset), and result.json with tests ["pwsh -NoProfile -File pegasus/tools/pamela-test.ps1"].
