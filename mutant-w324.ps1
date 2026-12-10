# W324 mutant: a transfer that gives the profile a NEW id (a copy under the receiver) must FAIL the accounts tests, since every
# world's id of the profile would change. Run on a copy of the accounts package. Needs sqlite3.lib on LIB (sqlite\build-lib.ps1).
# usage: mutant-w324.ps1
$snap = "C:\src\cone"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl;$PSScriptRoot\sqlite\c\out"
$env:PATH = "$env:PATH;C:\src\cone\deps\openssl"
$env:CONGO_HOME = "$PSScriptRoot\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$p = Get-Process -Id $PID; $p.PriorityClass = 'BelowNormal'

# Replaces 'from' with 'to' in 'text', refusing to go on when 'from' is not there (a mutant that changes nothing proves nothing)
function Edit-Mutant([string]$text, [string]$from, [string]$to) {
  if (-not $text.Contains($from)) { throw "mutant-w324: not found: $from" }
  $text.Replace($from, $to)
}

$work = Join-Path $env:TEMP "w324-mutant-newid"
if (Test-Path $work) { Remove-Item -Recurse -Force $work }
New-Item -ItemType Directory $work | Out-Null
Copy-Item -Recurse "$PSScriptRoot\accounts\src" "$work\src"
Copy-Item -Recurse "$PSScriptRoot\accounts\tests" "$work\tests"
Copy-Item "$PSScriptRoot\accounts\congo.toml" "$work\congo.toml"

$src = (Get-Content -Raw "$work\src\accounts.cone").Replace("`r`n", "`n")
$src = Edit-Mutant $src "    _ = engine.run(Query.ProfileMove, &with2(Value.blob(account), Value.blob(id.view())))?; // CHECK:move`n" "    let fresh = self.insertProfile(account, row.0.view(), row.1.view(), false, now)?;`n"
$src = Edit-Mutant $src "Ok[Profile, AnyError](Profile(b64u(id.view()), name, bandOf(row.1.view()), false, false, false))" "Ok[Profile, AnyError](Profile(b64u(fresh.view()), name, bandOf(row.1.view()), false, false, false))"
[IO.File]::WriteAllText("$work\src\accounts.cone", $src)

Push-Location $work
$out = python "$snap\tools\congo\congo.py" test 2>&1 | Out-String
Pop-Location
$caught = $out -match 'test accounts \.\.\. FAILED' -and $out -match 'keeps its id'
$out -split "`n" | Where-Object { $_ -match 'keeps its id|same|checks passed|^Error|test accounts' } | Select-Object -First 12 | ForEach-Object { Write-Host "    $_" }
if ($caught) { Write-Host "mutant newid : caught"; exit 0 }
Write-Host "mutant newid : SURVIVED (or did not run)"
exit 1
