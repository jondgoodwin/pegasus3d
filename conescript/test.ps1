# Builds conescript and runs its tests with the Cone compiler that CONE_ROOT names (default C:\src\cone), then checks from the compiled objects that every
# helper native code calls without its gate is a true leaf (tests\check_leaves.py; llvm-objdump is a testing tool only).
# Exit code 1 when anything failed.
$snap = if ($env:CONE_ROOT) { $env:CONE_ROOT } else { 'C:\src\cone' }
$env:CONGO_HOME = "$PSScriptRoot\..\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$failed = 0
Push-Location $PSScriptRoot
python "$snap\tools\congo\congo.py" test --release 2>&1 | Select-Object -Last 40
if ($LASTEXITCODE -ne 0) { "FAILED: congo test (exit $LASTEXITCODE)"; $failed = 1 }
python "$PSScriptRoot\tests\check_leaves.py"
if ($LASTEXITCODE -ne 0) { "FAILED: check_leaves (exit $LASTEXITCODE)"; $failed = 1 }
Pop-Location
exit $failed
