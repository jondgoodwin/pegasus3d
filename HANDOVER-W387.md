# W387 handover #2 (lane 3596, 9 Dec). Branch w387-retire-journal; the worktree's builds (server + exe) are current as of 16:41.
DONE (committed): fixtures pegasus/tools/fixtures/chess-journal(+-snap) from master's --journal; journal code removed (serverstore.cone,
worldjournal writer, killtest/examples, build-w268/mutant-w268, journal-test.ps1, gallery-journal-test.ps1);
pegasuscore/src/journalmigrate.cone + simactor migration; pegasusserver refuses --journal / --journal-snapshot-every (exit 2, names
--store); worldjournal/test.ps1 (15 checks pass); store-test.ps1 case H (both fixtures) PASSES; whole store-test: all passed, 0 FAIL.
NOT YET DONE:
1. Mutants: `pwsh pegasus/tools/store-test.ps1 -Mutant journal-migrate-empty` must FAIL (H); `-Mutant store-skip-recover` must FAIL.
2. B x10 under load (store-test case B; any k=-1 = durability bug: stop and report). Run store-test.ps1 10 times (~3 min each) or see how W346 did it.
3. W346 list (worldstore/killtest.ps1, gallery-store-test.ps1, store-upgrade-test.ps1, worldstore tests), `pegasus.exe --checks`,
   `pegasus-server.exe --checks`.
4. grep -i journal in pegasus/tools/*.ps1, worldstore for stale wording ("journal-test ported" etc.). browser/SERVER.md and server.md had no --journal mentions.
5. Merge into master (C:/src/pegasus3d main checkout), push without force; write Sessions\lane-w387-retire-journal-report-2026-12-09.md with the master hash.
   New public names to list: oldJournalBeside, migratedName, readOldJournal (journalmigrate.cone); readJournal (worldjournal; Record, Recovered kept);
   mutant journal-migrate-empty. Removed: ServerStore, the Journal writer, NetStart.journal/journalEvery, Network.snapEvery.
Notes: in a fresh tree build sqlite first (pwsh sqlite/build-lib.ps1; sqlite/c/out is untracked); builds take 15-30 min under load;
a hook blocks sed -i (use Edit/Write). Test commands for result.json: pwsh -NoProfile -File pegasus/tools/store-test.ps1 ; pwsh -NoProfile -File worldjournal/test.ps1
