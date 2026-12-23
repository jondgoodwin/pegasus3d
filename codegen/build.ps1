# Build and test codegen with the Cone compiler that tools\coneenv.ps1 names
. "$PSScriptRoot\..\tools\coneenv.ps1"
Push-Location $PSScriptRoot
python "$snap\tools\congo\congo.py" build --release 2>&1 | Select-Object -Last 40
Pop-Location
