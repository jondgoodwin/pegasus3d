# W436 HANDOVER (lane 4267) — worktree C:/src/pegasus3d-wt-4267, branch lane4267-w436 (from master 01c01d5). NOTHING BUILT YET.

Brief: C:\Users\jondg\MyDrive\Incubator\3D Web\Sessions\brief-w436-one-address-and-account-circle-2026-12-12.md. Read it first. Builds/tests only through
`pwsh -NoProfile -File C:\src\zz-cone-module-tools\loaded-run.ps1 -LrBuild -LrLane <N> ...`; real windows with PEGASUS_TEST_WINDOW=away (tools/testenv.ps1).
Never write files with python/sed in Bash (a hook blocks it): use the Edit/Write tools.

## BUG CAUSE (found, for the report)
The strip's identity (`chrome.badge`, playeractor.cone `setBadge`/`heard`) is set ONLY by NEWS_GUEST/NEWS_PRIVATE, which Signer (signin.cone `statementFor`) sends when
a statement is answered to a world's server. Signing in (NEWS_SIGNED_IN) and a kept token at startup never set it, so before any statement the badge is empty
(strip shows nothing/"Sign in" via GUEST), and a world with no server never shows signed-in. `whoIs()` in strip.cone calls the identity "signed in" only if it has a
newline ("alias\nPRIVATE"). Fix at the cause: identity becomes account state, told by Signer on sign-in, on startup with a kept token, and on sign-out.

## DONE (edited, uncommitted-before-this-commit, unbuilt)
- accounts: Query.RefreshRevokeOne (engine.cone, sqliteengine.cone: revoked=2 where token_hash=?1), `AccountStore.signOut(mine, now)` (accounts.cone, after signOutOthers),
  fake engine case + new test lines in accounts/tests/accounts.cone (after the "keepmine" line). accountservice.cone: `POST /signout` {refresh} -> 200 {signedOut:true}, prints
  "account-service: a device signed out (its refresh token was ended)"; unknown token -> 401. A refresh with the ended token then says "this device was signed out".
  Still to do: add a /signout line to accountservice/approved-live-test.ps1 (near line 84) and run accounts tests (`congo test` in accounts/) + that live test.

