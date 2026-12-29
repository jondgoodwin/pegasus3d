# worldlint's tests: builds it, runs it on each small world of tests\ and compares what it prints and its exit code.
# Run from anywhere:  pwsh -NoProfile -File worldlint\test.ps1 [-NoBuild]
param([switch]$NoBuild)
$here = Split-Path -Parent $PSCommandPath
$root = Split-Path -Parent $here
. (Join-Path $root 'tools\coneenv.ps1')
$fail = 0

if (-not $NoBuild) {
  Push-Location $here
  python "$snap\tools\congo\congo.py" build --release 2>&1 | Select-Object -Last 15 | ForEach-Object { Write-Host $_ }
  $built = $LASTEXITCODE
  Pop-Location
  if ($built -ne 0) { Write-Output "FAIL: worldlint did not build (exit $built)"; exit 1 }
}
$exe = Join-Path $here 'build\release\worldlint.exe'
$timer = [Diagnostics.Stopwatch]::StartNew()

# Runs worldlint with $Arguments from tests\ and compares its standard output, line by line, and its exit code
function Check([string]$What, [string[]]$Arguments, [int]$Code, [string[]]$Want) {
  $got = @(& $exe @Arguments 2>$null)
  $rc = $LASTEXITCODE
  if ($rc -eq $Code -and ($got -join "`n") -ceq ($Want -join "`n")) { Write-Host "ok   $What"; return }
  $script:fail++
  Write-Host "FAIL $What (exit $rc, expected $Code)"
  Write-Host '  got:'; $got | ForEach-Object { Write-Host "    $_" }
  Write-Host '  expected:'; $Want | ForEach-Object { Write-Host "    $_" }
}

$end = 'make one stand 5 mm to 2 cm proud of the other, or end it inside'
Push-Location (Join-Path $here 'tests')
try {
#CASES
} finally { Pop-Location }

Write-Host ('{0:0.0} s after the build' -f $timer.Elapsed.TotalSeconds)
if ($fail) { Write-Output "worldlint test: $fail FAILED"; exit 1 }
Write-Output 'worldlint test: passed'
exit 0
