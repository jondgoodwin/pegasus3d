# Build the guide browser with the Cone compiler that CONE_ROOT names (default C:\src\cone); prints the last lines of the build
$snap = if ($env:CONE_ROOT) { $env:CONE_ROOT } else { 'C:\src\cone' }
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;$snap\deps\openssl"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64"
$env:CONGO_HOME = "$PSScriptRoot\tools\congo-home"   # where congo finds the conescript package (tools\congo-home\config.toml)
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
Push-Location "$PSScriptRoot\guidebrowser"
python "$snap\tools\congo\congo.py" build --release 2>&1 | Select-Object -Last 40
Pop-Location
