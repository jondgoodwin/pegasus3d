# The mutant: the journal with its checksum check dropped (the line marked CHECK:crc). The tests must fail on it.
# usage: mutant-w268.ps1     (copies worldjournal to $env:TEMP\w268-mutant, mutates the copy, runs its tests)
$snap = "C:\src\cone-wt-3dweb-dec1"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:CONGO_HOME = "$PSScriptRoot\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$p = Get-Process -Id $PID; $p.PriorityClass = 'BelowNormal'
$work = Join-Path $env:TEMP "w268-mutant"
if (Test-Path $work) { Remove-Item -Recurse -Force $work }
New-Item -ItemType Directory $work | Out-Null
Copy-Item -Recurse "$PSScriptRoot\worldjournal\src" "$work\src"
Copy-Item -Recurse "$PSScriptRoot\worldjournal\tests" "$work\tests"
Copy-Item "$PSScriptRoot\worldjournal\congo.toml" "$work\congo.toml"
$src = "$work\src\worldjournal.cone"
$lines = Get-Content $src
$hit = $lines | Where-Object { $_ -match 'CHECK:crc' }
if ($hit.Count -ne 1) { throw "expected one CHECK:crc line, found $($hit.Count)" }
$lines = $lines | Where-Object { $_ -notmatch 'CHECK:crc' }
Set-Content $src $lines
Push-Location $work
python "$snap\tools\congo\congo.py" test 2>&1 | Select-Object -Last 25
Pop-Location
