# W396 mutants of the accounts package: each breaks one rule of the closed door (approval gate, owner check, CSRF token, sign-out keeps the
# caller's own login), and the accounts tests must FAIL on it, on a check named here. Run on a copy of the package.
# A mutant is "caught" only if it compiled, the run failed within the time allowed, and a named check is among the failures
# (mutant-lib.ps1): otherwise it is reported as did not compile / timed out / survived / failed but no named check.
# Needs sqlite3.lib on LIB (sqlitesync\build-lib.ps1).
# usage: mutant-w396.ps1 [name ...]     (default: every mutant)
. "$PSScriptRoot\mutant-lib.ps1"
$snap = "C:\src\cone"
$env:LIB = "$env:LIB;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl;$PSScriptRoot\sqlitesync\c\out"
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
# The mutant of the service rather than the package: "an email link approves directly". A GET on /admin/approve (what a link in a mail
# is) approves the first waiting address for the owner's session. The service is built from a copy and the live test (which says a
# link must not approve) is run on it: it must fail on the check named here. Needs a free copy folder beside the real one.
$linkMutant = "linkapproves"
function Test-LinkApproves {
  $work = "$PSScriptRoot\accountservice-mut"
  if (Test-Path $work) { Remove-Item -Recurse -Force $work }
  Copy-Item -Recurse "$PSScriptRoot\accountservice" $work
  Remove-Item -Recurse -Force "$work\build" -ErrorAction SilentlyContinue
  try {
    $f = "$work\src\accountservice.cone"
    $src = (Get-Content -Raw $f).Replace("`r`n", "`n")
    $guard = "    if method.view() != `"POST`" { return HttpResponse.bytes(404u16, String.from(`"not found\n`")); }`n"
    $link = @"
    if method.view() == "GET" && path.view().startsWith("/admin/approve") {
      let ltok = adminToken(req.header("Authorization") as &str, req.header("Cookie") as &str);
      match await store.adminView(String.from(ltok.view()), nowSeconds()) {
        case let Err(e) { return notFound(); }
        case let Ok(v) {
          if v.pending.len() > 0usize {
            let lem = v.pending[0usize].email.clone();
            let lcs = v.csrf.clone();
            _ = await store.adminAnswer(String.from(ltok.view()), lcs, lem, true, nowSeconds());
          }
          return htmlReply(200u16, String.from("approved"), false);
        }
      }
    }

"@.Replace("`r`n", "`n")
    $src = Edit-Mutant $src $guard ($link + $guard)
    [IO.File]::WriteAllText($f, $src)
    Push-Location $work
    $b = & python "$snap\tools\congo\congo.py" build 2>&1 | Out-String
    Pop-Location
    if (-not (Test-Path "$work\build\debug\accountservice.exe")) { Set-Content "$PSScriptRoot\build\mut-w396-$linkMutant.txt" $b; return "did not compile" }
    $t = & pwsh -NoProfile -File "$work\approved-live-test.ps1" 2>&1 | Out-String
    Set-Content "$PSScriptRoot\build\mut-w396-$linkMutant.txt" $t
    if ($t -match "FAIL a link in a mail cannot approve") { return "caught" }
    if ($t -match "PASSED") { return "survived" }
    return "failed, but no named check"
  } finally { Remove-Item -Recurse -Force $work -ErrorAction SilentlyContinue }
}
$names = if ($args.Count -gt 0) { $args } else { @($mutants.Keys) + $linkMutant }
$bad = 0
$total = 0
if ($names -contains $linkMutant) {
  $verdict = Test-LinkApproves
  Write-Host "mutant $linkMutant : $verdict"
  if ($verdict -ne "caught") { $bad++ }
  $names = @($names | Where-Object { $_ -ne $linkMutant })
  $total = 1
}
$total = $total + $names.Count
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
Write-Host "not caught: $bad of $total"
exit ([int]($bad -gt 0))
