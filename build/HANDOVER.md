# W432 handover (lane 4124)

Brief: C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-w432-free-ports-2026-12-11.md
Worktree C:\src\pegasus3d-wt-4124, branch w432-free-ports, head eea8120 (committed). Second copy for side-by-side runs: C:\src\pegasus3d-wt-4124b (branch w432-copy-b, at 60009af: needs `git merge w432-free-ports`-equivalent, i.e. `git -C ..4124b reset --hard w432-free-ports`, before the next round; the sheet tests are not in merge-checks so it makes no difference to the rounds).
Shell in-place edits (sed -i, python writes) are blocked by a hook: use the Edit tool. `sleep N` alone is blocked: poll with a PowerShell loop (Start-Sleep 10 x 20).

## Findings
- accountservice (port 0, prints "account-service: listening on 127.0.0.1:N"), pegasusserver (--port 0, prints "Serving on UDP port N" with the bound port) and worldserve.py (--port 0, "on N") ALREADY took port 0: no source change in them.
- gallery/chess/store/gallery-store/portal-server tests keep Free-Udp for the game server: the world files name the server's udp port ("server: localhost:PORT") and tests restart the server on the same port, so it can't be 0 without changing what the tests check. (Free-Udp asks the OS for a random free port: no fixed range.) Say so in the report.

## Done (committed)
- gallery, chess, store, gallery-store, portal-server tests: Wait-Text takes an optional process and ends when it exits; every server ready-line ceiling is 60 s (was 30); the file server's port wait is 60 s (was 5 s) and ends on its exit.
- signin-test, closed-door-test, sheet-test, sheet-desk-test: account service and every server started on port 0; ports read from the ready lines ("listening on 127.0.0.1:" / "Serving on UDP port "), Bound-Port helper; ceilings 60 s; signin's fixed 1500 ms sleep became a wait for the "joined: Mo, young, invited" line.
- accountservice approved-live, device-live, register-live, door-mail tests: port 0, read from the ready line; door-mail's fake relay too.
- accountservice\tools\fake-smtp.py: PORT 0 allowed; prints "fake-smtp: listening on 127.0.0.1:N" (flushed).
- Round 1 of merge-checks, both worktrees side by side: PASS both (2,196 s each, builds from nothing). Logs C:\src\zz-lane4124\logs\r1-4124\ , r1-4124b\ , r1-*.txt.

## Not done
- Rounds 2 and 3 side by side: `C:\src\zz-lane4124\rounds.ps1 4124` and `... 4124b` (start both in the background, e.g. from Bash `pwsh -NoProfile -File rounds.ps1 4124b &`); each runs r2, r3 merge-checks then half of the mutants (logs under C:\src\zz-lane4124\logs). They were held by a dispatcher timed window (until ~04:21 on 12 Dec) and I stopped them at handover. Check the machine's flag/holds first.
- Mutants (script C:\src\zz-lane4124\mutants.ps1 <tree> <logdir> <part 0|1>): gallery step-pause-empty, snapshot-one-packet; chess pieces-forgotten, no-hover, no-drop, to-keeps-now; store store-skip-recover, journal-migrate-empty, presses-bunched; gallery-store place-checkpoint-only, place-every-step, store-skip-recover; signin admit-unverified, allow-guests; door resume-at-arrival, door-lets-in-early. Each must exit non-zero. List each result in the report. (closed-door and portal-server have no -Mutant.)
- Each test alone: closed-door-test, portal-server-test, door-test, accountservice approved/device/register/door-mail-live tests (need accountservice debug build, built by merge-checks), sheet-test, sheet-desk-test (these two need PEGASUS_TEST_WINDOW=away: real window; I did NOT run them yet).
- Still random-range ports, not converted: gallery-player-test (aport 8500-8900), mail-live-test (aport), net-test (port 47200-48900, a pegasus --serve server). Convert or list in the report as left.
- Merge: `git push origin w432-free-ports:master`-style per brief (merge to pegasus3d master yourself, no force push; check `git -C C:\src\pegasus3d` state first; master was 6e7119d), then `tools\merge-checks.ps1` on the merged head. Remove worktree 4124b and branch w432-copy-b at the end.
- Report C:\src\zz-lane4124\report.md and result.json (outcome report, branch, head, worktree, tests: `pwsh -NoProfile -File tools\merge-checks.ps1`).
- Before the report stop every process you started.
