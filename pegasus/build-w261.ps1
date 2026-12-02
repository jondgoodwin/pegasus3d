# W261 build. The compiler is C:\src\cone's (read only: the 3D Web snapshot predates this repo's congo keys). The packages are
# C:\src\cone-pkgs-w261, Cone's packages as they were before 847f35332 (1 Dec 20:57, netmsg events as a value stream), which
# pegasus3d master has not followed yet.
$pk = "C:\src\cone-pkgs-w261"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64"
$env:CONGO_HOME = "$PSScriptRoot\..\tools\congo-home"
$env:CONEC = "C:\src\cone\build\x64-release\conec.exe"
$env:CONESTD = "C:\src\cone\build\x64-release\conestd.lib"
Push-Location $PSScriptRoot
(Get-Process -Id $PID).PriorityClass = 'BelowNormal'
python "$pk\tools\congo\congo.py" build --release 2>&1 | Select-Object -Last 40
Pop-Location
