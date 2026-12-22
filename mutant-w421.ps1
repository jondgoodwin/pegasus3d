# W421 mutants of registering in one step; each must be CAUGHT by a named check.
#  band-stored : the band is taken at registration and never recomputed (accounts tests, "once the clock passes the birthday")
#  birth-leaks : /profiles gives the date of birth beside the band (register-live-test.ps1, "/profiles never carries the date")
#  code-tells  : /code answers differently for an address that has an account (register-live-test.ps1, "byte-identical")
# band-stored runs on a copy of the package; the other two edit accounts\src in place, build the service, run the live test, and restore
# the file with git (a throw-away change, never committed). Needs sqlite3.lib on LIB (sqlitesync\build-lib.ps1).
# usage: mutant-w421.ps1 [name ...]
. "$PSScriptRoot\mutant-lib.ps1"
$snap = "C:\src\cone"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl;$PSScriptRoot\sqlitesync\c\out"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:CONGO_HOME = "$PSScriptRoot\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$p = Get-Process -Id $PID; $p.PriorityClass = 'BelowNormal'
function Edit-Mutant([string]$text, [string]$from, [string]$to) {
  if (-not $text.Contains($from)) { throw "mutant-w421: not found: $from" }
  $text.Replace($from, $to)
}
$mutants = [ordered]@{
  "band-stored" = @({ param($s)
      $s = Edit-Mutant $s "case let Some(b) { bandFromBirth(b, now) }" "case let Some(b) { bandOf(stored) }"
      Edit-Mutant $s "    _ = self.insertProfileBorn(id.view(), nick.view(), `"`", birth, true, now)?;" "    var atBirth = String(); match parseBirth(birth) { case let Some(bb) { atBirth = bandFromBirth(bb, now); } case is None[(i64, i64, i64)] {} }`n    _ = self.insertProfileBorn(id.view(), nick.view(), atBirth.view(), birth, true, now)?;" },
    "once the clock passes the birthday|born 18 years ago|neither the alias nor the band")
}
$inPlace = [ordered]@{
  "birth-leaks" = @({ param($s) Edit-Mutant $s "bandAt(rows[i][2usize].asText().view(), rows[i][4usize].asText().view(), now), rows[i][3usize]" "{ var lk = bandAt(rows[i][2usize].asText().view(), rows[i][4usize].asText().view(), now); lk.append(`" `"); lk.append(rows[i][4usize].asText().view()); lk }, rows[i][3usize]" },
    "FAIL /profiles never carries the date")
  "code-tells" = @({ param($s) Edit-Mutant $s "    let known = found.len() > 0usize;" "    let known = found.len() > 0usize;`n    if known && name.len > 0usize { return refusal[String](`"already registered`"); }" },
    "FAIL the /code answer is byte-identical")
}
$bad = 0; $total = 0
$names = if ($args.Count -gt 0) { $args } else { @($mutants.Keys) + @($inPlace.Keys) }
foreach ($n in $names) {
  $total++
  if ($mutants.Contains($n)) {
    $work = Join-Path $env:TEMP "w421-mutant-$n"
    if (Test-Path $work) { Remove-Item -Recurse -Force $work }
    New-Item -ItemType Directory $work | Out-Null
    Copy-Item -Recurse "$PSScriptRoot\accounts\src" "$work\src"; Copy-Item -Recurse "$PSScriptRoot\accounts\tests" "$work\tests"; Copy-Item "$PSScriptRoot\accounts\congo.toml" "$work\congo.toml"
    $src = (Get-Content -Raw "$work\src\accounts.cone").Replace("`r`n", "`n")
    [IO.File]::WriteAllText("$work\src\accounts.cone", (& $mutants[$n][0] $src))
    $run = Invoke-MutantTest $work $snap 900
    $verdict = Get-MutantVerdict $run "accounts" $mutants[$n][1]
    Set-Content "$PSScriptRoot\build\mut-w421-$n.txt" $run.Out
  } else {
    $f = "$PSScriptRoot\accounts\src\accounts.cone"
    $orig = Get-Content -Raw $f
    try {
      [IO.File]::WriteAllText($f, (& $inPlace[$n][0] ($orig.Replace("`r`n", "`n"))))
      Push-Location "$PSScriptRoot\accountservice"
      $b = & python "$snap\tools\congo\congo.py" build 2>&1 | Out-String
      Pop-Location
      $t = & pwsh -NoProfile -File "$PSScriptRoot\accountservice\register-live-test.ps1" 2>&1 | Out-String
      Set-Content "$PSScriptRoot\build\mut-w421-$n.txt" $t
      $verdict = if ($t -match $inPlace[$n][1]) { "caught" } elseif ($t -match "PASSED") { "survived" } elseif ($t -match "FAIL") { "failed, but no named check" } else { "did not run" }
    } finally { [IO.File]::WriteAllText($f, $orig) }
  }
  Write-Host "mutant $n : $verdict"
  if ($verdict -ne "caught") { $bad++ }
}
Write-Host "not caught: $bad of $total"
exit ([int]($bad -gt 0))
