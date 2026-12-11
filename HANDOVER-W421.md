# W421 handover (lane 4068), 11 Dec 2026
Brief: C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-w421-register-in-one-step-2026-12-11.md
Worktree C:/src/pegasus3d-wt-4068, branch w421-register-one-step (from master 8909ed5, W396 has landed). NOTHING IS COMPILED YET.
A shell hook blocks in-place scripted edits (sed with its in-place flag, python write-open): use the Edit tool.

## Done (accounts package, uncompiled)
- accounts/src/accounts.cone: date helpers (civilOf, parseBirth, birthOk, bandFromBirth, bandAt), consts BAD_NAME="name", BAD_BIRTH="birth";
  requestCodeFor(email,name,birth,client,now) (requestCode calls it with empties; name via checkedAlias, birth via birthOk, both refused before any
  rate counting, same for every address); issueCode keeps name/birth in the codes row only when AccountByEmail finds none;
  verify passes live[4],live[5] to accountFor -> makeAccount(mail,name,birth,now) -> insertProfileBorn (birth as text, '' = none);
  profileRow(id, now) now answers the EFFECTIVE band (CHECK:bandnow); profiles() uses bandAt (rows[i][4] = birth).
- sqliteengine.cone: ProfileInsert has a 7th arg (nullif(?7,'')), ProfileRow/ProfilesOf also select coalesce(birth,''), CodeInsert 6 args,
  CodeLive returns name, birth; CodeSpend/CodesEnd blank them; codes table made with name/birth; migration SqliteEngine.addColumn
  (pragma_table_info check) for profiles.birth, codes.name, codes.birth. (addColumn is a static fn inside the struct: if the compiler objects, make it a free fn.)
- engine.cone comments; store.cone requestCodeFor behaviour.
- accounts/tests/accounts.cone: MemEngine updated (codes rows: email,hash,created,expires,attempts,used,name,birth; profile row index 6 = birth);
  new case "one-step registration" at the end of Checker.run (g0 = 2030-06-15 12:00 UTC = 1907755200). CHECK:birthday and CHECK:birthleak tags.

## Left
1. Build and run the accounts tests through
   `pwsh -NoProfile -File C:\src\zz-cone-module-tools\loaded-run.ps1 -LrBuild -LrLane 4068 <cmd>`, where cmd runs
   `python C:\src\cone\tools\congo\congo.py test` in accounts (env as in the head of mutant-w396.ps1: LIB += C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl;<repo>\sqlite\c\out,
   CONGO_HOME=<repo>\tools\congo-home, CONEC/CONESTD from C:\src\cone\build\x64-release). Baseline: "546 checks passed in 64 cases" (accounts/tests/accounts.out); update it after.
2. accountservice/src/accountservice.cone: /code reads "name" and "birth" (field(&body,..)) and calls store.requestCodeFor; errorReply maps why=="birth"||"name" to 400
   (as not_ready is mapped to 403); the /code Err branch uses errorReply(429,e), so the mapping inside errorReply must win. Header comment lists the new body.
   /profiles JSON must not include the date (the Profile struct has none).
3. pegasus/src/signin.cone askCode(email, name, birth, done): add "name","birth" to the /code body when non-empty (jsonInside); sheetCode left (W420 later).
   pegasus/src/pegasus.cone: flags --name, --birth (vars beside signinEmail ~line 318; parse near --signin-code ~417; usage text ~503),
   runSignin(email, name, birth, code, url, dir): when both are given skip the stdin naming loop (`named = true`). Update the call at ~524.
4. Live test accountservice/register-live-test.ps1 (model: approved-live-test.ps1): /code answers byte-identical for existing vs new email (compare text),
   bad dates 400 {"error":"birth"}, /profiles has ageBand and no date, alias set; also one run with --approved-only for not_ready.
   Extend pegasus/tools/signin-test.ps1 with a --signin --name --birth run. Run signin-test and pegasus/tools/closed-door-test.ps1.
5. mutant-w421.ps1 (pattern of mutant-w396.ps1): band-stored (insertProfileBorn stores bandAt("",birth,now) AND the readers use bandOf(stored): caught by "once the clock passes the birthday");
   birth-leaks (service /profiles adds the date; live test); code-tells (service /code answers differently for an existing email; live test). Each must be caught.
6. Report Sessions\lane-w421-register-one-step-report-2026-12-11.md: routes, migration, what under13 gets (read statementFor ~line 1330 and W305 rules first:
   statement has ageBand under13 + young:true; invited non-adult profiles are young), mutants, flags (none expected), pushed hash.
   Judgement calls: updateProfile's band is ignored once a birth date exists; refusal words "name"/"birth" both 400; name/birth kept only for addresses with no account.
7. Merge: git fetch, merge origin/master, rerun, push master without force (brief says merge yourself). result.json outcome report, with tests (commands from repo root).
