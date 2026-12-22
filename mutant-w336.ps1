# W336/W393 mutants of the accounts package: each breaks one rule of the new pieces (scrypt salt, rehash, reset, invitation page, device
# grant, the device's shown details), and the accounts tests must FAIL on it, on a check named here. Run on a copy of the package.
# A mutant is "caught" only if it compiled, the run failed within the time allowed, and a named check is among the failures
# (mutant-lib.ps1): otherwise it is reported as did not compile / timed out / survived / failed but no named check.
# Needs sqlite3.lib on LIB (sqlitesync\build-lib.ps1).
# usage: mutant-w336.ps1 [name ...]     (default: every mutant)
. "$PSScriptRoot\mutant-lib.ps1"
$snap = "C:\src\cone"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl;$PSScriptRoot\sqlitesync\c\out"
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

# name = { the change }, and the regex of the check texts one of which must be among the failures
$mutants = [ordered]@{
  salt        = @({ param($s) Edit-Mutant $s "let salt = randomBytes(LOCK_SALT_LEN); // CHECK:salt" "var saltBytes = List[u8](); var si = 0usize; while si < LOCK_SALT_LEN { saltBytes.push(7u8); si = si + 1usize; } let salt = saltBytes; // CHECK:salt" }, "different hashes")
  rehash      = @({ param($s) Edit-Mutant $s "if codeIsOld(want.view()) { kept = hashCode(code, lockLogN); }" "if false { kept = hashCode(code, lockLogN); }" }, "written again as scrypt|verifies so|rehash")
  resetage    = @({ param($s) Drop-Check $s "resetage" }, "older than 10 minutes|cannot reset it")
  resetscope  = @({ param($s) Drop-Check $s "resetscope" }, "one profile only|cannot reset|nor can a device")
  resetends   = @({ param($s) Drop-Check $s "resetends" }, "ends the device's sign-in")
  aboutclaimed = @({ param($s) Drop-Check $s "aboutclaimed" }, "once claimed")
  aboutlapsed = @({ param($s) Drop-Check $s "aboutlapsed" }, "once lapsed")
  devicescope = @({ param($s) Edit-Mutant $s "self.session(account, profile, false, false, now) // CHECK:devicescope" "self.session(account, profile.slice(0usize, 0usize), false, false, now) // CHECK:devicescope" }, "not the holder's|speaks as the child")
  once        = @({ param($s) Drop-Check $s "once" }, "good once|answered once")
  slowdown    = @({ param($s) Edit-Mutant $s "let tooFast = last > 0i64 && now - last < interval; // CHECK:slowdown" "let tooFast = false; // CHECK:slowdown" }, "too soon|slow_down")
  devicelock  = @({ param($s) Drop-Check $s "devicelock" }, "needs its code|profile code is needed")
  misslimit   = @({ param($s) Drop-Check $s "misslimit" }, "even the right one is refused|too many wrong")
  devicelife  = @({ param($s) Edit-Mutant $s "const DEVICE_LIFE = 300i64;" "const DEVICE_LIFE = 600i64;" }, "lasts 5 minutes")
  showsignin  = @({ param($s) Drop-Check $s "showsignin" }, "shown only to someone signed in")
  showkind    = @({ param($s) Edit-Mutant $s "if plain { out.appendByte(c); }" "out.appendByte(c);" }, "cut to safe characters")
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
  $src = & $mutants[$n][0] $src
  [IO.File]::WriteAllText("$work\src\accounts.cone", $src)
  $run = Invoke-MutantTest $work $snap 900
  $verdict = Get-MutantVerdict $run "accounts" $mutants[$n][1]
  Set-Content "$PSScriptRoot\build\mut-w336-$n.txt" $run.Out
  Write-Host "mutant $n : $verdict"
  if ($verdict -ne "caught") { $bad++ }
}
Write-Host "not caught: $bad of $($names.Count)"
exit ([int]($bad -gt 0))
