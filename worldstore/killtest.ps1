# The kill test (W311, as worldjournal's): storekill commits steps in a loop; this script kills it at random moments, 20
# times, and after each kill checks that every acknowledged step is in the store, whole. -Late runs the check's mutant
# (each step acknowledged, then committed with the next), which must fail. A process kill does not test the disk's own cache.
# usage: killtest.ps1 [-Rounds 20] [-Seed 1] [-Late]
param([int]$Rounds = 20, [int]$Seed = 1, [switch]$Late, [string]$Exe = "$PSScriptRoot\build\release\examples\storekill\storekill.exe")
$ErrorActionPreference = 'Stop'
$folder = Join-Path $env:TEMP "w311-kill-$PID"
New-Item -ItemType Directory $folder | Out-Null
$rng = [System.Random]::new($Seed)
$bad = 0
$unacked = 0
for ($i = 1; $i -le $Rounds; $i++) {
  $a = @('append', $folder); if ($Late) { $a += 'late' }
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
