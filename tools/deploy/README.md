# Deploying to the web3d box (W423)

`deploy.ps1` puts a pegasus3d commit on the box (`ubuntu@40.87.21.70`, key `~\.ssh\id_ed25519_azure_jondgoodwin`), builds it there,
and switches the hub, chess and the account service to it. Run from the laptop, in the repository root.

```
pwsh -NoProfile -File tools\deploy\deploy.ps1 -Hash H [-What server,accounts,worlds] [-Units] [-DryRun] [-WorldsDir DIR]
pwsh -NoProfile -File tools\deploy\deploy.ps1 -Units [-DryRun]       # only the unit and env files
pwsh -NoProfile -File tools\deploy\deploy.ps1 -Rollback [-What ...]  # point `current` back, restart
```

`-DryRun` prints every command and runs only read-only ones (ssh `cat`, `ls`, `stat`, `df`, `readlink`, `systemctl cat` and
`is-active`, `sudo -n true`, `git`, the lock's `status`). Always start with one.

## What a deploy does
1. Refuses a commit whose archive holds a key, a database, a store or the SMTP env file (`Find-SecretFiles` in `deploy-lib.ps1`).
2. Stops if the box has under 5 GB free (`-MinFreeGB`). Each tree is about 300 MB.
3. Takes the shared lock `3dweb-deploy-build` (`linuxlock.sh`, beside Cone's nightly); released at the end, also on failure.
4. Sends `git archive H` to `~/pegasus/deploy/<7 digits>/src`, and runs `remote/build.sh` there under `nice -n 10`:
   `pegasusserver` and `accountservice` release, `pegasusserver --checks`, the
   package tests (jose, noiseprotocol, worldstore, accounts). Binaries go to `deploy/<tree>/bin/`. The Cone compiler is **reused**
   from `~/pegasus/cone-933246185` (`-Cone` names another); the script does not build a compiler.
5. Only if all passed: switches the symlink `~/pegasus/current` to the new tree (writing the tree it replaced into `deploy/PREVIOUS`).
   On the first deploy the replaced "tree" is `~/pegasus/live`, whose `bin/` holds the hand-built binaries: that is the first rollback.
6. With `-Units`: installs the unit and env files that differ (old ones kept as `.bak-<time>`), `daemon-reload`.
7. Restarts the units named, one at a time (`server` = hub then chess; `accounts`; `worlds` = none) and checks each: the world
   servers' journal must say "Serving"; `curl` on `/accounts/` must give 200 or 404, not 502. A unit that fails its check rolls
   everything back at once and the script stops.
8. Keeps the newest 3 trees in `~/pegasus/deploy/`; deletes older ones (never the new one nor `current`). Then prints what it did and the rollback command.

`-What worlds -WorldsDir DIR` sends the `.ddd` and `.png` files of DIR to `~/pegasus/live/worlds` and `/var/www/web3d/worlds`; it never sends `*.state.ddd`.

## The units and flags are in the repo
`units/*.service` go to `/etc/systemd/system/`, `env/*.env` to `/etc/pegasus/`. The units run `~/pegasus/current/bin/...` and read their
flags from the env file, so a flag change is a one-line diff of `env/*.env`, then `deploy.ps1 -Units` and `-What` the restart
(`deploy.ps1 -Units` alone installs but does not restart; restart with `sudo systemctl restart <unit>`, or deploy).
Keys, database and the SMTP env file stay on the box: `live/keys` (`--key-dir`), `live/data/accounts.db`, `live/secrets/pegasus-smtp.env`.

## First-deploy checklist
1. `deploy.ps1 -Hash H -Units -DryRun`: read the unit diffs (the expected changes: `EnvironmentFile`, `current/bin` instead of `live/bin`,
   the flags moved out of `ExecStart`), free space, trees, the lock.
2. Edit `env/accounts.env` if the sign-in should be approved-only: swap the comment between the two lines and put the owner's email in
   place of `OWNER_EMAIL_HERE` (do not commit the address; edit the box's `/etc/pegasus/accounts.env` by hand after install, or
   keep it uncommitted locally).
3. `sudo -n true` must print `sudo-ok` in the dry run (the script needs passwordless sudo for the units, `/etc/pegasus`, nginx's worlds dir).
4. `deploy.ps1 -Hash H -Units`. The build takes about 10 minutes beside the nightly.
5. Check `https://web3d.jondgoodwin.com/accounts/` and a hub join.

## Roll back
`deploy.ps1 -Rollback -What server,accounts` (it points `current` at `deploy/PREVIOUS` and restarts). By hand, on the box:
`ln -sfn <old tree> ~/pegasus/current && sudo systemctl restart pegasus-world-hubserver pegasus-world-chess pegasus-accounts`.
A unit file is rolled back from its `.bak-<time>` beside it, or from an older commit of `units/`.

## Logs
`journalctl -u pegasus-world-hubserver -u pegasus-world-chess -u pegasus-accounts -f` on the box. Build logs: `~/pegasus/deploy/<tree>/test-<package>.log`.

## Tests
`pwsh -NoProfile -File tools\deploy\test-deploy.ps1` (hash checks, the keep-3 prune list, secret files, the unit diff);
`pwsh -NoProfile -File tools\deploy\mutant-w423.ps1` (mutant `prune-current`: the test must fail on it).

## Installing Pegasus, its linter and the servers: `tools\update.ps1`

`pwsh -NoProfile -File C:\src\pegasus3d\tools\update.ps1` installs the latest master. `-Commit <40 hex>` installs that commit of
master (the nightly run's), built in `C:\src\pegasus3d-publish`; `-BuildOnly` installs nothing. With `-Commit` it never goes back
(a newer installed commit: exit 0, nothing done), and leaves alone a side that already has the commit with the same Cone. Only one
runs at a time. Exit 0 means everything is in place or there was nothing to do; the last line says which. `-Commit` needs the
main checkout's `update.ps1` to be one that has it: run it once without `-Commit` (or `git pull`) after this arrives.
`tools\update-test.ps1` tests it with a pretend repository, server and folders.

## Worlds from their own repository

`ssh` to the box and run `~/pegasus/live/bin/publish-worlds.sh [<commit>] [--no-restart]` (source: `tools/deploy/remote/publish-worlds.sh`; `update.ps1` puts it there with the servers it installs): with a key that can only read, it publishes that commit of island-worlds' master, or the latest, the worlds named at its top (chess on 40002, the bird gallery on 40001) and the parts they use, and restarts the servers of those that changed. The published commit is in `~/pegasus/live/published.commit`; an older commit than that is passed over (exit 0). A server that isn't active afterwards makes the exit code nonzero, and the copy before is in `live/published.old`. Saved states are never touched. A copy from before `<commit>` ignores it and publishes the latest, so run `update.ps1` first. `-What worlds` above stays for the old hub's files. `tools/deploy/test-publish-worlds.sh` tests it, and `update-server.sh`'s install step, on any Linux shell.
