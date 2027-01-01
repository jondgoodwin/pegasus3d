# Rebuild and install Pegasus and its servers: the one step for it, whenever wanted (Jon, 28 Dec 2026).
#   pwsh -NoProfile -File C:\src\pegasus3d\tools\update.ps1                       the latest master, both
#   pwsh -NoProfile -File C:\src\pegasus3d\tools\update.ps1 -Commit <40 hex>      that commit of master, both
#   pwsh -NoProfile -File C:\src\pegasus3d\tools\update.ps1 -BuildOnly            builds both, installs nothing
# Builds on this laptop and on the web server at the same time, each in a standing folder, so only what changed is
# compiled. Only when both have built does it put them in place: C:\src\pegasus-hub (what the desktop icons start) and
# ~/pegasus/server on the web server, whose three services restart. If a build fails, nothing is installed.
# With Pegasus it builds worldlint, the linter for worlds, which the world checks use too. The three are kept in step: if it
# doesn't build, nothing is installed.
# Without -Commit, the main checkout moves to the latest master and is built. If the pull changes this script, the new one is
# started with the same arguments, and this one ends with its exit code.
# With -Commit (the nightly run's), the commit must be in origin/master. It is built in C:\src\pegasus3d-publish, a work tree
# made the first time and kept, with that commit's build scripts; the main checkout is neither moved nor asked to be clean,
# and this script starts no newer one. It never goes back: a side that has a newer commit is named, nothing is installed, and
# the exit code is 0. A side that has the commit already, with the same Cone, is left as it is.
# What is installed is what each side records: C:\src\pegasus-hub\installed.txt and ~/pegasus/server/bin/installed, each
# "<pegasus3d commit> <Cone commit>". No record counts as older.
# Only one runs at a time: another waits for it, up to 15 minutes.
# Exit 0 only when everything asked for is in place, or there was nothing to do. The last line says which.
# It runs no tests. If a service doesn't answer after the restart, the server goes back to its old programs by itself.
# Pegasus may be running: the open one carries on, and the new one is there the next time it starts.
param(
  [string]$Commit = '',    # a 40-digit pegasus3d commit; default: the latest master
  [switch]$BuildOnly,
  [string]$Cone = '',      # a 40-digit Cone commit; default: the newest official one, for both sides
  [string]$Box = 'ubuntu@40.87.21.70',
  [string]$KeyPath = "$HOME\.ssh\id_ed25519_azure_jondgoodwin",
  [switch]$Restarted       # given by this script to the newer one it starts, which then starts no other
)
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath("$PSScriptRoot\..")
$main = 'C:\src\pegasus3d'                 # the two folders that install: this one without -Commit,
$standing = 'C:\src\pegasus3d-publish'     # and this one with it
$hub = 'C:\src\pegasus-hub'
$logs = (New-Item -ItemType Directory -Force "$env:TEMP\pegasus-update").FullName
function Stop-Update([string]$Why) { Write-Output "NOTHING INSTALLED: $Why"; exit 1 }

# ---- one at a time: the lock is an open file, so Windows gives it back however this program ends
$lockFile = 'C:\src\pegasus-update.lock'
$lockSeconds = 900
$lock = $null
$until = (Get-Date).AddSeconds($lockSeconds)
while (-not $lock) {
  try { $lock = [IO.File]::Open($lockFile, 'OpenOrCreate', 'ReadWrite', 'None') }
  catch [IO.IOException] {
    if ((Get-Date) -ge $until) { Stop-Update "another update.ps1 still holds $lockFile after $lockSeconds s" }
    if (-not $waiting) { Write-Output 'Another update.ps1 is running: waiting for it'; $waiting = $true }
    Start-Sleep 1
  }
}

