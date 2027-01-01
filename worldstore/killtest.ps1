# The kill test (W311, as worldjournal's; W386: through the StoreWriter): storekill hands steps to the writer in a loop and
# acknowledges those it says are committed; this script kills it at random moments, 20 times, and after each kill checks that
# every acknowledged step is in the store, whole. -Every N is the writer's floor (--commit-every). -Late runs the check's mutant
# (each step acknowledged as it is handed over, before its commit), which must fail. A process kill does not test the disk's own cache.
# usage: killtest.ps1 [-Rounds 20] [-Seed 1] [-Every 1] [-Late]
param([int]$Rounds = 20, [int]$Seed = 1, [int]$Every = 1, [switch]$Late,[string]$Exe = '')
$ErrorActionPreference = 'Stop'
if (-not $Exe) {   # congo test --release puts it in build\release-nolto from Cone row 1775 on, and in build\release before it
  $built = "$PSScriptRoot\build\release-nolto"
  if (-not (Test-Path $built)) { $built = "$PSScriptRoot\build\release" }
  $Exe = "$built\examples\storekill\storekill.exe"
}
$folder = Join-Path $env:TEMP "w311-kill-$PID"
New-Item -ItemType Directory $folder | Out-Null
$rng = [System.Random]::new($Seed)
$bad = 0
$unacked = 0
for ($i = 1; $i -le $Rounds; $i++) {
  $a = @('append', $folder, "$Every"); if ($Late) { $a += 'late' }
  $p = Start-Process -FilePath $Exe -ArgumentList $a -PassThru -WindowStyle Hidden
  try { $p.PriorityClass = 'BelowNormal' } catch {}
  $ms = $rng.Next(100, 900)
  Start-Sleep -Milliseconds $ms
  $died = $p.HasExited
  if (-not $died) { Stop-Process -Id $p.Id -Force; $p.WaitForExit() }
  $out = & $Exe verify $folder
  if ($LASTEXITCODE -ne 0) { $bad++ } elseif ($out -match 'steps=(\d+) acked=(\d+)') { $unacked += [int]$Matches[1] - [int]$Matches[2] }
  "round $i killed after $ms ms (already exited: $died): $out"
}
"rounds=$Rounds failures=$bad (steps stored but not yet acknowledged at a kill, kept: $unacked)"
Remove-Item -Recurse -Force $folder
if ($bad -ne 0) { exit 1 }
