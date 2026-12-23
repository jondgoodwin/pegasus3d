# Build the guide browser with the Cone compiler that tools\coneenv.ps1 names; prints the last lines of the build
. "$PSScriptRoot\tools\coneenv.ps1"
Push-Location "$PSScriptRoot\guidebrowser"
python "$snap\tools\congo\congo.py" build --release 2>&1 | Select-Object -Last 40
Pop-Location
