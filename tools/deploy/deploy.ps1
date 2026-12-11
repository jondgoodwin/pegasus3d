# Deploys a pegasus3d commit to the web3d box (W423). Run from the laptop. See README.md for the first-deploy checklist and rollback.
#   deploy.ps1 -Hash H [-What server,accounts,worlds] [-Units] [-DryRun] [-WorldsDir DIR]
#   deploy.ps1 -Units [-DryRun]          only compares/installs the units and their env files (no build, no restart)
#   deploy.ps1 -Rollback                 points ~/pegasus/current back at the tree it replaced, restarts the units of -What
# What it does, in order: refuses a commit whose archive holds a key, a database or the SMTP env file; checks the box has 5 GB free;
# takes the shared build lock (linuxlock.sh); sends 'git archive H'; builds release on the box under nice -n 10 into ~/pegasus/deploy/<7 digits>/
# (reusing the built compiler); runs --checks and the package tests there; and only then switches the 'current' symlink, restarts the
# units named one at a time, and checks each answers. A unit that does not answer is rolled back at once. Keeps the newest 3 trees.
# -DryRun prints every command, and runs only the read-only ones (ssh cat / ls / df / readlink / systemctl cat / is-active, git, the lock's status).
# Never sent, overwritten or committed: the server key dir (live/keys), the SMTP env file (live/secrets), the accounts database (live/data).
param(
  [string]$Hash = '',
  [string[]]$What = @('server', 'accounts'),
  [switch]$Units,
  [switch]$DryRun,
  [switch]$Rollback,
  [string]$WorldsDir = '',
  [string]$Cone = 'cone-933246185',          # the built compiler's directory under ~/pegasus on the box
  [string]$Box = 'ubuntu@40.87.21.70',
  [string]$KeyPath = "$HOME\.ssh\id_ed25519_azure_jondgoodwin",
  [string]$LockScript = 'C:/src/zz-cone-module-tools/linuxlock.sh',
  [string]$Url = 'https://web3d.jondgoodwin.com',
  [int]$Keep = 3,
  [double]$MinFreeGB = 5
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\deploy-lib.ps1"
$repo = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..')).TrimEnd('\')
$P = '/home/ubuntu/pegasus'
$What = @($What | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
$sshArgs = @('-i', $KeyPath, '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=20', $Box)
$script:did = @()

function Say([string]$t) { Write-Host $t }
# One ssh command on the box. -ReadOnly ones run even in a dry run; others are only printed there.
function Invoke-Box([string]$Cmd, [switch]$ReadOnly, [switch]$AllowFail) {
  if ($DryRun -and -not $ReadOnly) { Say "[dry] ssh: $Cmd"; return @() }
  if ($DryRun) { Say "[dry, read-only] ssh: $Cmd" } else { Say "ssh: $Cmd" }
  $out = & ssh @sshArgs $Cmd 2>&1
  $code = $LASTEXITCODE
  if ($code -ne 0 -and -not $AllowFail) { throw "ssh failed (exit $code): $Cmd`n$($out -join "`n")" }
  $script:lastCode = $code
  $res = @($out | ForEach-Object { "$_" })
  if ($DryRun -and $Cmd -notmatch '^(systemctl cat|cat /etc/pegasus)') { $res | Select-Object -First 8 | ForEach-Object { Say "    > $_" } }
  return $res
}
# A command line run through cmd.exe, for byte-exact pipes (git archive | ssh tar) and stdin files
function Invoke-Cmd([string]$Line) {
  if ($DryRun) { Say "[dry] cmd: $Line"; return }
  Say "cmd: $Line"
  & cmd /c $Line
  if ($LASTEXITCODE -ne 0) { throw "failed (exit $LASTEXITCODE): $Line" }
}
$sshLine = "ssh -i `"$KeyPath`" -o BatchMode=yes -o ConnectTimeout=20 $Box"

function Get-BoxUnitText([string]$name) {
  $o = Invoke-Box "systemctl cat $name.service 2>/dev/null" -ReadOnly -AllowFail
  return ($o -join "`n")
}
function Get-BoxEnvText([string]$name) {
  $o = Invoke-Box "cat /etc/pegasus/$name.env 2>/dev/null" -ReadOnly -AllowFail
  return ($o -join "`n")
}

# -Units: what differs between the repo's unit and env files and the box's; installs the differing ones unless -DryRun
function Sync-Units([switch]$Install) {
  $changed = @()
  $files = @()
  foreach ($f in Get-ChildItem "$PSScriptRoot\units\*.service") { $files += [pscustomobject]@{ Local = $f.FullName; Name = $f.BaseName; Kind = 'unit'; Remote = "/etc/systemd/system/$($f.Name)" } }
  foreach ($f in Get-ChildItem "$PSScriptRoot\env\*.env") { $files += [pscustomobject]@{ Local = $f.FullName; Name = $f.BaseName; Kind = 'env'; Remote = "/etc/pegasus/$($f.Name)" } }
  foreach ($f in $files) {
    $box = if ($f.Kind -eq 'unit') { Get-BoxUnitText $f.Name } else { Get-BoxEnvText $f.Name }
    $diff = Get-UnitDiff $box (Get-Content -Raw $f.Local)
    if ($diff.Count -eq 0) { Say "unit file $($f.Remote): same as the repo's"; continue }
    Say "unit file $($f.Remote): box (-) differs from repo (+):"
    $diff | ForEach-Object { Say "    $_" }
    $changed += $f
  }
  if (-not $Install -or $changed.Count -eq 0) { return $changed }
  Invoke-Box "sudo -n mkdir -p /etc/pegasus" | Out-Null
  foreach ($f in $changed) {
    # the old file is kept beside the new one, named with the time
    Invoke-Box "if [ -f $($f.Remote) ]; then sudo -n cp -p $($f.Remote) $($f.Remote).bak-`$(date +%Y%m%d-%H%M%S); fi" | Out-Null
    Invoke-Cmd "$sshLine `"sudo -n tee $($f.Remote) >/dev/null`" < `"$($f.Local)`""
    $script:did += "installed $($f.Remote)"
  }
  Invoke-Box "sudo -n systemctl daemon-reload" | Out-Null
  return $changed
}

function Show-Report {
  Say ''
  if ($DryRun) { Say '== what a real run would do (DRY RUN: nothing was changed on the box)' } else { Say '== what was done' }
  if ($script:did.Count -eq 0) { Say '(nothing changed on the box)' } else { $script:did | ForEach-Object { Say "  $(if ($DryRun) { 'would: ' })$_" } }
  if ($script:rollbackCmd) { Say ''; Say "Rollback: $script:rollbackCmd" }
}

if ($Rollback -and $Hash) { throw '-Rollback takes no -Hash' }
if (-not $Hash -and -not $Units -and -not $Rollback) { throw 'give -Hash H, or -Units, or -Rollback' }
$unitNames = Get-UnitsFor ($What | Where-Object { $_ -in 'server', 'accounts', 'worlds' })
if ($DryRun) { Say 'DRY RUN: only read-only commands run (ssh cat/ls/df/readlink/systemctl, git, lock status); everything else is printed.' }

if (-not $Hash -and -not $Rollback) {
  Sync-Units -Install:(-not $DryRun) | Out-Null
  Show-Report; return
}

# ---- the state of the box, read-only
$cur = (Invoke-Box "readlink $P/current || true" -ReadOnly -AllowFail | Select-Object -First 1)
Say "current points at: $(if ($cur) { $cur } else { '(no link yet: the first deploy)' })"

if ($Rollback) {
  $prevName = (Invoke-Box "cat $P/deploy/PREVIOUS 2>/dev/null || echo $P/live" -ReadOnly -AllowFail | Select-Object -First 1)
  Say "rolling back to $prevName"
  Invoke-Box "ln -sfn $prevName $P/current.new && mv -T $P/current.new $P/current" | Out-Null
  foreach ($u in $unitNames) { Invoke-Box "sudo -n systemctl restart $u" | Out-Null; $script:did += "restarted $u" }
  Show-Report; return
}

# ---- the commit
if (-not (Test-DeployHash $Hash)) { throw "-Hash '$Hash' is not 7 to 40 hex digits" }
$full = (& git -C $repo rev-parse --verify "$Hash^{commit}" 2>&1 | Select-Object -First 1)
if ($LASTEXITCODE -ne 0 -or -not (Test-DeployHash "$full")) { throw "no such commit in $repo : $Hash" }
$tree = Get-TreeName $full
Say "commit $full, tree name $tree"
$files = & git -C $repo ls-tree -r --name-only $full
$secret = Find-SecretFiles $files
if ($secret.Count -gt 0) { throw "REFUSED: the archive of $tree holds secret files, which never travel to the box:`n  $($secret -join "`n  ")" }
Say "archive check: $(@($files).Count) files, no key, database, SMTP or store file among them"

# ---- the disk
$df = Invoke-Box "df -BG --output=avail / | tail -1" -ReadOnly
$freeGB = [double](($df | Select-Object -Last 1) -replace '[^0-9.]', '')
Say "free on the box: $freeGB GB"
if ($freeGB -lt $MinFreeGB) { throw "REFUSED: only $freeGB GB free on the box, need $MinFreeGB" }
$list = Invoke-Box "stat -c '%Y %n' $P/deploy/*/ 2>/dev/null || true" -ReadOnly -AllowFail
$trees = @($list | Where-Object { $_ -match '^\d+ ' } | ForEach-Object { $t, $n = $_ -split ' ', 2; [pscustomobject]@{ Time = [double]$t; Name = ($n.TrimEnd('/') -split '/')[-1] } })
if (-not ($trees | Where-Object Name -eq $tree)) { $trees += [pscustomobject]@{ Time = [double]::MaxValue; Name = $tree } }
$curName = if ($cur) { ($cur.TrimEnd('/') -split '/')[-1] } else { '' }
$prune = @(Get-PruneList $trees $Keep @($tree, $curName))
Say "deploy trees on the box: $(@($trees).Count); to delete after this deploy (keeping $Keep, never the new or current one): $(if ($prune) { $prune -join ', ' } else { 'none' })"

# ---- the compiler, and the units' state, read-only
Invoke-Box "test -x $P/$Cone/build/x64-release/conec && cat $P/$Cone/MASTER_HASH" -ReadOnly | Out-Null
Sync-Units | Out-Null
Invoke-Box "sudo -n true && echo sudo-ok" -ReadOnly -AllowFail | Out-Null
foreach ($u in $unitNames) { Invoke-Box "systemctl is-active $u" -ReadOnly -AllowFail | Out-Null }

# ---- the lock, then the build
$tok = ''
if ($DryRun) {
  Say "[dry, read-only] bash $LockScript status"
  & bash $LockScript status 2>&1 | ForEach-Object { Say "  $_" }
  Say "[dry] bash $LockScript take 3dweb-deploy-build 60 30 0 shared   (and release <token> at the end, whatever happens)"
} else {
  $tok = (& bash $LockScript take 3dweb-deploy-build 60 30 0 shared | Select-Object -Last 1)
  if ($LASTEXITCODE -ne 0 -or -not $tok) { throw 'could not take the build lock within 30 minutes' }
  Say "build lock taken: $tok"
}
try {
  Invoke-Box "mkdir -p $P/deploy/$tree/src && test -z `"`$(ls -A $P/deploy/$tree/src 2>/dev/null)`"" -AllowFail | Out-Null
  if (-not $DryRun -and $script:lastCode -ne 0) { throw "$P/deploy/$tree/src on the box is not empty: that tree was sent before; delete it on the box or deploy a newer commit" }
  Invoke-Cmd "git -C `"$repo`" archive --format=tar $full | $sshLine `"tar -x -C $P/deploy/$tree/src`""
  Invoke-Cmd "$sshLine `"tr -d '\r' | bash -s -- $tree $Cone $($What -join ',')`" < `"$PSScriptRoot\remote\build.sh`""
  $script:did += "built $tree on the box (checks and package tests passed)"

  if ($What -contains 'worlds') {
    if (-not $WorldsDir) { throw '-What worlds needs -WorldsDir (the folder of .ddd files and previews to send)' }
    $wf = @(Get-ChildItem $WorldsDir -File | Where-Object { $_.Name -match '\.(ddd|png)$' -and $_.Name -notmatch '\.state\.ddd$' })
    Say "worlds to send ($($wf.Count)); state files (*.state.ddd) are never sent: $(($wf | ForEach-Object Name) -join ', ')"
    foreach ($w in $wf) {
      Invoke-Cmd "$sshLine `"cat > $P/live/worlds/$($w.Name).new && mv $P/live/worlds/$($w.Name).new $P/live/worlds/$($w.Name) && sudo -n install -m 644 $P/live/worlds/$($w.Name) /var/www/web3d/worlds/$($w.Name)`" < `"$($w.FullName)`""
    }
    $script:did += "sent $($wf.Count) world files to live/worlds and /var/www/web3d/worlds"
  }

  if ($What -contains 'server' -or $What -contains 'accounts') {
    # ---- the switch: the symlink is replaced in one step; the tree it replaced is written to deploy/PREVIOUS for -Rollback
    $old = if ($cur) { $cur } else { "$P/live" }
    Invoke-Box "echo $old > $P/deploy/PREVIOUS && ln -sfn $P/deploy/$tree $P/current.new && mv -T $P/current.new $P/current" | Out-Null
    $script:did += "switched $P/current -> $P/deploy/$tree (was $old)"
    $script:rollbackCmd = "pwsh -NoProfile -File tools\deploy\deploy.ps1 -Rollback -What $($What -join ',')     (by hand: ln -sfn $old $P/current && sudo systemctl restart $($unitNames -join ' '))"
    if ($Units) {
      if ($DryRun) { Say '[dry] -Units: would now install the unit and env files shown as different above (old ones kept as .bak-<time>), then daemon-reload' }
      else { Sync-Units -Install | Out-Null }
    }
    # ---- restart one at a time, and check each answers
    foreach ($u in $unitNames) {
      $since = (Invoke-Box "date '+%Y-%m-%d %H:%M:%S'" -ReadOnly | Select-Object -Last 1)
      Invoke-Box "sudo -n systemctl restart $u" | Out-Null
      $script:did += "restarted $u"
      $ok = $true
      if ($u -eq 'pegasus-accounts') {
        $code = ''
        for ($i = 0; $i -lt 15 -and -not $DryRun; $i++) {
          Start-Sleep 2
          $code = (Invoke-Box "curl -s -o /dev/null -w '%{http_code}' $Url/accounts/" -AllowFail | Select-Object -Last 1)
          if ($code -in '200', '404') { break }
        }
        if ($DryRun) { Invoke-Box "curl -s -o /dev/null -w '%{http_code}' $Url/accounts/   (until 200 or 404, up to 30 s; 502 fails)" | Out-Null }
        elseif ($code -notin '200', '404') { $ok = $false }
      } else {
        $found = $false
        for ($i = 0; $i -lt 15 -and -not $DryRun; $i++) {
          Start-Sleep 2
          $lines = Invoke-Box "journalctl -u $u --since '$since' --no-pager -o cat | grep -c Serving" -AllowFail
          if ([int]($lines | Select-Object -Last 1) -gt 0) { $found = $true; break }
        }
        if ($DryRun) { Invoke-Box "journalctl -u $u --since '<restart time>' --no-pager -o cat | grep Serving   (until it shows, up to 30 s)" | Out-Null }
        elseif (-not $found) { $ok = $false }
      }
      if (-not $ok) {
        Say "FAILED: $u does not answer; rolling back"
        Invoke-Box "ln -sfn $old $P/current.new && mv -T $P/current.new $P/current" | Out-Null
        foreach ($r in $unitNames) { Invoke-Box "sudo -n systemctl restart $r" -AllowFail | Out-Null }
        $script:did += "ROLLED BACK to $old after $u failed its check"
        Show-Report
        throw "deploy of $tree failed at $u and was rolled back"
      }
      if (-not $DryRun) { Say "$u answers" }
    }
  }
  # ---- prune, last, once the new tree is live
  foreach ($d in $prune) {
    if ($d -notmatch '^[0-9a-f]{7}$') { throw "refusing to delete odd name '$d'" }
    Invoke-Box "rm -rf $P/deploy/$d" | Out-Null
    $script:did += "deleted old tree $d"
  }
} finally {
  if ($tok) { & bash $LockScript release $tok | Out-Null; Say 'build lock released' }
}
Show-Report
