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
    $test = Edit-Mutant $test "fn askers[E: Engine](n: usize, svc: AccountStore[E]) List[Asker[E]] {" "fn askers(n: usize, file: &str) List[Asker] {"
    $test = Edit-Mutant $test "var made = List[Asker[E]]();" "var made = List[Asker]();"
    $test = Edit-Mutant $test "made.push(Asker[E](svc));" "made.push(Asker(Accounts[SqliteEngine].open(SqliteEngine.open(file).unwrap()).unwrap()));"
    foreach ($n in "20", "6") { $test = $test.Replace("askers[E](${n}usize, svc)", "askers(${n}usize, file.view())") }
    $test = Edit-Mutant $test "match await store.requestCode(email, client, now) {" "match accounts.requestCode(email.view(), client.view(), now) {"
    $src = (Get-Content -Raw "$work\src\accounts.cone").Replace("`r`n", "`n")
    $src = Edit-Mutant $src "  fn requestCode(" "  pub fn requestCode("
    [IO.File]::WriteAllText("$work\src\accounts.cone", $src)
  }
  if ($m -ne "outside") {
    $src = (Get-Content -Raw "$work\src\accounts.cone").Replace("`r`n", "`n")
    $src = Edit-Mutant $src "    engine.begin()?;`n    let out = self.issueCode(mail.view(), client, now);`n    self.finish[String](out)`n" "    self.issueCode(mail.view(), client, now)`n"
    [IO.File]::WriteAllText("$work\src\accounts.cone", $src)
  }
  [IO.File]::WriteAllText("$work\tests\accounts.cone", $test)
  # the copy runs one engine, so it expects that run's output
  [IO.File]::WriteAllText("$work\tests\accounts.out", "longest statement: 599 bytes`nall checks ran over SqliteEngine`n153 checks passed in 21 cases`n")

  Push-Location $work
  $out = python "$snap\tools\congo\congo.py" test 2>&1 | Out-String
  Pop-Location
  $clean = $out -match 'test accounts \.\.\. ok'
  $limits = $out -match 'test accounts \.\.\. FAILED' -and $out -match 'burst rule holds|hourly rule holds'
  if ($m -eq "both") { if ($limits) { Write-Host "mutant $m : caught" } else { Write-Host "mutant $m : SURVIVED (or did not run)"; $wrong++ } }
  else { if ($clean) { Write-Host "mutant $m : passes (as expected)" } else { Write-Host "mutant $m : FAILED unexpectedly"; $wrong++ } }
  if (-not $clean) { $out -split "`n" | Where-Object { $_ -match 'rule holds|checks passed|at once|^Error' } | Select-Object -First 12 | ForEach-Object { Write-Host "    $_" } }
}
Write-Host "wrong outcomes: $wrong of 3"
exit $wrong
