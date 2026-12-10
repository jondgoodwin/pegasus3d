# W393 handover (lane 3564), 9 Dec 2026

Branch `w336-accounts-next`, worktree `C:\src\pegasus3d-wt-w336`. origin/master (head 9826378 at 16:00) is MERGED into it (merge commit df71761; conflicts by hand: pegasus/tools/https-test.ps1, pegasuscore/src/netplay.cone `NetStart.whole()` (both `store` and `allowGuests`), pegasusserver/src/pegasusserver.cone (--dev-names and --allow-guests beside --key-dir; keys-or-dev-names refusal beside the journal/store check), build/HANDOVER.md (master's)). Not pushed.

## Done (all measured)
- Honest mutant verdicts: `mutant-lib.ps1` (caught only if compiled, finished within MUTANT_LIMIT_SEC, a named check failed; else did not compile / timed out / survived / failed but no named check). Used by mutant-w336, w324, w310, w274.
- Phishing guards: DEVICE_LIFE 300; devices keep kind + asked_from; `lookDevice`, `POST /device/lookup` (Bearer), /activate step 3 shows kind, address, time and "Only confirm if you are holding that device now"; `POST /device` takes optional {"kind"}.
- accounts test 452 checks ok; mutants: w336 15/15 caught (salt, rehash, resetage, resetscope, resetends, aboutclaimed, aboutlapsed, devicescope, once, slowdown, devicelock, misslimit, devicelife, showsignin, showkind); w324 newid caught; w310 both caught, outside/notxn pass; w274 6/6 caught (first runs were spoiled by another lane rebuilding C:\src\cone's conec at 15:08 and showed "did not compile"/"timed out"; reruns with MUTANT_LIMIT_SEC=2400 are the figures).
- After the merge: accountservice debug built; pegasusserver and pegasus release built; `pegasus --checks` exit 0; `pegasusserver --checks` exit 0 (needs >300 s on the loaded machine); `signin-test.ps1` PASSED; `accountservice/device-live-test.ps1` PASSED (16 checks, live service).

## Left
1. scrypt alone: `tools/scryptbench` is built (`build/sb.ps1 run` runs it). The dispatcher runs it from timed-request.json in a quiet window; read its output (log2 N 12..15, r 8, 20 runs, min/median/max ms). Pick the log2 N whose median is nearest 50 ms, set `LOCK_LOG_N` in accounts/src/accounts.cone (default is 14), keep tests at cost 4, re-run `build\runacc.ps1` (accounts test; update tests/accounts.out only if counts change), commit.
2. `git fetch origin`; if origin/master moved, merge it, list conflicts; rebuild pegasusserver if sources it uses changed; push `git push origin w336-accounts-next:master` (no force).
3. Report `Sessions\lane-w393-accounts-verify-report-2026-12-09.md` (a draft stands there) with the scrypt figures and pushed hash; result.json outcome report.

## New public names
Cone: `DeviceInfo` (kind, from, asked, expires), `Accounts.lookDevice`, `AccountStore.lookDevice`, `DEVICE_KIND_MOST` (private const), `startDevice(kind, client, now)` (signature changed); query `DeviceShow`; route `POST /device/lookup`; optional body {"kind"} of `POST /device`; columns `devices.kind`, `devices.asked_from` (an old accounts.db needs them added: none is in use yet). Scripts: mutant-lib.ps1, accountservice/device-live-test.ps1, tools/scryptbench.
