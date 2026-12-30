# Covers: pegasus/src/strip.cone, pegasus/src/desksheet.cone, pegasus/src/sheet.cone, pegasus/src/signin.cone, pegasus/src/playeractor.cone, accountservice/src/accountservice.cone, accounts/src/*.cone, pegasus/tools/fixtures/first.ddd
# W436: the account circle and its card, driven on the real input path in an away window (testenv.ps1), against a local account service and a server.
# Cases: sign in (the strip says who: log "browser: who: Ada signed in"), a restart with the kept token is signed in before any statement, the card
# opens from the circle, "Sign out my other devices", "Sign out" (token files gone, the service logs it, the strip says Sign in), "Switch account"
# (the Sign in sheet opens), and the mutant who-ignored (the identity is not told: the sign-in run must FAIL).
# Run from the pegasus folder:  pwsh -NoProfile -File toolsccount-circle-test.ps1 [-Scale 1.25]
# tab-order-skips and paste-one-box, which must make the register run fail.
# -Mutants adds the run broken on purpose (who-ignored), which the test must see. A merge does not run it: whoever changes this test runs it
# once with -Mutants and puts the log in their report.
param([string]$Scale = '1.0', [switch]$Big, [switch]$ShotsOnly, [switch]$Mutants)     # -Big: a 1920x1080 window; -ShotsOnly: only the sign-in run (the world, strip and card shots of the report, in build\drive)
$here = Split-Path -Parent $PSCommandPath
$pg = Split-Path -Parent $here
$root = Split-Path -Parent $pg
. (Join-Path $here 'testenv.ps1')
$env:PEGASUS_UI_SCALE = $Scale
if ($Big) { $env:PEGASUS_DRIVE_BIG = '1' }
$exe = Join-Path $pg 'build\release\pegasus.exe'
$out = Join-Path $pg 'build\drive'
New-Item -ItemType Directory -Force $out | Out-Null
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
function Lines($log, $pat) { @(Select-String -Path $log -Pattern $pat | ForEach-Object { $_.Line }) }
# The account service and the server are this checkout's own, never another tree's: one not built is a failure
$accExe = Join-Path $root 'accountservice\build\debug\accountservice.exe'
$srvExe = Join-Path $root 'pegasusserver\build\release\pegasusserver.exe'
foreach ($need in $accExe, $srvExe) {
  if (-not (Test-Path -LiteralPath $need -PathType Leaf)) { Write-Output "FAIL: no exe: looked for $need (build it)"; exit 1 }
}
$script:procs = @()
function Start-P($st, $name, $file, $argv) {
  $p = Start-Process -FilePath $file -ArgumentList $argv -WorkingDirectory $pg -RedirectStandardOutput "$st\$name.log" -RedirectStandardError "$st\$name.err" -PassThru -WindowStyle Hidden
  $script:procs += $p; $p
}
# The port a program bound (started with port 0), from its ready line (the regex's first group); 0 if it exits or says nothing in 60 s
function Wait-Port($proc, $file, $pattern) {
  $end = (Get-Date).AddSeconds(60)
  while ((Get-Date) -lt $end) {
    if (Test-Path $file) { $m = [regex]::Match("$(Get-Content $file -Raw)", $pattern); if ($m.Success) { return [int]$m.Groups[1].Value } }
    if ($proc.HasExited) { return 0 }
    Start-Sleep -Milliseconds 100
  }
  0
}
# A fresh stack: account service (fresh db), server. Returns @{st; url; port}.
function Start-Stack($tag, $approvedOnly) {
  $st =Join-Path $out "desk-$tag"
  Remove-Item $st -Recurse -Force -ErrorAction SilentlyContinue
  New-Item -ItemType Directory -Force $st | Out-Null
  Set-Content "$st\first-party.txt" @('test-world')
  $av = @("0", "$st\accounts.db", '--first-party', "$st\first-party.txt")
  if ($approvedOnly) { $av += @('--approved-only', '--owner', 'boss@door.test') }
  $acc = Start-P $st 'account' $accExe $av
  $aport = Wait-Port $acc "$st\account.log" 'listening on 127\.0\.0\.1:(\d+)'   # port 0: the service says which it bound
  if ($aport -eq 0) { throw 'the account service did not start' }
  $url = "http://127.0.0.1:$aport"
  $end = (Get-Date).AddSeconds(60)
  do { Start-Sleep -Milliseconds 500; try { Invoke-WebRequest "$url/jwks.json" -OutFile "$st\jwks.json" -UseBasicParsing } catch {} } until ((Test-Path "$st\jwks.json") -or (Get-Date) -gt $end)
  $srv = Start-P $st 'server' $srvExe @('--port', '0', '--loopback', '--world', 'tools\fixtures\first.ddd', '--world-id', 'test-world', '--account-keys', "$st\jwks.json", '--allow-guests', '--steps', '9000')
  $port = Wait-Port $srv "$st\server.log" 'Serving on UDP port (\d+)'
  if ($port -eq 0) { throw 'the server did not start' }
  @{ st = $st; url = $url; port = $port }
}
# One driven run. $more: 'paste' | 'type' (the lines written for the script's `more` file) .
function Run-Flow($stk, $drive, $moreName, $how, $mutant, [bool]$noCode = $false) {
  $st = $stk.st
  $log = Join-Path $out "$drive.log"
  Remove-Item (Join-Path $out "$moreName.txt") -ErrorAction SilentlyContinue
  if ($mutant) { $env:PEGASUS_MUTANT = $mutant }
  $env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "sheet-desk-cache-$PID"
  $script = Join-Path $here "drive\$drive.drive"
  # The strip's Sign in button and circle sit at fixed distances from the right edge, scaled: rewrite the clicks for the window width and scale
  $w = if ($Big) { 1920 } else { 1280 }; $sc = [double]::Parse($Scale, [Globalization.CultureInfo]::InvariantCulture)
  $script = Join-Path $out "$drive-run.drive"
  $signX = [int]($w - 85 * $sc); $circX = [int]($w - 60 * $sc); $yy = [int](22 * $sc)
  (Get-Content (Join-Path $here "drive\$drive.drive")) -replace '^click 1200 22$', "click $signX $yy" -replace '^click 1220 22$', "click $circX $yy" | Set-Content $script
  $p = Start-Process -NoNewWindow $exe -ArgumentList @('--no-audio', '--join', "127.0.0.1:$($stk.port)", '--world', 'tools\fixtures\first.ddd', '--world-id', 'test-world', '--account-url', $stk.url, '--signin-dir', "$st\dir", '--drive', $script, '--drive-log', $log, '--drive-dir', $out) `
    -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  $script:procs += $p
  if ($mutant) { Remove-Item Env:PEGASUS_MUTANT }
  $end = (Get-Date).AddSeconds(100)
  $code = $null; $seen = 0
  while ((Get-Date) -lt $end -and -not $p.HasExited -and -not $code -and -not $noCode) {
    $m = if (Test-Path "$st\account.log") { @(Select-String -Path "$st\account.log" -Pattern 'the code for ada@example.org is (\d{6})') } else { @() }
    if ($m.Count -gt $stk.seen) { $code = $m[$m.Count - 1].Matches[0].Groups[1].Value } else { Start-Sleep -Milliseconds 200 }
  }
  if ($code) {
    $stk.seen = $stk.seen + 1
    if ($how -eq 'paste') { Set-Content (Join-Path $out "$moreName.txt") @("clip $code", 'key ctrl-v', 'key enter') }
    else { Set-Content (Join-Path $out "$moreName.txt") @("type $code", 'key enter') }
  }
  if (-not $p.WaitForExit(150000)) { Stop-Process -Id $p.Id -Force; Write-Host "TIMEOUT: $drive" }
  @{ log = $log; code = $code; exit = $p.ExitCode; ok = ((Select-String -Path $log -Pattern 'drive: done' -Quiet) -and $p.ExitCode -eq 0) }
}
function Sign-InRun($tag, $mutant) {      # a stack, and a run that registers Ada and opens the card; returns @(stack, result)
  $s = Start-Stack $tag $false; $s.seen = 0
  $r = Run-Flow $s 'circle-in' 'circle-in-more' 'type' $mutant
  @($s, $r)
}
try {
  # 1. sign in: the strip is told who (the log), the circle and the card are shot
  $s1, $r1 = Sign-InRun 'circle1' $null
  Check 'sign in: ran to its end' $r1.ok
  Check 'sign in: the strip is told who, at once' ((Lines $r1.log 'browser: who: Ada signed in').Count -ge 1)
  Check 'sign in: the circle opened the card' ((Lines $r1.log 'browser: sheet: account card').Count -ge 1)
  Check 'sign in: kept the email beside the token' (Test-Path "$($s1.st)\dir\signedin.txt")
  if ($ShotsOnly) { throw 'shots only: done' }
  # 2. a start with the kept token: signed in before any statement; then the card's other devices and Sign out
  # 1b. W438: the same token, by keyboard only: F6, Tab x4 to the circle, Enter opens the card, Down reaches Sign out, Esc closes it
  $rk = Run-Flow $s1 'circle-keys' 'none' 'type' $null $true
  Check 'keys: ran to its end' $rk.ok
  Check 'keys: Tab reached the circle (strip focus 5)' ((Lines $rk.log 'shell: strip focus 5').Count -ge 1)
  Check 'keys: Enter on the circle opened the card' ((Lines $rk.log 'shell: strip enter on 5').Count -ge 1 -and (Lines $rk.log 'browser: sheet: account card').Count -ge 1)
  $r2 = Run-Flow $s1 'circle-restore' 'none' 'type' $null $true
  Check 'restore: ran to its end' $r2.ok
  Check 'restore: signed in from the kept token alone' ((Lines $r2.log 'browser: who: Ada signed in').Count -ge 1)
  # "Sign out my other devices": the service answered 200 and this device stayed signed in until the card's Sign out
  Check 'restore: Sign out my other devices was done by the service' ((Lines $r2.log 'signin: the other devices were signed out').Count -ge 1)
  Check 'restore: signed out from the card'((Lines $r2.log 'browser: who: signed out').Count -ge 1)
  Check 'restore: the toast says Signed out' ((Lines $r2.log 'browser: toast: Signed out').Count -ge 1)
  Check 'sign out: the token files are gone' (-not (Test-Path "$($s1.st)\dir\refresh.sec") -and -not (Test-Path "$($s1.st)\dir\refresh.txt") -and -not (Test-Path "$($s1.st)\dir\signedin.txt"))
  Check 'sign out: the account service ended the token' ((Lines "$($s1.st)\account.log" 'a device signed out').Count -ge 1)
  # 3. Switch account on a second sign-in (the first ones token was ended by Sign out): the Sign in sheet opens
  $s3, $r0 = Sign-InRun 'circle-switch' $null
  Check 'switch: signed in first' $r0.ok
  $r3 = Run-Flow $s3 'circle-switch' 'none' 'type' $null $true
  Check 'switch: ran to its end' $r3.ok
  Check 'switch: the Sign in sheet is open' ((Lines $r3.log 'browser: sheet: switch account: sign in').Count -ge 1)
  # 4. the bug back (who-ignored): the identity is not told, so the sign-in run must FAIL
  if ($Mutants) {
    $s4, $r4 = Sign-InRun 'circle-mutant' 'who-ignored'
    Check 'mutant who-ignored: the sign-in run FAILS' (-not $r4.ok)
  }
} catch { if ("$_" -ne 'shots only: done') { Write-Host "ERROR: $_"; $fail++ } } finally {
  foreach ($q in $script:procs) { if (-not $q.HasExited) { Stop-Process -Id $q.Id -Force } }
}
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'
