# The Loader's bound on a build, end to end (W186): the mock world plus a part whose build never answers (--stall-build), headless, with a
# short bound (PEGASUS_BUILD_BOUND_MS). It must say the build was dropped, say all 9 keys landed, and end "pegasus: ok".
# With the mutant `no-build-bound` the bound is not kept: the world does not complete (no landed line, the run not ok).
#   pwsh tools\stall-test.ps1
# The headset check first: it does not run while a browser outside the lane worktrees is running.
$here = Split-Path -Parent $PSCommandPath
$exe = Join-Path $here '..\build\release\pegasus.exe'
$env:PATH += ';C:\libs\SDL3-3.4.16\lib\x64'
$others = Get-Process browser, guidebrowser, pegasus -ErrorAction SilentlyContinue | Where-Object { $_.Path -notlike 'C:\src\pegasus3d-wt-*' }
if ($others) { Write-Output "a browser outside the lane worktrees is running ($($others.Id -join ',')): not running"; exit 2 }
$env:PEGASUS_BUILD_BOUND_MS = '500'
$ok = $true
function Run-Stall([string]$mutant) {
  $env:PEGASUS_MUTANT = $mutant
  $out = & $exe --stall-build --steps 400 --no-audio 2>&1 | Out-String
  $env:PEGASUS_MUTANT = ''
  $out
}
$out = Run-Stall ''
$dropped = $out -match 'mock\.hang\): its build did not answer within the bound\. Dropped'
$landed = $out -match 'loader: all 9 keys landed'
$ended = $out -match 'pegasus: ok'
Write-Output "bound kept: dropped line $dropped, all 9 keys landed line $landed, pegasus: ok $ended"
if (-not ($dropped -and $landed -and $ended)) { $ok = $false }
$out = Run-Stall 'no-build-bound'
$stuck = (-not ($out -match 'loader: all 9 keys landed')) -and (-not ($out -match 'pegasus: ok'))
Write-Output "mutant no-build-bound: the world does not complete (no landed line, not ok): $stuck"
if (-not $stuck) { $ok = $false }
Remove-Item Env:PEGASUS_BUILD_BOUND_MS
if ($ok) { Write-Output 'stall-test: ok' } else { Write-Output 'stall-test: FAILED'; exit 1 }
