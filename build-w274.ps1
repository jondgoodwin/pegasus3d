# Build, test or run a package of this lane with the default Cone compiler (C:\src\cone), at below-normal priority.
# usage: build-w274.ps1 PACKAGE [congo args...]   (default args: test)   e.g.  build-w274.ps1 sqlitesync test
$snap = "C:\src\cone"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:CONGO_HOME = "$PSScriptRoot\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$p = Get-Process -Id $PID; $p.PriorityClass = 'BelowNormal'
$pkg = $args[0]
Push-Location "$PSScriptRoot\$pkg"
$a = @(); if ($args.Count -gt 1) { foreach ($x in $args[1..($args.Count-1)]) { $a += $x } } else { $a += "test" }
python "$snap\tools\congo\congo.py" @a 2>&1 | Select-Object -Last 60
Pop-Location