try {
  $began = Get-Date
  $named = [bool]$Commit
  if ($named) {
    if ($Commit -notmatch '^[0-9a-f]{40}$') { Stop-Update "'$Commit' is not a 40-digit commit" }
    $Commit = $Commit.ToLower()
    git -C $root fetch --quiet origin
    if ($LASTEXITCODE -ne 0) { Stop-Update "$root could not fetch from origin" }
    git -C $root merge-base --is-ancestor $Commit origin/master 2>$null
    if ($LASTEXITCODE -ne 0) { Stop-Update "$Commit is not in origin/master" }
  } else {
    # the latest version: the main checkout moves to master; a worktree builds the commit it is at (for trying a change to this script)
    if (git -C $root status --porcelain --untracked-files=no) { Stop-Update "$root has changes that aren't committed" }
    if (Test-Path "$root\.git" -PathType Container) {
      $mine = Get-Content -Raw -LiteralPath $PSCommandPath
      git -C $root pull --quiet --ff-only origin master
      if ($LASTEXITCODE -ne 0) { Stop-Update "$root could not move to the latest master" }
      # the pull may have changed this script, which was read before it: the new one does the job (once: -Restarted ends the chain)
      if (-not $Restarted -and $mine -cne (Get-Content -Raw -LiteralPath $PSCommandPath)) {
        Write-Output 'update.ps1 has changed: starting the new one'
        $again = @(foreach ($a in $PSBoundParameters.GetEnumerator()) {
            if ($a.Value -is [switch]) { if ($a.Value) { "-$($a.Key)" } } else { "-$($a.Key)"; "$($a.Value)" }
          })
        $lock.Dispose()      # the new one takes it for itself
        & (Get-Process -Id $PID).Path -NoProfile -File $PSCommandPath @again -Restarted
        exit $LASTEXITCODE
      }
    }
    $Commit = git -C $root rev-parse HEAD
  }
  if (-not $BuildOnly -and $root -ne $main) { Stop-Update "only $main installs; -BuildOnly works anywhere" }
  if (-not $Cone) { $Cone = (Get-Content -Raw 'C:\src\cone-official\official.txt').Trim() }
  if ($Cone -notmatch '^[0-9a-f]{40}$') { Stop-Update "'$Cone' is not a Cone commit" }
  $short = $Commit.Substring(0, 8)
  Write-Output "Pegasus $short ($(git -C $root log -1 --format=%s $Commit)), with Cone $($Cone.Substring(0, 9))"
  $ssh = @('-i', $KeyPath, '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=20', '-o', 'ServerAliveInterval=30', $Box)

  # ---- which side needs it: with -Commit, one that has this commit or a newer one is left alone
  # What each side records, asked here only. A side with no record has no Commit. Nothing back: the web server can't be asked.
  function Get-Installed {
    # (the server's record stands for what runs only while `current` is the folder it describes)
    $said = & ssh @ssh 'cd ~/pegasus && [ "$(readlink -f current)" = "$(readlink -f server)" ] && cat server/bin/installed 2>/dev/null; true'
    if ($LASTEXITCODE -ne 0) { return }
    $mine = if (Test-Path "$hub\installed.txt") { Get-Content "$hub\installed.txt" -TotalCount 1 }
    foreach ($side in @('Pegasus on this laptop', $mine), @('the web server', $said)) {
      $c, $k = "$($side[1])".Trim() -split '\s+'
      [pscustomobject]@{ Name = $side[0]; Commit = $c; Cone = $k }
    }
  }
  # how what a side has stands to the commit: behind, same, newer, or apart (neither is before the other)
  function Compare-Installed($Side) {
    if (-not $Side.Commit) { return 'behind' }
    if ($Side.Commit -eq $Commit) { if ($Side.Cone -eq $Cone) { return 'same' } else { return 'behind' } }
    git -C $root merge-base --is-ancestor $Side.Commit $Commit 2>$null
    if ($LASTEXITCODE -eq 0) { return 'behind' }
    git -C $root merge-base --is-ancestor $Commit $Side.Commit 2>$null
    if ($LASTEXITCODE -eq 0) { return 'newer' }
    'apart'
  }
  $doPegasus = $doServers = $true
  if ($named -and -not $BuildOnly) {
    $sides = @(Get-Installed)
    if (-not $sides) { Stop-Update 'the web server could not be asked what it has installed' }
    $stands = @(foreach ($side in $sides) { Compare-Installed $side })
    $has = { param($how) @(for ($i = 0; $i -lt 2; $i++) { if ($stands[$i] -eq $how) { "$($sides[$i].Name) has $($sides[$i].Commit.Substring(0, 8))" } }) -join ' and ' }
    if ($stands -contains 'apart') { Stop-Update "$(& $has 'apart'), which is neither before nor after $short" }
    if ($stands -contains 'newer') {
      # nothing at all is installed then, so a side that is older stays so: said, for whoever reads the line
      Write-Output "Nothing installed: $(& $has 'newer'), newer than $short$(if ($stands -contains 'behind') { '; the other side is older and stays so' })."
      exit 0
    }
    $doPegasus = $stands[0] -eq 'behind'
    $doServers = $stands[1] -eq 'behind'
    if (-not $doPegasus -and -not $doServers) { Write-Output "Nothing to do: Pegasus and the servers are at $short with Cone $($Cone.Substring(0, 9))."; exit 0 }
  }

  # ---- what is built from: this tree, or with -Commit the standing one, moved to the commit
  $build = $root
  if ($named) {
    $build = $standing
    if (Test-Path $standing) {
      if (-not (Test-Path "$standing\.git" -PathType Leaf)) { Stop-Update "$standing is there and is not a work tree" }
      $changes = git -C $standing status --porcelain
      if ($LASTEXITCODE -ne 0) { Stop-Update "git can't read $standing" }
      if ($changes) { Stop-Update "$standing has changes in it: $(@($changes)[0].Trim())" }
      git -C $standing checkout --quiet --detach $Commit
    } else {
      git -C $root worktree add --quiet --force --detach $standing $Commit      # --force: one removed by hand is still listed
    }
    if ($LASTEXITCODE -ne 0) { Stop-Update "$standing could not move to $short" }
    # its hub-refresh.ps1 installs; an older one than -Commit would pass this folder over and exit 0
    if (-not $BuildOnly -and $doPegasus -and -not (Select-String -LiteralPath "$build\pegasus\tools\hub-refresh.ps1" -SimpleMatch 'pegasus3d-publish' -Quiet)) {
      Stop-Update "$short is older than update.ps1 -Commit: its hub-refresh.ps1 can't install from $standing"
    }
  }

  # ---- both builds at once
  $onBox = (Get-Content -Raw "$build\tools\update-server.sh") -replace "`r", ''
  $pegasusCode = $linterCode = $serverCode = 0
  if ($doServers) {
    $server = Start-ThreadJob {
      $using:onBox | & ssh @using:ssh "bash -s -- build $using:Commit $using:Cone" *> "$using:logs\server.log"
      $LASTEXITCODE
    }
  }
  if ($doPegasus) {
    $env:CONE_ROOT = "C:\src\cone-official\$($Cone.Substring(0, 9))"
    . "$build\tools\coneenv.ps1"
    . "$PSScriptRoot\waitmemory.ps1"
    Wait-PegasusMemory
    $linter = Start-ThreadJob {
      Set-Location "$using:build\worldlint"
      python "$using:snap\tools\congo\congo.py" build --release *> "$using:logs\worldlint.log"
      $LASTEXITCODE
    }
    Push-Location "$build\pegasus"
    python "$snap\tools\congo\congo.py" build --release *> "$logs\pegasus.log"
    $pegasusCode = $LASTEXITCODE
    Pop-Location
    Write-Output "Pegasus built: $($pegasusCode -eq 0) ($([int]((Get-Date) - $began).TotalSeconds) s)"
    $linterCode = Receive-Job $linter -Wait -AutoRemoveJob
    Write-Output "worldlint built: $($linterCode -eq 0) ($([int]((Get-Date) - $began).TotalSeconds) s)"
  }
  if ($doServers) {
    $serverCode = Receive-Job $server -Wait -AutoRemoveJob
    Write-Output "Servers built: $($serverCode -eq 0) ($([int]((Get-Date) - $began).TotalSeconds) s)"
  }
  if ($pegasusCode -ne 0) { Get-Content "$logs\pegasus.log" -Tail 30 }
  if ($serverCode -ne 0) { Get-Content "$logs\server.log" -Tail 30 }
  if ($linterCode -ne 0) { Get-Content "$logs\worldlint.log" -Tail 30 }
  if ($pegasusCode -ne 0 -or $serverCode -ne 0 -or $linterCode -ne 0) { Stop-Update "a build failed (whole logs: $logs)" }
  if ($BuildOnly) { Write-Output "Built only; nothing installed. $([int]((Get-Date) - $began).TotalSeconds) s in all."; exit 0 }

  # ---- install: the servers first, since they can go back by themselves
  if ($doServers) {
    $onBox | & ssh @ssh "bash -s -- install $Commit $Cone" *> "$logs\install.log"
    $installCode = $LASTEXITCODE
    Get-Content "$logs\install.log" -Tail 12
    if ($installCode -ne 0) { Stop-Update 'the servers did not start with the new programs' }
  }
  if ($doPegasus) {
    # no record while the hub changes, so a hub left half done is brought up the next time
    if (Test-Path "$hub\installed.txt") { Remove-Item -LiteralPath "$hub\installed.txt" }
    & "$build\pegasus\tools\hub-refresh.ps1" -Root $build -Hub $hub
    if ($LASTEXITCODE -ne 0) {
      Write-Output $(if ($doServers) { 'THE SERVERS ARE NEW, BUT PEGASUS ON THIS LAPTOP IS NOT' } else { 'PEGASUS ON THIS LAPTOP IS NOT NEW' })
      exit 1
    }
    Set-Content -LiteralPath "$hub\installed.txt" "$Commit $Cone"
  }
  Write-Output "Pegasus and the servers are both at $short. $([int]((Get-Date) - $began).TotalSeconds) s in all."
  exit 0
} finally { $lock.Dispose() }
