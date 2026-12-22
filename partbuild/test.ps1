# Runs partbuild's congo tests with the default Cone compiler. Usage: pwsh -NoProfile -File partbuild\test.ps1 [test name filter]
# (tests\shapes has no .out file on master, so a run of every test reports that one failing; name the test you mean.)
param([string]$Name = '')
$snap = "C:\src\cone"
$env:CONGO_HOME = "$PSScriptRoot\..\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
Push-Location $PSScriptRoot
if ($Name) { python "$snap\tools\congo\congo.py" test $Name } else { python "$snap\tools\congo\congo.py" test }
$code = $LASTEXITCODE
Pop-Location
exit $code
