# Mutants of jose: for each CHECK:<name> line of checkStatement, a copy of the package with that line removed; its tests must FAIL.
# usage: mutant-w274.ps1 [PACKAGE-with-markers=jose] [source file=jose.cone]
$pkg = if ($args.Count -gt 0) { $args[0] } else { "jose" }
$file = if ($args.Count -gt 1) { $args[1] } else { "jose.cone" }
$snap = "C:\src\cone"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:PATH = "$env:PATH;C:\src\cone\deps\openssl"
$env:CONGO_HOME = "$PSScriptRoot\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$p = Get-Process -Id $PID; $p.PriorityClass = 'BelowNormal'
$names = (Get-Content "$PSScriptRoot\$pkg\src\$file" | Select-String 'CHECK:(\w+)' | ForEach-Object { $_.Matches[0].Groups[1].Value })
$bad = 0
foreach ($n in $names) {
  $work = Join-Path $env:TEMP "w274-mutant-$n"
  if (Test-Path $work) { Remove-Item -Recurse -Force $work }
  New-Item -ItemType Directory $work | Out-Null
  Copy-Item -Recurse "$PSScriptRoot\$pkg\src" "$work\src"
  Copy-Item -Recurse "$PSScriptRoot\$pkg\tests" "$work\tests"
  Copy-Item "$PSScriptRoot\$pkg\congo.toml" "$work\congo.toml"
  $src = "$work\src\$file"
  $lines = Get-Content $src
  $lines = $lines | Where-Object { $_ -notmatch "CHECK:$n\b" }
  Set-Content $src $lines
  Push-Location $work
  $out = python "$snap\tools\congo\congo.py" test 2>&1 | Out-String
  Pop-Location
  if ($out -match 'test .* FAILED') { Write-Host "mutant $n : caught" } else { Write-Host "mutant $n : SURVIVED"; $bad++ }
}
Write-Host "survivors: $bad of $($names.Count)"
exit $bad
