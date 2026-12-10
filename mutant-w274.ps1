# Mutants of jose: for each CHECK:<name> line of checkStatement, a copy of the package with that line removed; its tests must FAIL.
# usage: mutant-w274.ps1 [PACKAGE-with-markers=jose] [source file=jose.cone]
$pkg = if ($args.Count -gt 0) { $args[0] } else { "jose" }
$file = if ($args.Count -gt 1) { $args[1] } else { "jose.cone" }
. "$PSScriptRoot\mutant-lib.ps1"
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
  $run = Invoke-MutantTest $work $snap 900
  # the package's test must fail, within the time allowed, after compiling; the failing check's text is printed for reading
  $verdict = Get-MutantVerdict $run $pkg $null
  Write-Host "mutant $n : $verdict"
  if ($verdict -eq "caught") { ($run.Out -split "`n" | Where-Object { $_ -match 'FAIL|expected|differs|^\s+[-+]' } | Select-Object -First 3 | ForEach-Object { Write-Host "    $_" }) }
  else { $bad++ }
}
Write-Host "not caught: $bad of $($names.Count)"
exit $bad
