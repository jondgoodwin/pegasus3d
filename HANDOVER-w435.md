# W435 handover (lane 4266)
Worktree C:\src\pegasus3d-wt-4266, branch w435-signed-crossing, head ee2b313 (from master 01c01d5). Brief: Incubator\3D Web\Sessions\brief-w435-...md.
## Done (committed)
- signin.cone: Signer.firstWorld + keepFirst(); worldIsOurs() asks /ours; statementFor gives guest answer for a non-first-party world other than the first (log "is not a first-party world: no statement is sent"); logs "signin: the statement names the world W"; NEWS_CLOSED (14) sent by askOurs when world is not ours.
- playeractor.cone: worldIdOf(url) (address up to path, no ?/#); startZone gives EVERY client connection the signer (audience = worldIdOf(locate(to)); same-server crossing keeps the joined audience); mutants crossing-no-signer, audience-from-server (audience = rendering file's server HOST:PORT; the challenge carries no id, Welcome comes after verification, so that is the server's word available); refused(GUESTS_REFUSED) now cancels the crossing / drops the zone when zone != current; NEWS_CLOSED -> log "browser: toast: <CLOSED_WORDS>" + render.toastNote.
- sheet.cone CLOSED_WORDS = "This world is only open to people with an account. Sign in to go in."; overlay.toastNote + desksheet.paintNoteToast + renderactor.toastNote; pegasus.cone calls signer.keepFirst(netStart.worldId) for a client first world.
- closed-door-test.ps1: -Mutant param; cases E0,E,F,G,H (https worlds on loopback, 'o' prefix first-party, account2 service).
- Why Jon saw nothing: refused() asked askOurs(zones[zi].worldId) and worldId was "" for another server's zone; now set.
## State of tests
Run 1 (log C:\src\zz-lanes\4266\cd2.log): A-D, E0, E (crossed, audience), G, H, S all ok. Failed: E server-verified check (server log buffered: now Wait-Line 20 s), F (client walked, never crossed: osc was portalb-based; fixed by making osc from portala + worldState server, uncommitted? no: committed in ee2b313). Re-run F not yet done.
## Next
1. Build is in pegasus\build\release (sqlite/c/out copied from main checkout; pegasusserver/accountservice exes copied from C:\src\pegasus3d, not committed - build/ ignored; sqlite/c/out check git status). Rebuild only if source changes.
2. Run: $env:PEGASUS_TEST_WINDOW='away'; pwsh -NoProfile -File C:\src\zz-cone-module-tools\loaded-run.ps1 -LrBuild -LrLane 4266 pwsh -NoProfile -File pegasus\tools\closed-door-test.ps1   (from PowerShell tool; the Bash tool's loaded-run call was refused as "nested" for background runs). Fix until all pass.
3. Mutants: closed-door-test.ps1 -Mutant crossing-no-signer and -Mutant audience-from-server (via PEGASUS_MUTANT, E and F must FAIL; save logs). Also PEGASUS_MUTANT=crossing-no-signer on master-equivalent = "today's behaviour".
4. Unchanged tests: signin-test.ps1, door-test.ps1, portal-server-test.ps1, xrsim-test.ps1, merge-checks (find them: grep merge-checks in repo/tools). Run through loaded-run -LrBuild -LrLane 4266, PEGASUS_TEST_WINDOW=away.
5. Report Sessions\lane-w435-signed-in-crossing-report-2026-12-12.md (new public names: worldIdOf, Signer.keepFirst, NEWS_CLOSED, CLOSED_WORDS, Render.toastNote, OverlayArt.toastNote, paintNoteToast, closed-door-test -Mutant; exact refusal words: toast "This world is only open to people with an account. Sign in to go in."; sheet SHUT_WORDS "This isn't ready for people to look at yet. Already approved? Sign in"; deploy: Pegasus only), merge to pegasus3d master (git -C C:\src\pegasus3d), push without force, result.json outcome report with tests list (pwsh -NoProfile -File pegasus\tools\closed-door-test.ps1 etc.).
## Judgement calls
- First-party gate applies to crossings only (firstWorld exempt), because signin-test gives statements to non-first-party world-ids at the first world.
- Same-server crossing keeps the audience it was joined with.
