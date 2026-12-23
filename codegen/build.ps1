# Build and test codegen with the Cone compiler that CONE_ROOT names (default C:\src\cone)
$snap = if ($env:CONE_ROOT) { $env:CONE_ROOT } else { 'C:\src\cone' }
$env:CONGO_HOME = "$PSScriptRoot\..\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
Push-Location $PSScriptRoot
python "$snap\tools\congo\congo.py" build --release 2>&1 | Select-Object -Last 40
Pop-Location
