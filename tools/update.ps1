# Rebuild and install the latest Pegasus and its servers: the one step for it, whenever wanted (Jon, 28 Dec 2026).
#   pwsh -NoProfile -File C:\src\pegasus3d\tools\update.ps1               both
#   pwsh -NoProfile -File C:\src\pegasus3d\tools\update.ps1 -BuildOnly    builds both, installs nothing
# Builds master on this laptop and on the web server at the same time, each in its one standing folder, so only what changed
# is compiled. Only when both have built does it put them in place: C:\src\pegasus-hub (what the desktop icons start) and
# ~/pegasus/server on the web server, whose three services restart. If a build fails, nothing is installed.
# With Pegasus it builds worldlint, the linter for worlds, which the world checks use too. The three are kept in step: if it
# doesn't build, nothing is installed.
# If the pull changes this script, the new one is started with the same arguments, and this one ends with its exit code.
# It runs no tests. If a service doesn't answer after the restart, the server goes back to its old programs by itself.
# Pegasus may be running: the open one carries on, and the new one is there the next time it starts.
param(
  [switch]$BuildOnly,
  [string]$Cone = '',      # a 40-digit Cone commit; default: the newest official one, for both sides
  [string]$Box = 'ubuntu@40.87.21.70',
  [string]$KeyPath = "$HOME\.ssh\id_ed25519_azure_jondgoodwin",
  [switch]$Restarted       # given by this script to the newer one it starts, which then starts no other
)
$ErrorActionPreference = 'Stop'
$began = Get-Date
$root = [IO.Path]::GetFullPath("$PSScriptRoot\..")
$logs = (New-Item -ItemType Directory -Force "$env:TEMP\pegasus-update").FullName
function Stop-Update([string]$Why) { Write-Output "NOTHING INSTALLED: $Why"; exit 1 }

# ---- the latest version: the main checkout moves to master; a worktree builds the commit it is at (for trying a change to this script)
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
    & (Get-Process -Id $PID).Path -NoProfile -File $PSCommandPath @again -Restarted
    exit $LASTEXITCODE
  }
}
if (-not $BuildOnly -and $root -ne 'C:\src\pegasus3d') { Stop-Update 'only C:\src\pegasus3d installs; -BuildOnly works anywhere' }
$commit = git -C $root rev-parse HEAD
if (-not $Cone) { $Cone = (Get-Content -Raw 'C:\src\cone-official\official.txt').Trim() }
if ($Cone -notmatch '^[0-9a-f]{40}$') { Stop-Update "'$Cone' is not a Cone commit" }
Write-Output "Pegasus $($commit.Substring(0, 8)) ($(git -C $root log -1 --format=%s)), with Cone $($Cone.Substring(0, 9))"

# ---- both builds at once
$ssh = @('-i', $KeyPath, '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=20', '-o', 'ServerAliveInterval=30', $Box)
$onBox = (Get-Content -Raw "$PSScriptRoot\update-server.sh") -replace "`r", ''
$server = Start-ThreadJob {
  $using:onBox | & ssh @using:ssh "bash -s -- build $using:commit $using:Cone" *> "$using:logs\server.log"
  $LASTEXITCODE
}
$env:CONE_ROOT = "C:\src\cone-official\$($Cone.Substring(0, 9))"
. "$PSScriptRoot\coneenv.ps1"
$linter = Start-ThreadJob {
  Set-Location "$using:root\worldlint"
  python "$using:snap\tools\congo\congo.py" build --release *> "$using:logs\worldlint.log"
  $LASTEXITCODE
}
Push-Location "$root\pegasus"
python "$snap\tools\congo\congo.py" build --release *> "$logs\pegasus.log"
$pegasusCode = $LASTEXITCODE
Pop-Location
Write-Output "Pegasus built: $($pegasusCode -eq 0) ($([int]((Get-Date) - $began).TotalSeconds) s)"
$linterCode = Receive-Job $linter -Wait -AutoRemoveJob
Write-Output "worldlint built: $($linterCode -eq 0) ($([int]((Get-Date) - $began).TotalSeconds) s)"
$serverCode = Receive-Job $server -Wait -AutoRemoveJob
Write-Output "Servers built: $($serverCode -eq 0) ($([int]((Get-Date) - $began).TotalSeconds) s)"
if ($pegasusCode -ne 0) { Get-Content "$logs\pegasus.log" -Tail 30 }
if ($serverCode -ne 0) { Get-Content "$logs\server.log" -Tail 30 }
if ($linterCode -ne 0) { Get-Content "$logs\worldlint.log" -Tail 30 }
if ($pegasusCode -ne 0 -or $serverCode -ne 0 -or $linterCode -ne 0) { Stop-Update "a build failed (whole logs: $logs)" }
if ($BuildOnly) { Write-Output 'Built only; nothing installed.'; exit 0 }

# ---- install both: the servers first, since they can go back by themselves
$onBox | & ssh @ssh "bash -s -- install $commit $Cone" *> "$logs\install.log"
$installCode = $LASTEXITCODE
Get-Content "$logs\install.log" -Tail 12
if ($installCode -ne 0) { Stop-Update 'the servers did not start with the new programs' }
& "$root\pegasus\tools\hub-refresh.ps1" -Root $root
if ($LASTEXITCODE -ne 0) { Write-Output 'THE SERVERS ARE NEW, BUT PEGASUS ON THIS LAPTOP IS NOT'; exit 1 }
Write-Output "Pegasus and the servers are both at $($commit.Substring(0, 8)). $([int]((Get-Date) - $began).TotalSeconds) s in all."
exit 0
