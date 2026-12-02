# HANDOVER W274 (sign-in proof of concept), worktree C:\src\pegasus3d-wt-w274, branch w274-sign-in (from d09d5e5)

Brief: the lane prompt (the 3D Web session's W274, continued as W274b): sqlite binding; account service program; browser `--signin EMAIL` and
statements; pegasusserver checks statements at join; tests each with a mutant; `pegasus.exe --checks` exit 0; report at
`C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\lane-w274-sign-in-report-2026-12-02.md` (see "The report" below); then the Status cell of
row W274 in `...\3D Web\lane-queue.md` (Edit tool, start with `review — `). No push, no merge, nothing on Jon's server.
Coding rules: `Incubator\Skills\Coding in Cone.md`. List every new pub name, program and flag in the report.

## Done and committed (steps 1 and 2 of the order)
1. `sqlite/` package: SQLite 3.54.1 vendored, `sqlite/build-lib.ps1` (run once in a fresh shell if `sqlite/c/out/sqlite3.lib` is missing), 20 checks.
   pub: `version`, `Db` {open, exec, prepare, begin, commit, rollback, changes, close}, `Stmt` {bindNull/Int/Text/Blob, step, reset, clearBindings,
   colType/IsNull/Int/Text/Blob, close}, `COL_*`.
2. `jose/` package: compiles, `jose test` 22 checks pass; `mutant-w274.ps1 [pkg] [file]` deletes each `// CHECK:name` line in a copy and the
   tests fail each time (jose: alg sig guest aud nonce exp = 6 of 6 caught). pub: `randomBytes b64u unb64u base32 worldPersonId SigningKey
   {generate fromSeed seed publicKey sign free} verifyEd25519 jwkOf Keyset {empty add publish addFromJwks find} signJws Statement{aud sub name nonce
   exp guest} makeStatement checkStatement nowSeconds`. `checkStatement(text, &keys, aud, nonce, now)` Result[Statement, AnyError]; a guest's
   statement is `makeStatement(&deviceKey, "", true, ...)` (embeds its jwk, claim guest true).
3. `accounts/` library (29 checks, mutants rate tries spend reuse = 4 of 4 caught): `Accounts` {open(path), close, jwks, requestCode(email, now),
   verify(email, code, now), refresh(token, now), statementFor(access, world, nonce, now)}, `Session` {refresh, access, name}. Codes single use, locked
   after 5 wrong, 3 per email per minute, refresh tokens hashed and rotating, a spent one used again ends the whole family. Per-world id =
   worldPersonId(HMAC(secret, accountId), world).
4. `accountservice/` executable: `accountservice [port [dbfile]]` (default 8480, accounts.db), 127.0.0.1 only. POST /code {email} (prints
   `account-service: the code for E is NNNNNN` on stdout, flushed), POST /verify {email,code} -> {refresh,access,name}, POST /refresh {refresh},
   POST /statement {world,nonce} with `Authorization: Bearer ACCESS` -> {statement}, GET /jwks.json. Smoke-tested by hand through PowerShell
   Invoke-RestMethod (code, verify, a reused code refused, statement, refresh, a reused refresh refused): all as designed.
   NOTE: congo run output through build-w274.ps1 is buffered (Select-Object -Last); to run the service, Start-Process the built exe
   `accountservice\build\debug\accountservice.exe` hidden with stdout redirected to a file (the repo's test scripts do this; set PATH to include
   `C:\src\cone\deps\openssl` for libcrypto-3.dll; a build copies the DLLs beside the exe). Always kill by the PID you got.
   Scratch folder: C:\src\zz-w274 (acc.db, svc.log are scratch).

## Still to do (steps 3 to 7), with what I learned of the code
Build tooling: `powershell -File build-w274.ps1 PACKAGE [congo args]` (default `test`). A new test: `... PACKAGE test NAME --bless`, check the .out
by hand, `git add -f` it. Siblings (sqlite, jose, accounts) resolve as imports with no congo.toml entry. `pub` and `use` are keywords: never names.
`import json use Json;` alone (importing json twice is Error 1116). `libc.exit(1i32)` ends a program (import libc). `printFlush()` flushes stdout.

3. **Wire** in `pegasuscore/src/netplay.cone` and `simactor.cone` (pegasuscore must `import jose`; check pegasus-server still links: libcrypto DLL):
   - netplay.cone: tags next to `C_HELLO..C_ADMIT` (line ~33-43): add `S_CHALLENGE = 7u32` (server->client: nonce) and `C_STATEMENT = 7u32`
     (client->server: the statement text). `putStr` caps at 200 bytes with a u8 length, a statement is about 600 bytes, so add a long form
     (u32 length via putU32/r32, cap 1000; reliable messages must stay under MOST_RELIABLE_BYTES = 1100). Add `encodeChallenge(nonce)`,
     `encodeStatement(text)`, extend `ClientSays` (decodeClientSays at ~line 647: add a `text` field; the constructor is positional at 653) and
     `ServerSays` (decodeServerSays ~823: `nonce` field; its constructor is positional too; the final `else if tag != S_JOINED && tag != S_ADMITTED`
     needs S_CHALLENGE added).
   - `ClientRow` (~line 540-580, `make` is positional): add `nonce: String, verified: bool, who: String` (per-world id), `name: String`,
     `guest: bool`, `challengedAt: u64`.
   - `NetStart` (netplay.cone:949, built only by `NetStart.whole()` at 962 plus the callers that set fields): add server `keys: Option[Keyset]`,
     `worldId: String` (audience; default = worldUrl), and client `statements: Option[Statements]` with
     `pub actor trait Statements { pub async fn statementFor(self, nonce: String, sim: Sim) }` (pattern: `WebFetch` in worldfetch.cone:33).
     The server requires statements iff `keys` is Some. The client uses its own idea of the world id, not the server's.
   - simactor.cone: `serverMessage` (line ~914): on first C_HELLO or C_PREPARED when statements are required, make a nonce (jose.b64u of
     randomBytes(16)), `sendReliable(&mut r.conn, &encodeChallenge(...))`, set challengedAt = step. New `C_STATEMENT` branch:
     `checkStatement(text, keys, worldId, row.nonce, nowSeconds())`; on Err -> `self.refuse(k, reason)` (refuse() at ~967 already logs
     `sim: connection N refused: why`; add a line `sim: person N refused: <reason>`); on Ok -> verified = true, store sub and name. Admission is held:
     in `serveJoins` (~977) require `verified` (when required) before `stagePerson`/`admitPerson`; in `admitStaged` (~1011) refuse "a signed
     statement is required" if not verified; a row challenged but not verified after 900 steps is refused "no statement". The admit/joined log lines
     (`sim: person N joined...`, `... admitted ... (name X)`) should carry the per-world id and the statement's name instead of "visitor"; the
     guest's name is "guest" plus the first 4 characters of its id. Keep the old path when keys is None.
   - Client side (`clientMessage` ~1162): on S_CHALLENGE, if `io.net.statements` is Some call `statementFor(nonce, selfactor)`; add Sim behaviour
     `pub async fn statementReady(self, text: String)` that does `sendReliable(c, &encodeStatement(text))` on `net.link`. Without a Statements
     the client answers nothing (the server then refuses it: tested as "no statement").
   - A check inside pegasuscore (netcheck.cone has the existing wire checks) for the encode/decode round trip of the two new messages, with a mutant.
4. **Browser** `pegasus/src/pegasus.cone` + new `pegasus/src/signin.cone`: `--signin EMAIL` (POST /code, read the 6-digit code from stdin, POST /verify,
   store the refresh token in `%LOCALAPPDATA%\Pegasus\signin\refresh.txt`, say plainly it is a stand-in for the OS secret store), `--account-url`
   (default http://127.0.0.1:8480). Plain http through `actorhttp`'s `HttpClient` (see /c/src/cone/packages/actorhttp/src/actorhttp.cone:865-1180:
   `HttpClient.standard().request(RequestHead.make("POST", "/code", "127.0.0.1:8480"), body)` -> Awaitable[Result[httpclient.Response, FetchError]];
   the existing browser fetch actor is `pegasus/src/webfetch.cone`, read it for the response/body API). A `Statements` actor: signed in -> /refresh
   (write the rotated refresh token back) then /statement; not signed in -> a guest statement signed by a device key (32-byte seed in
   `...\Pegasus\signin\device.key`, made on first use) with `claim guest true` and sub = worldPersonId(device secret, world) (device secret also
   made on first use), `makeStatement(&key, "", true, ...)`. Also a headless way to give the code without stdin for the tests (e.g. `--signin-code CODE`).
5. **Server** `pegasusserver/src/pegasusserver.cone`: flags `--account-keys FILE` (a JWK set file; `Keyset.addFromJwks`; fetching /jwks.json over
   http was NOT done: W160 kept the server free of http; say so in the report) and `--world-id ID` (the audience; default the --world-url). Without
   `--account-keys` the old name-at-join path stays.
6. **Tests**: `pegasus/tools/signin-test.ps1` (pattern `pegasus/tools/net-test.ps1`: Start-Process hidden, redirected logs, Wait-Line, kill by PID):
   start accountservice on a random port with a temp db, get a code from its log, sign a person in headlessly, write jwks.json to a file, start
   pegasus-server with `--account-keys` and `--world-id`, join a signed-in client and a guest client, check the server log shows both admitted with
   per-world ids (and that the guest is marked guest), and a join with a bad statement (e.g. a different world id on the client) is refused
   before admission. Add a mutant for the server's admission hold (admit without verified) that the test must catch.
7. `pegasus.exe --checks` exit 0: build with `pegasus/build.ps1` style in this worktree (it refreshes nothing from a worktree), run through
   the repo's usual check command (look at how earlier lanes ran it; `pegasus.exe --checks`).

## The report (step 8)
Write `C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\lane-w274-sign-in-report-2026-12-02.md` (the Write tool; read it first if it exists):
what was seen working with the commands to run it; the stand-ins (console code, token file, JWK file for the server); every new pub name, program and
flag (lists above plus the new ones); what stage 1 still lacks (Google sign-in, the headset's device-code flow, mail sending, passkeys,
export/deletion, age band, OS secret store for the token, fetching the key set over http). Then Edit only the Status cell of row W274 in
`C:\Users\jondg\MyDrive\Incubator\3D Web\lane-queue.md`, starting `review — `.
Before the report: stop every process you started (accountservice, pegasus-server, clients).

## STATE AT HANDOVER 2 (second W274c agent; read this first, it supersedes "Still to do")
Written, committed, NOT yet all compiled:
- Step 3 DONE and compiles (`build-w274.ps1 pegasuscore build`; pegasus-server built release OK with it): netplay.cone (S_CHALLENGE=C_STATEMENT=7, MOST_STATEMENT, putLong/rlong, encodeChallenge/encodeStatement, ClientRow fields nonce/challengedAt/verified/who/name/guest,
  NetStart fields keys/worldId/statements, `pub actor trait Statements {statementFor(nonce, worldId, sim)}`, mutant "statement-short" in putLong), simactor.cone (needsStatement, challenge, judgeStatement, statementTimeouts (900 steps), mayAdmit with mutant "admit-unverified",
  admitStaged hold, log lines "signed in as WHO (NAME[, guest])", client S_CHALLENGE branch, `statementReady` behaviour), netcheck.cone `checkStatementWire` (g in checkConnected) - NOT yet run (`pegasus-server --checks`; also try PEGASUS_MUTANT=statement-short must fail).
- Step 5 DONE: pegasusserver.cone flags `--account-keys FILE` `--world-id ID` (release build compiled). Default world id = --world-url; with `--world FILE` give --world-id explicitly.
- Step 4 WRITTEN, UNCOMPILED: pegasus/src/signin.cone (actors Poster, Signer; flags in pegasus.cone: --signin EMAIL, --signin-code, --account-url, --signin-dir, --guest, --no-statement, --world-id; runSignin; imports json/stdinput/jose added to pegasus.cone).
  A release build of pegasus was started in background writing /c/src/zz-w274/peg-build.log (check it; else run `powershell -File build-w274.ps1 pegasus build --release` and read errors). Likely fixes needed: Request.headers.add, `e` printing, Path.from(&str), Duration/Instant imports, `String.trim`, stdinput.readLine signature (`readLine(line: &mut String) Result[bool, IoErrorKind]`).
- Step 6 NOT STARTED: pegasus/tools/signin-test.ps1. Plan: accountservice exe `accountservice\build\debug\accountservice.exe PORT DB` hidden, stdout to file (set PATH with C:\src\cone\deps\openssl); run `pegasus.exe --signin EMAIL --account-url http://127.0.0.1:PORT --signin-dir DIR` as a .NET Process with redirected stdin, wait for the "the code for E is NNNNNN" line in the service log, write the code to its stdin;
  GET /jwks.json to a file; server `pegasus-server --port P --loopback --world worlds\first.ddd --world-id test-world --account-keys JWKS --steps 1800`; clients (cwd pegasus\, `--no-audio --join 127.0.0.1:P --world worlds\first.ddd --world-id test-world --steps 200 --stand --signin-dir DIR`):
  A signed in (its own dir with the token), B `--guest` (own dir), C `--world-id other-world` (server log "refused: its statement is bad"; no "joined"), D `--no-statement` (server log "refused: no statement" after 900 steps; no "joined"). Expect exactly 2 "sim: person N joined" lines, A's with "signed in as ... (NAME)", B's with "(guest NNNN, guest)".
  Mutant: PEGASUS_MUTANT=admit-unverified on the server must make D joined (3 joined lines) so the test fails. Also run the old path (no --account-keys) once via net-test.ps1 loop to show it still works.
- Step 7: `pegasus.exe --checks` and `pegasus-server --checks` exit 0 (release builds; PATH needs SDL3 and openssl dirs).
- Step 8: report + queue Status cell (see "The report" above).
Note: `R` is a PowerShell alias (Invoke-History): don't name helper functions R. `python -` with no stdin hangs: don't.
