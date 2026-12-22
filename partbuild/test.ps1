# Runs partbuild's tests with the default Cone compiler; exit code 1 when one failed. With names (displace openpatch), only those.
# `shapes` has no tests\shapes.out on master (W504), so a bare run leaves it out of the list here until it has one.
param([string[]]$Tests)
$snap = "C:\src\cone"
$env:CONGO_HOME = "$PSScriptRoot\..\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
if (-not $Tests) { $Tests = @('bevel', 'deletefaces', 'detaillevel', 'displace', 'holeextras', 'meshfile', 'newform', 'openpatch', 'written') }
$failed = 0
Push-Location $PSScriptRoot
foreach ($t in $Tests) {
  python "$snap\tools\congo\congo.py" test --release $t 2>&1 | Select-Object -Last 40
  if ($LASTEXITCODE -ne 0) { "FAILED: congo test $t (exit $LASTEXITCODE)"; $failed = 1 }
}
Pop-Location
exit $failed
