# W261 build. Compiler and packages: C:\src\cone-wt-3dweb-dec1 (Cone 12f5b1081, before netmsg 847f35332). Read only. Runs below normal priority.
$snap = "C:\src\cone-wt-3dweb-dec1"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64"
$env:CONGO_HOME = "$PSScriptRoot\..\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
Push-Location $PSScriptRoot
(Get-Process -Id $PID).PriorityClass = 'BelowNormal'
python "$snap\tools\congo\congo.py" build --release 2>&1 | Select-Object -Last 40
Pop-Location
