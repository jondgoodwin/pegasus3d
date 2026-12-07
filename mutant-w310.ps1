# W310 mutants of the account store's one-writer rule, run on copies of the accounts package (SqliteEngine run only).
#   both     requests run outside the store actor (each asker has its own Accounts on the same database file) AND code issue has no
#            transaction: the simultaneous-limit case must FAIL
#   outside  only outside the actor (the transaction still holds the limits): passes
#   notxn    only no transaction (the actor still runs them one at a time): passes
# usage: mutant-w310.ps1
$snap = "C:\src\cone"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:PATH = "$env:PATH;C:\src\cone\deps\openssl"
$env:CONGO_HOME = "$PSScriptRoot\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$p = Get-Process -Id $PID; $p.PriorityClass = 'BelowNormal'

# Replaces 'from' with 'to' in 'text', refusing to go on when 'from' is not there (a mutant that changes nothing proves nothing)
function Edit-Mutant([string]$text, [string]$from, [string]$to) {
  if (-not $text.Contains($from)) { throw "mutant-w310: not found: $from" }
  $text.Replace($from, $to)
}

$wrong = 0
foreach ($m in "both", "outside", "notxn") {
  $work = Join-Path $env:TEMP "w310-mutant-$m"
  if (Test-Path $work) { Remove-Item -Recurse -Force $work }
  New-Item -ItemType Directory $work | Out-Null
  Copy-Item -Recurse "$PSScriptRoot\accounts\src" "$work\src"
  Copy-Item -Recurse "$PSScriptRoot\accounts\tests" "$work\tests"
  Copy-Item "$PSScriptRoot\accounts\congo.toml" "$work\congo.toml"

  $test = (Get-Content -Raw "$work\tests\accounts.cone").Replace("`r`n", "`n")
  $test = Edit-Mutant $test "  let inMemory = Checker[MemEngine]();`n" "  if false {`n  let inMemory = Checker[MemEngine]();`n"
  $test = Edit-Mutant $test "String());`n  actors.waitQuiet();`n" "String());`n  }`n  actors.waitQuiet();`n"
  if ($m -ne "notxn") {
    $test = Edit-Mutant $test "actor Asker[E: Engine] {`n  store: AccountStore[E];" "actor Asker {`n  accounts: Accounts[SqliteEngine];"
    $test = Edit-Mutant $test "match await store.requestCode(email, client, now) {" "match accounts.requestCode(email.view(), client.view(), now) {"
    $test = Edit-Mutant $test "Asker[E](svc)" "Asker(Accounts[SqliteEngine].open(SqliteEngine.open(file.view()).unwrap()).unwrap())"
    $src = (Get-Content -Raw "$work\src\accounts.cone").Replace("`r`n", "`n")
    $src = Edit-Mutant $src "  fn requestCode(" "  pub fn requestCode("
    Set-Content -NoNewline "$work\src\accounts.cone" $src
  }
  if ($m -ne "outside") {
    $src = (Get-Content -Raw "$work\src\accounts.cone").Replace("`r`n", "`n")
    $src = Edit-Mutant $src "    engine.begin()?;`n    let out = self.issueCode(mail.view(), client, now);`n    self.finish[String](out)`n" "    self.issueCode(mail.view(), client, now)`n"
    Set-Content -NoNewline "$work\src\accounts.cone" $src
  }
  Set-Content -NoNewline "$work\tests\accounts.cone" $test

  Push-Location $work
  $out = python "$snap\tools\congo\congo.py" test 2>&1 | Out-String
  Pop-Location
  # the expected output names both engines, so a copy that runs one never matches it: judge by the checks themselves
  $ran = $out -match 'all checks ran over SqliteEngine'
  $limits = $out -match 'burst rule holds|hourly rule holds'
  $clean = $out -match '\+84 checks passed in 15 cases'
  if (-not $ran) { Write-Host "mutant $m : DID NOT RUN"; Write-Host ($out -split "`n" | Select-Object -Last 30 | Out-String); $wrong++ }
  elseif ($m -eq "both") { if ($limits) { Write-Host "mutant $m : caught" } else { Write-Host "mutant $m : SURVIVED"; $wrong++ } }
  else { if ($clean) { Write-Host "mutant $m : passes (as expected)" } else { Write-Host "mutant $m : FAILED unexpectedly"; $wrong++ } }
  $out -split "`n" | Where-Object { $_ -match 'rule holds|checks passed|failed|asking at once|expected' } | Select-Object -First 8 | ForEach-Object { Write-Host "    $_" }
}
Write-Host "wrong outcomes: $wrong of 3"
exit $wrong
