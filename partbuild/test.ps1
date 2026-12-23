# Runs partbuild's tests with the Cone compiler that CONE_ROOT names (default C:\src\cone); exit code 1 when one failed. With names (displace openpatch), only those.
# (`congo test` takes one name at a time, so the list is here.)
# Set TEXELBAKE_PICTURES to a folder to get texelbake's BMPs and texelbakebig's timings there.
param([string[]]$Tests)
$snap = if ($env:CONE_ROOT) { $env:CONE_ROOT } else { 'C:\src\cone' }
$env:CONGO_HOME = "$PSScriptRoot\..\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
if (-not $Tests) { $Tests = @('bevel', 'deletefaces', 'detaillevel', 'displace', 'frames', 'heightfield', 'holeextras', 'lamplayers', 'landask', 'landquery', 'landtools', 'meshfile', 'newform', 'openpatch', 'rock', 'roughen', 'shapes', 'surfaces', 'texelbake', 'texelbakebig', 'units', 'worldnoise', 'written') }
$failed = 0
Push-Location $PSScriptRoot
foreach ($t in $Tests) {
  python "$snap\tools\congo\congo.py" test --release $t 2>&1 | Select-Object -Last 40
  if ($LASTEXITCODE -ne 0) { "FAILED: congo test $t (exit $LASTEXITCODE)"; $failed = 1 }
}
Pop-Location
exit $failed
