# Runs partbuild's tests with the Cone compiler that tools\coneenv.ps1 names; exit code 1 when one failed. With names (displace openpatch), only those.
# (`congo test` takes one name at a time, so the list is here.)
param([string[]]$Tests)
. "$PSScriptRoot\..\tools\coneenv.ps1"
if (-not $Tests) { $Tests = @('bevel', 'bezier', 'conesound', 'deletefaces', 'detaillevel', 'displace', 'flowing', 'frames', 'heightfield', 'holeextras', 'lamplayers', 'landask', 'landquery', 'landtools', 'materialwords', 'meshfile', 'newform', 'openpatch', 'particles', 'plantgrow', 'plants', 'rock', 'roughen', 'sculptmesh', 'sculpttools', 'shapes', 'sky', 'smooth', 'sound', 'surfaces', 'texelbake', 'trees', 'units', 'worldnoise', 'written') }
$failed = 0
Push-Location $PSScriptRoot
foreach ($t in $Tests) {
  python "$snap\tools\congo\congo.py" test --release $t 2>&1 | Select-Object -Last 40
  if ($LASTEXITCODE -ne 0) { "FAILED: congo test $t (exit $LASTEXITCODE)"; $failed = 1 }
}
Pop-Location
exit $failed
