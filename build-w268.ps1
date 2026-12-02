# Build and test the worldjournal package with the 3D Web lane's Cone snapshot, at below-normal priority.
# usage: build-w268.ps1 [congo args...]   (default: test)
$snap = "C:\src\cone-wt-3dweb-dec1"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:CONGO_HOME = "$PSScriptRoot\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$p = Get-Process -Id $PID; $p.PriorityClass = 'BelowNormal'
Push-Location "$PSScriptRoot\worldjournal"
$a = @(); if ($args.Count -gt 0) { foreach ($x in $args) { $a += $x } } else { $a += "test" }
python "$snap\tools\congo\congo.py" @a 2>&1 | Select-Object -Last 60
Pop-Location