## DESIGN decided (do this next)
1. signin.cone: Signer gets fields `name`, `email` (append to struct + positional init at line ~295). New `NEWS_WHO = 14u32` ('text' = "name\nemail", "" = signed out) and
   `NEWS_SIGNED_OUT = 15u32`. keepToken: write signedin.txt only if absent (so it can hold the email); sheetVerify: after success write signedin.txt = email, set name/email, tell
   NEWS_WHO BEFORE NEWS_NEW/NEWS_SIGNED_IN; sheetName/choose with an alias: update name, tell NEWS_WHO. newAccess: also keep the `name` field of the /refresh answer.
   `pub async fn restore(self)`: if !guest and a kept token: newAccess() -> name (email from signedin.txt) -> tell NEWS_WHO; else NEWS_WHO "". Call `signer.restore()` in pegasus.cone
   right after `player.identity(...)` (~line 730). `pub async fn signOut(self)`: POST /signout {refresh: jsonInside(keptToken)} with poster; remove signedin.txt, refresh.txt,
   `secretstore.remove(dir,"refresh")` (refresh.sec); access = ""; print "signin: signed out\n"; tell NEWS_SIGNED_OUT. Statements then go as guest (W435's message) automatically.
2. playeractor.cone `heard`: NEWS_WHO text -> chrome.badge = text ("name\nemail") or "GUEST", chrome.guest = text empty, chrome.bump(), print "browser: who: <name> signed in" / "browser: who: signed out".
   NEWS_GUEST/NEWS_PRIVATE keep their log lines ("browser: badge: ... private", tests grep them) and the standing notes, but must NOT touch chrome.badge/guest any more (keep the
   `badge-ignores-statement` mutant returning early). NEWS_SIGNED_OUT: toast "Signed out" (render.toast is "Signed in as X" — add a text variant or a `toastText`; log "browser: toast: Signed out"),
   close sheet, rejoin as guest. overlay.cone:123 and xrscreens.cone:154 use firstLine(labels[0]) so "name\nemail" works for the menu/headset top button; headset button when signed in
   should open the card (BTN_GUEST path: playeractor.cone 2459 and 745 now `openSheet(SHEET_ACCOUNT)` -> change to SHEET_CARD).
3. strip.cone: identity "" or "GUEST" = signed out. `badgeWidthPt`: signed out -> "Sign in" width (also when identity empty, so Sign in always shows); signed in -> 28 (circle).
   `layoutStrip` badge: signed in = 28pt circle (gold-initial style, as the toast/paint in the current signed-in branch: gradient COL_RED->COL_GOLD disc + navy initial), no text; keep
   `s.region(STRIP_IDENTITY...)` and a Label for tests. Add pure check in `checkStripLayout`: the circle exactly when signedIn, no "Sign in" label then.
   ONE ADDRESS: remove the host word/title/path pieces (stripHostWord, lineName, pathPart, hostOf use) -> one text: shield at left (gold; "Local" word stays for a file world per brief
   "Keep the shield: verified for https and 'Local' for a file world"), then the whole address `v.url` as given (file world: the --world path or file:///...; StripView.url is `here`),
   host part (before first '/' after "scheme://") drawn WEIGHT_SEMI COL_INK, rest WEIGHT_REGULAR COL_DIM, scheme dim; cut at the end with an ellipsis (fitText), host never cut unless
   it alone does not fit. Make the layout a pure function (e.g. `addressParts(url, maxChars...)`/fit with faces) with `--checks` for https, file world, long path ellipsis, long host,
   host emphasised. StripView.lineName/address fields may stay (full-view line uses lineName).
4. ACCOUNT CARD = new desk sheet stage `SHEET_CARD = 10u32` (SHEET_REGISTER is 9; check sheet.cone's Sheet.guarded etc. need no change). desksheet.cone: controls DS_CARD_OUT=30, DS_CARD_SWITCH=31,
   DS_CARD_OTHERS=32; `order(stage)` for SHEET_CARD = those three; deskGeoSoft: for SHEET_CARD the card is ~300pt wide at the TOP RIGHT under the circle (x = winW-8-w, y = top+4;
   when `soft > 0.` (headset) centre it instead), contents: initial disc + name (semi) + email (dim) head, rule, three ghost buttons (b.button(..., false)), `f.says` paragraph
   for "Your other devices are signed out." Painting: paintDeskSheet(scrim=false) for SHEET_CARD (overlay.cone line ~596: `view.listKind != SHEET_CARD`), and draw focus ring for buttons that
   have FLAG_FOCUS (button `lit` also when focused). Player (`sheetCore`, playeractor.cone ~541-610): clicks on DS_CARD_OUT -> g.signOut(); DS_CARD_SWITCH -> signOut then
   openSheet(SHEET_EMAIL) (explicitly Sign in; knownBefore stays true); DS_CARD_OTHERS -> g.signOutOthers() (NEWS_OTHERS_OUT with sheet.up && stage==SHEET_CARD -> sheet.show(SHEET_CARD, text));
   hit == DS_OUTSIDE closes the card (only for SHEET_CARD; other sheets stay modal); Esc already closes (shell ESC_CANCEL_SHEET); Up/Down move focus (like Tab/Shift+Tab) for SHEET_CARD;
   Enter (`deskSend`) runs the focused control. Add SHEET_CARD to desk checks (deskcheck.cone line 24 stage list; keep SHEET_ACCOUNT there, the stage stays in code).
   stripPress STRIP_IDENTITY: signed out -> openSign(); signed in -> openSheet(SHEET_CARD, "") (replace the profiles-menu branch, playeractor.cone ~1323).
   Tab-reach: strip controls are NOT Tab-reachable today (Tab is the input map's), so I decided only: inside the open card Tab/Shift+Tab/Up/Down/Enter/Esc work. Say so in the report
   (suggest a later strip-focus lane); if cheap, also open the card with a key.
5. Tests (tools/*.ps1 style; read signin-test.ps1 & sheet-desk-test.ps1 for the scripted sheet `PEGASUS_SHEET=<step>,<email>` + 'drive' scripts in tools/drive/): add `tools/account-circle-test.ps1`:
   sign in by scripted sheet -> log shows "browser: who:" and strip Label/`--checks` pure; restart with kept signin -> signed in again before any statement; mutant (e.g. PEGASUS_MUTANT=who-not-told
   in `restore`) must FAIL; sign out from the card (drive click) -> signedin.txt & refresh.sec gone, account log has "a device signed out", refresh with old token refused (post /refresh via
   Invoke-RestMethod -> 401), strip shows Sign in; switch account -> Sign in sheet open (log "browser: sheet: ..."). Existing: sheet-desk-test, signin-test, closed-door-test, xrsim-test,
   merge-checks must still pass (drive scripts click the strip's Sign in at the top right: its position changes only if badge width changes, badgePt for "Sign in" unchanged).
6. Pictures: C:\src\browser-look\look.html — one address in the strip + circle; add signed-in strip and open card; render headless to Sessions\look-2026-12-12\ and compare (w429-compare.py,
   tools/w429-shots.ps1, tools/drive/w429-shots.drive are the previous way) at scale 1.0/1.25 x 1280x720/1920x1080.
7. Report: Sessions\lane-w436-address-and-account-report-2026-12-12.md (bug cause above; new public names: NEWS_WHO, NEWS_SIGNED_OUT, Signer.restore/signOut, SHEET_CARD, DS_CARD_*,
   AccountStore.signOut, Query.RefreshRevokeOne, POST /signout; strings "Sign out", "Switch account", "Signed out", "Sign out my other devices"; deploy: accountservice AND pegasus both).
   Merge: rebase on master (W435 also touches playeractor.cone), rerun, push without force, result.json outcome report with branch/head/worktree/tests.

---
# UPDATE by lane 4271 (second handover) — still NOTHING BUILT. All edits below are uncompiled; expect compile errors to fix first.
Never run `cat >` / heredoc with stdin in Bash (hung 10 min); use Edit/Write tools, not sed/python.

## Done by 4271 (edited, uncompiled)
- signin.cone: NEWS_WHO=14, NEWS_SIGNED_OUT=15; Signer fields `name`,`email`; `tellWho()`, `restore()`, `signOut()` (POST /signout, removes refresh.txt, refresh.sec via secretstore.remove, signedin.txt); keepToken writes signedin.txt only if absent; sheetVerify sets name/email, writes email into signedin.txt, tellWho BEFORE NEWS_NEW/SIGNED_IN; sheetName tells who; newAccess keeps `name` from /refresh. (Check: in sheetVerify the param `email` shadows the field: I used self.email.)
- pegasus.cone: `signer.restore();` after player.identity(...).
- playeractor.cone: `heard`: NEWS_GUEST/PRIVATE only log (no badge change); NEWS_WHO sets chrome.badge ("name\nemail" or "GUEST") via setBadge, logs "browser: who: <name> signed in" / "browser: who: signed out"; mutant `who-ignored` returns early (use it as the bug-back mutant in the test); NEWS_SIGNED_OUT closes card, toast "Signed out" (render.toast("\nSigned out")), rejoin; NEWS_OTHERS_OUT keeps SHEET_CARD; `cardUp()`, `cardDo(which)` (OTHERS -> signOutOthers; OUT/SWITCH -> close sheet, signOut; SWITCH then knownBefore=true, openSheet(SHEET_EMAIL), log "browser: sheet: switch account: sign in"); openSheet puts chrome.badge in sheet.d.who for SHEET_CARD; stripPress STRIP_IDENTITY: signed out -> openSign(), signed in -> openSheet(SHEET_CARD) + log "browser: sheet: account card"; BTN_GUEST signed in -> SHEET_CARD; sheetCore: Up/Down move focus in card, click outside closes card, card button clicks -> cardDo; deskSend for SHEET_CARD -> cardDo(focus).
- desksheet.cone: SHEET_CARD=10, DS_CARD_OUT/SWITCH/OTHERS=30/31/32, PK_AVATAR, order(), `initialOf`, `cutDots`, `cardGeo` (top right, 300pt; centred when soft>0), paint avatar, focused button looks lit; toast helpers `toastLead/toastWho` ("\n"-prefixed name = whole words).
- overlay.cone: scrim off for SHEET_CARD. deskcheck.cone: SHEET_CARD added to stages (9, with f.who set).
- strip.cone (PARTLY): added `stripSignedIn(identity)`, `CIRCLE_PT=28u32`; whoIs returns signedIn = stripSignedIn (name = first line, under = email); badgeWidthPt: signed out -> "Sign in" width (always, even identity ""), signed in -> CIRCLE_PT; `NAME_MAX_PT` removed (layoutStrip's signed-in branch still uses it and who.under: MUST be rewritten).
- accounts/accountservice: POST /signout (from 4267), not yet built/tested.

## STILL TO DO (in order)
1. strip.cone: replace layoutStrip's pill drawing (line ~290-320: stripHostWord/hostOf/withoutScheme/lineName/pathPart) with ONE address: shield, "Local" gold word only for a file world, then pure `addressLayout(faces,url,sc,roomPx) -> AddressDraw{scheme,host,rest,hostWeight=SEMI,hostRgb=COL_INK,restWeight=REGULAR,restRgb=COL_DIM}`: split at "://" and first '/'; fits whole -> as is; else cut only `rest` with fitText (ellipsis); if scheme+host too wide drop scheme; if host alone too wide fitText(host). Delete stripHostWord + its checks (strip.cone ~736-742) and add checks: https, file world (url as given, no host emphasis), long path cut with "...", long host, host weight>rest weight && rgb differs, measured width <= room. Badge drawing: signed in = 28pt disc (gradient COL_RED->COL_GOLD, as before) + navy initial (use initialOf from desksheet.cone, or the existing UTF-8 initial code), region STRIP_IDENTITY b.x,b.y,28,34 (disc centred in it), NO text, no "Sign in" label; signed out unchanged. Update stripCase identities (GUEST / "Jon\njon@x.test" / long name) and add a pure check: s.labels holds "Sign in" exactly when !stripSignedIn, circle (a drawn STRIP_IDENTITY of width 28) exactly when signed in. Mutant `who-ignored` is separate (Player).
2. grep other users of whoIs/NAME_MAX_PT/stripHostWord/"PRIVATE" identity: renderactor.cone:1944 wristBadge(identity), overlay.cone:81 firstLine, xrscreens.cone:154 (headset menu top button: shows firstLine(labels[0]) — "name\nemail" works; signed out "GUEST").
3. Build via loaded-run (`pwsh -NoProfile -File C:\src\zz-cone-module-tools\loaded-run.ps1 -LrBuild -LrLane 4271 pwsh -NoProfile -File pegasus\build.ps1`), fix compile errors; `--checks`; accounts tests (`congo test` in accounts/) + add /signout line to accountservice/approved-live-test.ps1 (~line 84) and run it.
4. tools/account-circle-test.ps1 (see 4267's design item 5 above), run sheet-desk-test, signin-test, closed-door-test, xrsim-test, merge-checks (they may grep old log lines "browser: badge: ..."; those lines are kept).
5. Pictures (browser-look\look.html, render to Sessions\look-2026-12-12\, compare 1.0/1.25 x 1280x720/1920x1080), report, rebase on master (W435), push without force, result.json outcome report with branch/head/worktree/tests.

---
# UPDATE by lane 4275 (third handover) — BUILT and compiling. Head: see `git log -1` (commit "W436 WIP 4275").
Run builds/tests ONLY via `bash C:/src/zz-lanes/4275/lr.sh <logname> <command...>` (wraps loaded-run -LrBuild -LrLane; do NOT write "loaded-run.ps1" in the Bash command line itself: ancestor-count nesting guard refuses it). Use a lane number of your own: edit lr.sh. Background `&` subshell notifications fire early; poll the log's "EXIT" line instead.
Build: `bash lr.sh buildN pwsh -NoProfile -File pegasus/build.ps1` (first-ever link needed `sqlite/build-lib.ps1` — already done in this worktree; ~13 min under load). acc.ps1 in C:/src/zz-lanes/4275 = accounts `congo test` + accountservice debug build + approved-live-test.

## Done and PASSING (on this tree)
- strip.cone: one address (addressLayout, pieceWidth, AddressDraw), 28pt circle, checks; `pegasus.exe --checks --no-audio` exit 0 (log C:/src/zz-lanes/4275/checks2.log).
- accounts `congo test`: 1 passed (accounts.out now 604 checks); store.cone has new `Door.signOut` wrapper.
- accountservice builds; approved-live-test.ps1 has /signout lines + SignIn waits for a NEW code.
## OPEN
1. approved-live-test: ONE failing check "a device signs out" (line ~94: POST /signout with $c.refresh not 200). Others in that block pass (unknown token 401 ok; refreshing with the token afterwards 401 — that may be only because $c.refresh is empty!). Debug: print the response code/body and $c.refresh; maybe $c = SignIn returns before a code, or /signout is shadowed by an earlier route match in accountservice.cone (path check order; also check account.log for "a device signed out").
2. tools: pegasus/tools/account-circle-test.ps1 (written, UNRUN) + drive/circle-in|circle-restore|circle-switch.drive (UNRUN; click coordinates 1220,22 for the circle at 1280 width, card focus starts at first button: Down,Down,Enter = other devices). Run it (`pwsh -NoProfile -File tools\account-circle-test.ps1` from pegasus/ — via lr.sh with cwd issue: lr.sh cds to the worktree root, so pass `pwsh -NoProfile -Command "Set-Location pegasus; ./tools/account-circle-test.ps1"`), fix. The mutant run is 'who-ignored'.
3. Then run existing: sheet-desk-test, signin-test, closed-door-test, xrsim-test (pegasus/tools), `tools/merge-checks.ps1` as far as time allows. NOTE signin-test etc. may need accountservice/pegasusserver built in this worktree (sheet-desk-test falls back to C:\src\pegasus3d's exes, which lack /signout — account-circle-test needs THIS worktree's accountservice\build\debug (built) so set Start-Stack accordingly: $root is used; pegasusserver release exe not built here → falls back to main for BOTH; fix by choosing only the server from main).
4. Pictures (browser-look\look.html -> Sessions\look-2026-12-12\, compare), report Sessions\lane-w436-address-and-account-report-2026-12-12.md (bug cause in section 1 above; new public names listed in item 7 above plus addressLayout/AddressDraw/stripSignedIn/CIRCLE_PT/Door.signOut), rebase on master (W435 touches playeractor.cone), push without force, result.json outcome report with branch lane4267-w436/head/worktree/tests (tests: `pwsh -NoProfile -File pegasus\build.ps1`, `pwsh -NoProfile -File pegasus\tools\account-circle-test.ps1`, ...).
