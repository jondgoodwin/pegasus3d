# W396 mutants of the accounts package: each breaks one rule of the closed door (approval gate, owner check, CSRF token, sign-out keeps the
# caller's own login), and the accounts tests must FAIL on it, on a check named here. Run on a copy of the package.
# A mutant is "caught" only if it compiled, the run failed within the time allowed, and a named check is among the failures
# (mutant-lib.ps1): otherwise it is reported as did not compile / timed out / survived / failed but no named check.
# Needs sqlite3.lib on LIB (sqlite\build-lib.ps1).
# usage: mutant-w396.ps1 [name ...]     (default: every mutant)
. "$PSScriptRoot\mutant-lib.ps1"
$snap = "C:\src\cone"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl;$PSScriptRoot\sqlite\c\out"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:CONGO_HOME = "$PSScriptRoot\tools\congo-home"
$env:CONEC = "$snap\build\x64-release\conec.exe"
$env:CONESTD = "$snap\build\x64-release\conestd.lib"
$p = Get-Process -Id $PID; $p.PriorityClass = 'BelowNormal'

# Replaces 'from' with 'to' in 'text', refusing to go on when 'from' is not there (a mutant that changes nothing proves nothing)
function Edit-Mutant([string]$text, [string]$from, [string]$to) {
  if (-not $text.Contains($from)) { throw "mutant-w396: not found: $from" }
  $text.Replace($from, $to)
}

# Removes the line that carries CHECK:name
function Drop-Check([string]$text, [string]$name) {
  $lines = $text -split "`n"
  $kept = $lines | Where-Object { $_ -notmatch "CHECK:$name\b" }
  if ($kept.Count -eq $lines.Count) { throw "mutant-w396: no CHECK:$name" }
  $kept -join "`n"
}

# name = { the change }, and the regex of the check texts one of which must be among the failures
$mutants = [ordered]@{
  approved  = @({ param($s) Drop-Check $s "approved" }, "refused with not_ready|starts pending|pending account does not|invitation of a pending")
  owner     = @({ param($s) Edit-Mutant $s "_ = self.ownerOf(access, now)?; // CHECK:owner`n    let list" "_ = self.holderOf(access, now)?; // CHECK:owner`n    let list" }, "sees nothing")
  ownerpost = @({ param($s) Drop-Check $s "ownerpost" }, "even with a token valid for its own session")
  csrf      =@({ param($s) Drop-Check $s "csrf" }, "without the page's token")
  keepmine  = @({ param($s) Edit-Mutant $s "Value.blob(hash.view())))?; // CHECK:keepmine" "Value.blob(hashOf(`"none`").view())))?; // CHECK:keepmine" }, "A's still works")
}
$names = if ($args.Count -gt 0) { $args } else { $mutants.Keys }
$bad = 0
foreach ($n in $names) {
  $work = Join-Path $env:TEMP "w396-mutant-$n"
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
  Set-Content "$PSScriptRoot\build\mut-w396-$n.txt" $run.Out
  Write-Host "mutant $n : $verdict"
  if ($verdict -ne "caught") { $bad++ }
}
Write-Host "not caught: $bad of $($names.Count)"
exit ([int]($bad -gt 0))
