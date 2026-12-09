# W336 mutants of the accounts package: each breaks one rule of the new pieces (scrypt salt, rehash, reset, invitation page, device grant),
# and the accounts tests must FAIL on it (a test failure, not a compile error). Run on a copy of the package.
# Needs sqlite3.lib on LIB (sqlite\build-lib.ps1).
# usage: mutant-w336.ps1 [name ...]     (default: every mutant)
$snap = "C:\src\cone"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl;$PSScriptRoot\sqlite\c\out"
$env:PATH = "$env:PATH;C:\src\cone\deps\openssl"
$env:CONGO_HOME = "$PSScriptRoot\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$p = Get-Process -Id $PID; $p.PriorityClass = 'BelowNormal'

# Replaces 'from' with 'to' in 'text', refusing to go on when 'from' is not there (a mutant that changes nothing proves nothing)
function Edit-Mutant([string]$text, [string]$from, [string]$to) {
  if (-not $text.Contains($from)) { throw "mutant-w336: not found: $from" }
  $text.Replace($from, $to)
}

# Removes the line that carries CHECK:name
function Drop-Check([string]$text, [string]$name) {
  $lines = $text -split "`n"
  $kept = $lines | Where-Object { $_ -notmatch "CHECK:$name\b" }
  if ($kept.Count -eq $lines.Count) { throw "mutant-w336: no CHECK:$name" }
  $kept -join "`n"
}

$mutants = [ordered]@{
  salt        = { param($s) Edit-Mutant $s "let salt = randomBytes(LOCK_SALT_LEN); // CHECK:salt" "var salt = List[u8](); while salt.len() < LOCK_SALT_LEN { salt.push(7u8); } // CHECK:salt" }
  rehash      = { param($s) Edit-Mutant $s "if codeIsOld(want.view()) { kept = hashCode(code, lockLogN); }" "if false { kept = hashCode(code, lockLogN); }" }
  resetage    = { param($s) Drop-Check $s "resetage" }
  resetscope  = { param($s) Drop-Check $s "resetscope" }
  resetends   = { param($s) Drop-Check $s "resetends" }
  aboutclaimed = { param($s) Drop-Check $s "aboutclaimed" }
  aboutlapsed = { param($s) Drop-Check $s "aboutlapsed" }
  devicescope = { param($s) Edit-Mutant $s "self.session(account, profile, false, false, now) // CHECK:devicescope" "self.session(account, profile.slice(0usize, 0usize), false, false, now) // CHECK:devicescope" }
  once        = { param($s) Drop-Check $s "once" }
  slowdown    = { param($s) Edit-Mutant $s "let tooFast = last > 0i64 && now - last < interval; // CHECK:slowdown" "let tooFast = false; // CHECK:slowdown" }
  devicelock  = { param($s) Drop-Check $s "devicelock" }
  misslimit   = { param($s) Drop-Check $s "misslimit" }
}
$names = if ($args.Count -gt 0) { $args } else { $mutants.Keys }
$bad = 0
foreach ($n in $names) {
  $work = Join-Path $env:TEMP "w336-mutant-$n"
  if (Test-Path $work) { Remove-Item -Recurse -Force $work }
  New-Item -ItemType Directory $work | Out-Null
  Copy-Item -Recurse "$PSScriptRoot\accounts\src" "$work\src"
  Copy-Item -Recurse "$PSScriptRoot\accounts\tests" "$work\tests"
  Copy-Item "$PSScriptRoot\accounts\congo.toml" "$work\congo.toml"
  $src = (Get-Content -Raw "$work\src\accounts.cone").Replace("`r`n", "`n")
  $src = & $mutants[$n] $src
  [IO.File]::WriteAllText("$work\src\accounts.cone", $src)
  Push-Location $work
  $out = python "$snap\tools\congo\congo.py" test 2>&1 | Out-String
  Pop-Location
  if ($out -match 'could not compile') { Write-Host "mutant $n : DID NOT COMPILE"; $bad++ }
  elseif ($out -match 'test accounts \.\.\. FAILED') { Write-Host "mutant $n : caught" }
  else { Write-Host "mutant $n : SURVIVED"; $bad++ }
}
Write-Host "survivors or failed to build: $bad of $($names.Count)"
exit ([int]($bad -gt 0))
