# Build, test or run a package of this lane with the Cone compiler that tools\coneenv.ps1 names, at below-normal priority.
# usage: build-w274.ps1 PACKAGE [congo args...]   (default args: test)   e.g.  build-w274.ps1 worldstore test
. "$PSScriptRoot\tools\coneenv.ps1"
$p = Get-Process -Id $PID; $p.PriorityClass = 'BelowNormal'
$pkg = $args[0]
Push-Location "$PSScriptRoot\$pkg"
$a = @(); if ($args.Count -gt 1) { foreach ($x in $args[1..($args.Count-1)]) { $a += $x } } else { $a += "test" }
python "$snap\tools\congo\congo.py" @a 2>&1 | Select-Object -Last 60
Pop-Location
