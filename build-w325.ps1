# Build, test or run a package against the Cone PR #2093 tree (W325), at below-normal priority.
# usage: build-w325.ps1 PACKAGE [congo args...]   (default args: test)   e.g.  build-w325.ps1 worldstore test
# Set W325_SNAP to build against another Cone tree.
$snap = "C:\src\cone-wt-3225"
if ($env:W325_SNAP) { $snap = $env:W325_SNAP }
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:CONGO_HOME = "$PSScriptRoot\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$p = Get-Process -Id $PID; $p.PriorityClass = 'BelowNormal'
$pkg = $args[0]
Push-Location "$PSScriptRoot\$pkg"
$a = @(); if ($args.Count -gt 1) { foreach ($x in $args[1..($args.Count-1)]) { $a += $x } } else { $a += "test" }
python "$snap\tools\congo\congo.py" @a 2>&1
$code = $LASTEXITCODE
Pop-Location
exit $code
