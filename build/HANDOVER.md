# W336 handover (lane 3450), 9 Dec 2026

Brief: C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-w331-accounts-links-reset-device-2026-12-09.md
Worktree C:\src\pegasus3d-wt-w336, branch w336-accounts-next (from w324-invites). Build/test: `pwsh -NoProfile -File build-w274.ps1 PKG test`
(builds are slow, 5-11 min under load; run in background and read the output file). Hooks block `python - <<` file writes: use the Edit tool.

## Done (committed, NOT YET COMPILED except jose)
- jose: `scrypt(password, salt, n, r, p, outLen) Option[List[u8]]` over EVP_PBE_scrypt; jose test passes (24 checks in 4 cases, RFC 7914 vector). jose.out updated.
- accounts/src/engine.cone + sqliteengine.cone: new Queries LockDrop, DeviceInsert, DevicesPurge, DeviceByUser, DeviceByHash, DevicePoll,
  DeviceAnswer, DeviceSpend, MissInsert, MissesSince; new tables `devices`, `misses` (SQL written, untested).
- accounts/src/accounts.cone (never compiled yet; expect typos): pub `hashCode`, `codeMatches`, `codeIsOld` (scrypt format 52 bytes:
  1,logN,r,p,salt16,hash32; old 32-byte SHA-256 still verifies, rehashed in tryLock on right entry; LOCK_LOG_N=14 untimed: measure,
  aim ~50 ms, report); `FRESH_NONCE` access token from /verify (so "fresh sign-in younger than 10 min" = that token, which lives 10 min);
  `Bearer.fresh`; `session(..., fresh, now)`; `resetLock(access, code, now)` (empty code clears + revokes own profile's scoped tokens);
  `aboutInvite(token, now) -> InviteInfo`; device grant: `startDevice(now) -> DeviceStart`, `answerDevice(access, userCode, profile, code,
  approve, client, now) -> bool`, `pollDevice(deviceCode, now) -> Session` (refusal text = RFC 8628 error word: authorization_pending,
  slow_down, expired_token, access_denied, invalid_grant); `with5`, `userCodeOf`, pub structs InviteInfo, DeviceStart.
  CHECK: markers for mutants: salt, rehash, resetscope, resetage, resetends, aboutclaimed, aboutlapsed, misslimit, slowdown, devicelock, once, devicescope.

## Left
1. accounts/src/store.cone: add behaviours resetLock, aboutInvite, startDevice, answerDevice, pollDevice (each `accounts.X(...view())`).
2. Compile accounts; fix errors. Update header comment of accounts.cone.
3. accounts/tests/accounts.cone: MemEngine needs the 10 new Queries (new tables M_DEVICES: hash,user,created,expires,interval,last_poll,state,account,profile;
   M_MISSES: client,created; LockDrop must really delete the row; M_TABLES 13->15). New cases: scrypt hash (two same codes differ via pub hashCode;
   wrong refused; old SHA-256 via codeMatches/codeIsOld; rehash observed with a test-only decorator Engine recording LockPut blob length, first LockPut
   rewritten to sha256), reset (fresh ok; refreshed access token refused; scoped refused; clear ends scoped sessions), link/about (names inviter; after
   openInvite reveals nothing; lapsed nothing), device e2e (pending -> approve -> tokens; tokens refused by holderOf; second poll refused;
   too-fast poll slow_down; 5 wrong user codes per client -> refused; denied; own profile needs lock code). Update accounts.out.
4. accountservice/src/accountservice.cone: routes `POST /lock/reset {"code"}`, `POST /device`, `POST /device/token`, `POST /device/approve`
   ({"user_code","profile","lock","approve"}), `GET /i/<token>` (HTML, escape alias; unknown -> same "not available" page), `GET /invites/about/<token>` (JSON, 404 when gone),
   `GET /activate` (HTML+JS: email -> /code, /verify; user code; GET /profiles select; lock; confirm/deny). POST /invites also returns "link" =
   base + "/i/" + token; flag `--public-url URL` (default http://127.0.0.1:PORT). HTML needs `import http use ResponseHead;`
   `var head = ResponseHead.make(200u16); head.headers.add("Content-Type", "text/html; charset=utf-8"); HttpResponse.of(head, body)`;
   add Cache-Control no-store, X-Frame-Options DENY, Referrer-Policy no-referrer. Client address for approve: clientOf(&req.peer). Dates: write a small epoch->UTC text fn.
   NB POST routing currently reads a JSON body first for every POST and 400s on non-JSON; GET routes are before that.
5. pegasusserver (pegasusserver/src/pegasusserver.cone ~l.103, 142, 210): add `--dev-names`; without `--account-keys` and without it, refuse to start
   with a clear message (exit 2). Update signin-test.ps1 / other scripts that start a server without keys (grep `--world` starts: signin-test.ps1, mutant-w310?, tools) to pass --dev-names; usage text.
6. Mutant script mutant-w336.ps1 (pattern of mutant-w324.ps1, Edit-Mutant on a copy of accounts): fixed salt (`randomBytes(LOCK_SALT_LEN); // CHECK:salt`),
   resetage (`if !who.fresh`), reveal after claim (aboutclaimed), no scope on device tokens (devicescope), device code good twice (once). Run each; report.
7. Run: `accounts test`, mutant-w274.ps1 accounts accounts.cone, mutant-w324.ps1, mutant-w310.ps1 (case counts change), signin-test.ps1, `pegasusserver --checks`, `pegasus --checks`.
   Existing tests may check the access nonce / hash length of lock (grep "hashOf\|nonce" in tests).
8. Report: Sessions\lane-w336-accounts-next-report-2026-12-09.md: measured scrypt ms, tests, judgement calls (below), new public names, words on the two pages.

## Judgement calls so far
- "Fresh sign-in younger than 10 minutes" = access token with nonce "fresh" (given only by /verify; expires in 10 min, ACCESS_LIFE); refresh gives ordinary tokens.
- Clearing the code ends scoped sessions of the holder's own profile (the code guards it); replacing does not end them.
- Unknown/used device code -> `invalid_grant`; slow_down also adds 5 s to the stored interval (RFC 8628 3.5).
- Device approval of an invited profile refused; own profile needs the profile code if set; other profiles need none.
- user code alphabet BCDFGHJKLMNPQRSTVWXZ (20, no vowels).
- Gap: nothing limits how many pending devices `POST /device` makes (expired ones are purged on each start).
