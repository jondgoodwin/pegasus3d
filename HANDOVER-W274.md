# HANDOVER W274 (sign-in proof of concept), worktree C:\src\pegasus3d-wt-w274, branch w274-sign-in (from d09d5e5)

Brief: the lane prompt (the 3D Web session's W274): sqlite binding; account service program; browser `--signin EMAIL` and statements;
pegasusserver checks statements at join; tests each with a mutant; `pegasus.exe --checks` exit 0; report at
`C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\lane-w274-sign-in-report-2026-12-02.md`; then Status cell of row W274 in
`...\3D Web\lane-queue.md` (start with `review — `). No push, no merge, nothing on Jon's server. Read the proposal only at lines 151-231.

## Done and committed
1. `sqlite/` package (commit "W274: sqlite package"): SQLite 3.54.1 amalgamation vendored in `sqlite/c/` (SHA3-256 checked, see
   COPYRIGHT.txt), `sqlite/build-lib.ps1` builds `sqlite/c/out/sqlite3.lib` (run it once in a fresh worktree; out/ not committed),
   `sqlite/src/sqlite.cone` (pub: `version`, `Db` {open, exec, prepare, begin, commit, rollback, changes, close}, `Stmt` {bindNull,
   bindInt, bindText, bindBlob, step, reset, clearBindings, colType, colIsNull, colInt, colText, colBlob, close}, `COL_*`), test
   `sqlite/tests/sqlite.cone`: 20 checks pass (WAL, synchronous FULL, typed reads, commit/rollback, reopen).
2. `build-w274.ps1 PACKAGE [congo args]` builds/tests a package with the default compiler (C:\src\cone), BelowNormal. Run
   `powershell -File build-w274.ps1 jose test`. A new test needs `... test NAME --bless` once to write `tests/NAME.out`
   (check it, then `git add -f` it, .out files are git-ignored).

## In progress (committed as WIP, does not compile yet)
`jose/` package: `jose/congo.toml` (links libcrypto from ../../cone/deps/openssl, runtime libcrypto-3), `jose/src/jose.cone`,
`jose/tests/jose.cone` (base32, RFC 8032 vector 1, per-world id, statement checks: tampered, wrong audience, stale nonce, expired,
unknown kid, alg none, guest, guest-that-says-not-guest).
- FIRST FIX: `pub` is a keyword in Cone; rename the variable/parameter `pub` to `pk` at jose.cone lines 33 (extern param), 147-149,
  163/167, 181/185, 190/193, 315/320/328/334. Then fix whatever else the compiler says (I guessed at: `List.resize(n, v)`,
  `&str` passed where `&Array[u8]` is wanted, `String.slice`/`len()` in the test's `refusedFor` (use a byte loop or `String.find`
  if it does not exist), `Option || fallback` for json getters (used `textOf` helper), `Json.i64Or/boolOr`, `Timestamp.now().unixSeconds()`,
  `print <- e` style `line <- e` for AnyError).
- Then add mutant markers: put `// CHECK:sig`, `// CHECK:aud`, `// CHECK:nonce`, `// CHECK:exp`, `// CHECK:alg` at the end of the
  five refusing `if` lines in `checkStatement` and write `mutant-w274.ps1` that, in a COPY of the package, deletes one marked line
  at a time and runs the tests, which must fail each time (pattern: `C:\src\pegasus3d-wt-w268\mutant-w268.ps1`).
- `Keyset.addFromJwks`, `Keyset.publish`, `makeStatement`, `checkStatement`, `worldPersonId`, `SigningKey`, `verifyEd25519`,
  `signJws`, `b64u/unb64u`, `base32`, `randomBytes`, `jwkOf`, `nowSeconds` are the pub names so far.

