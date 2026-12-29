# Covers: pegasuscore/src/loaderactor.cone
# The Loader's bound on a build, end to end (W186): the mock world plus a part whose build never answers (--stall-build), headless, with a
# short bound (PEGASUS_BUILD_BOUND_MS). It must say the build was dropped, say all 9 keys landed, count 1 part left out, and end
# "pegasus: FAILED" (a part left out fails a run, W236b).
# With the mutant `no-build-bound` the bound is not kept: the world does not complete (no landed line, the run not ok).
#   pwsh tools\stall-test.ps1
# -Mutants adds the run broken on purpose (no-build-bound), which the test must see. A merge does not run it: whoever changes this test runs
# it once with -Mutants and puts the log in their report.
param([switch]$Mutants)
$here = Split-Path -Parent $PSCommandPath
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $here '..\build\release\pegasus.exe'
$env:PEGASUS_BUILD_BOUND_MS = '500'
$cache = Join-Path $env:TEMP "stall-test-cache-$PID"   # its own mesh cache: never the one an open Pegasus is using
$env:PEGASUS_MESH_CACHE = $cache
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
$counted = $out -match 'after the builds: 1 parts left out, 1 refusals'
$ended = $out -match 'pegasus: FAILED'       # the dropped part fails the run (W236b), and the run still ends
Write-Output "bound kept: dropped line $dropped, all 9 keys landed line $landed, 1 part counted left out $counted, run ends FAILED $ended"
if (-not ($dropped -and $landed -and $counted -and $ended)) { $ok = $false }
if ($Mutants) {
  $out = Run-Stall 'no-build-bound'
  $stuck = (-not ($out -match 'loader: all 9 keys landed')) -and (-not ($out -match 'pegasus: ok'))
  Write-Output "mutant no-build-bound: the world does not complete (no landed line, not ok): $stuck"
  if (-not $stuck) { $ok = $false }
}
Remove-Item Env:PEGASUS_BUILD_BOUND_MS, Env:PEGASUS_MESH_CACHE
Remove-Item -Recurse -Force $cache -ErrorAction SilentlyContinue
if ($ok) { Write-Output 'stall-test: ok' } else { Write-Output 'stall-test: FAILED'; exit 1 }
