# W152 HANDOVER (stopped by budget hold, 28 Nov ~19:00; started 18:39)
Worktree C:\src\pegasus3d-wt-me, branch pegasus-me (from origin/master 31208fa). Brief: Incubator\3D Web\Sessions\brief-w152-me-client-2026-11-28.md.
CEF bin and shim/out already copied from wt-lanel. Scratch scripts in C:\src\zz-w152\ (env.ps1, ctest.ps1, build.ps1: builds pegasus, pegasusserver, root via loaded-run).

## Done (code written, committed unbuilt except conescript)
- conescript: lexer N_VISITORS ("visitors"); understand: FieldInfo.client (lives: client), DeriveInfo.client, Calc.OccupiedAny (by: visitors, FOR REVIEW smallest form), readsBy(); settleDerives refuses a derive reading me/client field that sets a non-client field (msg "write lives: client on the field") and refuses mixing visitors with me/client; Vocabulary.meAnywhere (mutant switch); lower.cone lowers OccupiedAny like Occupied. `congo test` in conescript: 11/11 pass (log C:\src\zz-w152\conescript-test-1.log). `lives: client` was already parsed; lamp.ddd and guide worlds already say it.
- pegasuscore: DeriveDecl.client (behaviour.cone, worldimage.cone; mutant PEGASUS_MUTANT=me-on-server sets vocab.meAnywhere in readImage and readPrefix); SimRules: deriveFor(step, clients, servers), derive() = both, senseNobody(), tintedAmount(), derivesCount(), clientEverywhere mutant field; simactor: client now makes SimRules (runs only client derives), server senses only declared clients (senseNobody + senseMore, undoing W145 "any visitor"), applyTints on all roles, client takeLooksFromView overlays its own tints (hash uses server looks so is unaffected).
- simrulescheck: ANIM/TINT worlds got lives: client; new checkWhere (mutants me-on-server, client-on-server) wired into checkRules.
- net-test.ps1 lamp expectation rewritten: server 400 cd, 0 tint changes, 0 look changes; clientA 400 cd 2 look changes; clientB 0 cd 1 look change; part hashes ok on both.

## Not done
- pegasus/pegasusserver/root builds NEVER completed (first run killed at hold; likely compile errors to fix: Cone syntax in checkWhere/whereWorld, `String.from("multi-line")`, naming). Run C:\src\zz-w152\build.ps1 via loaded-run (gate waits happen).
- Run: --checks (and mutants me-on-server, client-on-server must give WRONG), press run, net-test.ps1 lamp/glide/rejoin with -ServerExe <abs path>, conformance with --guide C:\src\pegasus3d-wt-lanel\guidebrowser\build\release\guidebrowser.exe, tools\nativecheck\run.ps1, guide browser checkhashes.py/checkworlds.py (conescript changed). Headset check before every run.
- Check unverified assumptions: client `person.feet` is the predicted body; client rules.slots static (a derive watching a server-moved part would be wrong on a client: note FOR REVIEW).
- Update pegasus\doc\actors\sim.md "What exists today", merge origin/master, write report to Incubator\3D Web\Sessions\lane-w152-me-client-report-2026-11-28.md. No push.
## Public names
N_VISITORS, `by: visitors`, Calc.OccupiedAny, FieldInfo.client, DeriveInfo.client, Vocabulary.meAnywhere, DeriveDecl.client, SimRules.deriveFor/senseNobody/tintedAmount/derivesCount/clientEverywhere, mutants me-on-server, client-on-server.