## Still to do (design decided)
3. **Account service** `accountservice/` (executable; imports sqlite, jose, actorhttp server as in
   `C:\src\cone\packages\actorhttp\examples\serve.cone`; 127.0.0.1 only). Tables: `accounts(id blob 16, email unique, display_name,
   created)`, `ways_in(account_id, kind, subject)`, `codes(email, code_hash, expires, attempts, used)`, `refresh(token_hash unique,
   account_id, expires, revoked)`; the secret for per-world ids and the Ed25519 signing key kept in a `meta` table (or files beside the db).
   Endpoints: `POST /code {email}` (prints the 6-digit code on the console; rate limit per email and per minute), `POST /verify
   {email, code}` (code single use, 5 attempts then locked; answers refresh token + access token; makes the account on first use),
   `POST /refresh {refresh}` (rotates: old one revoked, new one stored hashed with sha256), `POST /statement {world, nonce}` with
   `Authorization: Bearer ACCESS` -> JWS (aud = world id, sub = `worldPersonId(secret, world)`, name, nonce, exp = now+300),
   `GET /jwks.json`. Access token: a JWS signed by the same key with `typ` access, 10 minutes. Tests: code not reusable, attempt limit.
4. **Wire** (in `pegasuscore/src/netplay.cone` and `simactor.cone`): new server->client reliable `S_CHALLENGE` (nonce, sent when the
   server takes C_HELLO or C_PREPARED, only if the server requires statements) and client->server `C_STATEMENT` (statement text).
   A client row is not admitted (neither `admitPerson` in serveJoins nor `admitStaged` on C_ADMIT) until its statement checked;
   a bad one -> `self.refuse(k, reason)` and a log line `sim: person N refused: <reason>`; a good one -> the per-world id and name
   replace "visitor" in the admit log line. Keep the old path when the server has no key set (flag). New `NetStart` fields (it is built
   in one place, `NetStart.whole()`, netplay.cone:962): server `keys: Option[Keyset]` and `worldId: String`; client
   `statements: Option[Statements]` where `pub actor trait Statements { async fn statementFor(self, nonce: String, sim: Sim) }`
   (pattern: `WebFetch` in worldfetch.cone); the client answers the challenge by calling it, and it calls back
   `sim.statementReady(text)` which sends C_STATEMENT. The client uses its own idea of the world id, not the server's.
   `pegasuscore` must `import jose` (check that does not break `pegasus-server`'s link: libcrypto DLL is copied beside it).
5. **Browser** (`pegasus/src/pegasus.cone`, new `pegasus/src/signin.cone`): `--signin EMAIL` (prompt for code on stdin, call /code and
   /verify through `actorhttp`'s plain http client to `--account-url` default http://127.0.0.1:8480, store the refresh token in
   `%LOCALAPPDATA%\Pegasus\signin\refresh.txt`, say it is a stand-in for the OS secret store); on `--join`, an `Statements` actor:
   signed in -> /refresh then /statement; not signed in -> guest statement signed by a device key kept in the same folder
   (`device.key` seed, plus a device secret for the guest's per-world id), claim guest true, `makeStatement(..., embed=true)`.
6. **Server** (`pegasusserver/src/pegasusserver.cone`): new flag `--account-keys FILE|URL` (a JWK set; a file is the simple version,
   fetching http://127.0.0.1:8480/jwks.json needs the http client in the server's package, W160 kept the server free of http: say which
   was done) and `--world-id ID` (the audience; default the --world-url). Without the flag the old name-at-join path stays.
7. **Tests**: loopback join signed-in and guest (script `pegasus/tools/signin-test.ps1`, pattern `net-test.ps1`), a bad statement
   refused at join, `pegasus.exe --checks` exit 0 (build `pegasus\build.ps1` style in this worktree, it refreshes nothing from a worktree).
8. Report file and the lane-queue Status cell (see top). The report lists every new pub name and flag, the stand-ins (console code,
   token file in browser local data, server keys from a file if so), and what stage 1 still lacks (Google sign-in, device-code flow for the
   headset, mail sending, passkeys, export/deletion, age band).

## Notes learned
- Hooks block `sed -i`, python write-mode and `perl -pi`; use the Edit tool (Read the file first if it was made by a shell heredoc).
- The compiler can build a package test in about a minute; the .out file must be blessed once.
- OpenSSL ED25519 NID is 1087; `cryptohash` has `hmacSha256`, `sha256`, `constantTimeEq` in Cone.
- Scratch: C:\src\zz-w274 (holds the sqlite download).
