# Covers: pegasus/src/desksheet.cone, pegasus/src/sheet.cone, pegasus/src/signin.cone, pegasus/src/strip.cone, pegasus/src/surface.cone, pegasus/src/theme.cone, pegasus/src/drive.cone
# Covers: accountservice/src/accountservice.cone, accounts/src/*.cone, pegasus/tools/drive/register.drive, pegasus/tools/drive/signin.drive, pegasus/tools/drive/waiting.drive, pegasus/tools/fixtures/first.ddd
# W420: the desktop sheets driven on the real keyboard path (drive\register.drive, drive\signin.drive, drive\waiting.drive) against a local account service and a server
# that takes guests, in an away window (testenv.ps1). Codes come from the service's log ("the code for E is NNNNNN").
# Run from the pegasus folder:  pwsh -NoProfile -File tools\sheet-desk-test.ps1 [-Scale 1.25]
# Cases: register (+ wrong code, pasted code, toast), sign in again (typed code), --approved-only (the waiting sheet), and the mutants
# tab-order-skips and paste-one-box, which must make the register run fail.
# -Mutants adds those two runs, which the test must see. A merge does not run them: whoever changes this test runs it once with -Mutants and
# puts the log in their report.
param([string]$Scale = '1.0', [switch]$Big, [switch]$Mutants)     # -Big: a 1920x1080 window (the shots of the report: -Scale 1.25 with and without -Big)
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
$exeRoot = $root       # the server and the account service come from this checkout, else from the main one (a worktree builds only pegasus)
foreach ($need in 'pegasusserver\build\release\pegasusserver.exe', 'accountservice\build\debug\accountservice.exe') {
  if (-not (Test-Path -LiteralPath (Join-Path $root $need) -PathType Leaf)) { $exeRoot = 'C:\src\pegasus3d' }
}
$root = $exeRoot
foreach ($need in 'pegasusserver\build\release\pegasusserver.exe', 'accountservice\build\debug\accountservice.exe') {
  if (-not (Test-Path -LiteralPath (Join-Path $root $need) -PathType Leaf)) { Write-Output "FAIL: no exe: looked for $(Join-Path $root $need) (build it)"; exit 1 }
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
  $acc = Start-P $st 'account' (Join-Path $root 'accountservice\build\debug\accountservice.exe') $av
  $aport = Wait-Port $acc "$st\account.log" 'listening on 127\.0\.0\.1:(\d+)'   # port 0: the service says which it bound
  if ($aport -eq 0) { throw 'the account service did not start' }
  $url = "http://127.0.0.1:$aport"
  $end = (Get-Date).AddSeconds(60)
  do { Start-Sleep -Milliseconds 500; try { Invoke-WebRequest "$url/jwks.json" -OutFile "$st\jwks.json" -UseBasicParsing } catch {} } until ((Test-Path "$st\jwks.json") -or (Get-Date) -gt $end)
  $srv = Start-P $st 'server' (Join-Path $root 'pegasusserver\build\release\pegasusserver.exe') @('--port', '0', '--loopback', '--world', 'tools\fixtures\first.ddd', '--world-id', 'test-world', '--account-keys', "$st\jwks.json", '--allow-guests', '--steps', '9000')
  $port = Wait-Port $srv "$st\server.log" 'Serving on UDP port (\d+)'
  if ($port -eq 0) { throw 'the server did not start' }
  @{ st = $st; url = $url; port = $port }
}
# One driven run. $more: 'paste' | 'type' (the lines written for the script's `more` file) .
function Run-Flow($stk, $drive, $moreName, $how, $mutant) {
  $st = $stk.st
  $log = Join-Path $out "$drive.log"
  Remove-Item (Join-Path $out "$moreName.txt") -ErrorAction SilentlyContinue
  if ($mutant) { $env:PEGASUS_MUTANT = $mutant }
  $env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "sheet-desk-cache-$PID"
  $script = Join-Path $here "drive\$drive.drive"
  if ($Big) {      # 1920x1080: the strip's Sign in button is at another point
    $script = Join-Path $out "$drive-big.drive"
    (Get-Content (Join-Path $here "drive\$drive.drive")) -replace '^click 1200 22$', 'click 1814 27' | Set-Content $script
  }
  $p = Start-Process -NoNewWindow $exe -ArgumentList @('--no-audio', '--join', "127.0.0.1:$($stk.port)", '--world', 'tools\fixtures\first.ddd', '--world-id', 'test-world', '--account-url', $stk.url, '--signin-dir', "$st\dir", '--drive', $script, '--drive-log', $log, '--drive-dir', $out) `
    -WorkingDirectory $pg -RedirectStandardOutput $log -RedirectStandardError "$log.err" -PassThru
  $script:procs += $p
  if ($mutant) { Remove-Item Env:PEGASUS_MUTANT }
  $end = (Get-Date).AddSeconds(100)
  $code = $null; $seen = 0
  while ((Get-Date) -lt $end -and -not $p.HasExited -and -not $code) {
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
try {
  $s = Start-Stack 'main' $false; $s.seen = 0
  $r = Run-Flow $s 'register' 'register-more' 'paste' $null
  Check 'register: ran to its end' $r.ok
  Check 'register: the sheet asked for a code' ($null -ne $r.code)
  Check 'register: a wrong code shows its error under the boxes' ((Lines $r.log "browser: sheet: error: That code didn't match").Count -ge 1)
  Check 'register: the pasted code signed in, the toast shows' ((Lines $r.log 'browser: toast: Signed in as Ada').Count -ge 1)
  Check 'register: no Vulkan validation error' (-not (Select-String -Path "$($r.log).err" -Pattern 'Vulkan error' -Quiet))
  Remove-Item "$($s.st)\dir\refresh.sec" -ErrorAction SilentlyContinue      # signed out; this device has signed in before
  $r = Run-Flow $s 'signin' 'signin-more' 'type' $null
  Check 'signin: ran to its end (typed email, typed code)' $r.ok
  Check 'signin: the toast shows' ((Lines $r.log 'browser: toast: Signed in as Ada').Count -ge 1)
  if ($Mutants) {
    foreach ($mu in 'tab-order-skips', 'paste-one-box') {
      $m = Start-Stack $mu $false; $m.seen = 0
      $r = Run-Flow $m 'register' 'register-more' 'paste' $mu
      Check "register: with $mu the script FAILS" (-not $r.ok)
    }
  }
  $w = Start-Stack 'waiting' $true; $w.seen = 0
  $r = Run-Flow $w 'waiting' 'waiting-more' 'type' $null
  Check 'waiting: ran to its end' $r.ok
  Check 'waiting: the sheet says not ready' ((Lines $r.log 'browser: sheet: not ready').Count -ge 1)
} catch { Write-Host "ERROR: $_"; $fail++ } finally {
  foreach ($q in $script:procs) { if (-not $q.HasExited) { Stop-Process -Id $q.Id -Force } }
}
if ($fail -gt 0) { Write-Host "$fail failed"; exit 1 }
Write-Host 'all ok'
