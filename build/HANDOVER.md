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
Sun Dec  6 19:51:12 EST 2026
# W303 HANDOVER (first lane stopped at ~120k context; brief: Incubator\3D Web\Sessions\brief-w303-signin-email-2026-12-06.md)

## Done
- Worktree C:\src\pegasus3d-wt-w303, branch w303-signin-email, from master 8faf881. W274's 8 commits cherry-picked
  (d09d5e5..w274-sign-in). Conflicts resolved in pegasuscore/src/netplay.cone (NetStart: journal, journalEvery THEN keys,
  worldId, statements; whole() = ..., String(), String(), 25u32, None[Keyset], String(), None[Statements]) and
  pegasusserver/src/pegasusserver.cone (Network gets snapEvery then accountKeys, worldId: Network(false,false,0u32,0u32,0u32,25u32,String(),String());
  arg parsing keeps --journal, --journal-snapshot-every, --account-keys, --world-id). NOT YET COMPILED after the resolution:
  build pegasuscore/pegasusserver/pegasus and run signin-test.ps1 (+ -Mutant admit-unverified, must fail) and --checks first.
- Built sqlite lib once: `powershell -File sqlite\build-lib.ps1` (out\ is untracked; needed in each new worktree). Then
  `powershell -File build-w274.ps1 accounts test` passes (29 checks) on the new branch. build-w274.ps1 PKG [congo args] builds with C:\src\cone.
- mailsend\congo.toml and mailsend\src\mailsend.cone WRITTEN, NEVER COMPILED. Design: MailConfig (parse KEY=value text, address(),
  copy(), plainForTest switch), pure fns dataBody (dot-stuffing line has `// CHECK:dotstuff`) and buildMessage, actor Link
  (socket + Option[tls.Session]; put/reply/startTls; absorb/wireOut/takeReply plain fns), actor Mailer.send(cfg,to,subject,text)
  -> Result[bool,AnyError] with talk/command behaviours (errors "mail: SMTP step X refused: reply NNN text"). Expect compile fixes:
  actor behaviours calling self.x() awaits, `is Some`/`unwrap` on Option[AnyError], `String().view() as &Array[u8]` in startTls
  (use a real empty array), match on &mut Option field syntax, `_ = await`, aio.resolve signature, IoBuf.append/slice use.
  tls.Session API (sans-IO): feed, transmit(buf.whole()), write, read, pending, isOpen, isFailed, wantsVerify/verifyNow;
  the ClientHello is ready at creation. aio: aio.resolve(host, port), aio.connect(addr), Socket.read(room)/write(IoBuf), await only in actor behaviours.

## Left (nothing below started)
1. Compile mailsend; mailsend\tests\mailsend.cone: fake SMTP actor on loopback (aio.listen port 0, Channel results as in
   C:\src\cone\packages\actorhttp\tests\body.cone), plainForTest=true; checks: command sequence, base64 AUTH, dot-stuffed body
   ("\r\n..x"), a 554 at each step (AUTH password, MAIL FROM, RCPT TO, DATA, DATA body) reported with step and code, MailConfig.parse.
   Mutant: `powershell -File mutant-w274.ps1 mailsend mailsend.cone` (removes the CHECK:dotstuff line; must be caught).
2. accounts: limits. Existing: CODES_PER_MINUTE=3 (CHECK:rate), 5 tries (CHECK:tries), CODE_LIFE 600 s but expiry only in SQL
   (`expires > ?2`): move to a line `if expires <= now { refusal } // CHECK:expiry` for the mutant. Add: 5 codes/hour/email, 20/hour/client
   address (pass client address in; the service handler needs the peer address), daily mail cap (default 500, --mail-cap N; "try
   later", log once), refusals say why with minutes ("too many codes for this address; try again in N minutes"). Tests in accounts\tests\accounts.cone.
   Note the old 3/minute rule stays unless the brief's hourly numbers replace it (decide; mention in report).
3. accountservice: `--smtp FILE` (read FILE by path only, MailConfig.parse; never print it): mail subject "Your Pegasus sign-in code: NNNNNN"
   (one constant PRODUCT_NAME), body: code, expires in 10 minutes, ignore if you didn't ask. Without --smtp keep the console print.
   Mailer actor used from Answerer.handle; the program's args are positional `[port [db]]` today, so parse the flags out first.
   Add mailsend to the program's imports (packages resolve by sibling directory).
4. One live send to jondgoodwin@gmail.com only (a sibling script of signin-test.ps1 or signin-test.ps1 with an -Smtp switch):
   `--smtp C:\Users\jondg\.secrets\pegasus-smtp.env`; report the relay's 250 after DATA; never print the file. Exactly one mail.
5. Final checks: pegasus.exe --checks, pegasusserver.exe --checks, signin-test.ps1 passes, -Mutant admit-unverified fails.
6. Report: Incubator\3D Web\Sessions\lane-w303-signin-email-report-2026-12-06.md (measured results, stand-ins, new public names
   (MailConfig, Reply, dataBody, buildMessage, Mailer, plus limits names), branch + head, not-verified items: inbox delivery is Jon's to confirm).
## Judgement calls so far
- Delivered as an actor (Mailer.send) because awaits live only in behaviours; "One call" is an awaited call.
- Stopped no processes: none left running (the two background builds finished).
