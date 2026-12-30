# Covers: pegasus/src/sheet.cone, pegasus/src/signin.cone, pegasus/src/strip.cone, pegasus/src/playeractor.cone, accountservice/src/accountservice.cone, accounts/src/*.cone, pegasus/tools/fixtures/first.ddd
# Sign-in sheet test (W320): headless browsers sign in by the sheet's own buttons against a local account service and server.
# S: joins as a guest, signs in by the sheet (the code read from the service's log, typed on the keypad), names the new account;
#    the badge then reads private with the alias and the server logs the rejoin as signed in.
# P: with the sheet up, a scripted press on the world does nothing (a run without the sheet shows the same press reaching Sim).
# Usage: sheet-test.ps1 [-Mutant badge-ignores-statement|sheet-lets-world-in]   (with a mutant the test must FAIL)
# Build first: pegasus, pegasusserver (release), accountservice (debug).
param([string]$Mutant = "")
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$pg = Split-Path -Parent $here
$root = Split-Path -Parent $pg
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $pg "build\release\pegasus.exe"
$srvExe = Join-Path $root "pegasusserver\build\release\pegasusserver.exe"
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$accExe = Join-Path $root "accountservice\build\debug\accountservice.exe"
$env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "sheet-test-cache-$PID"
$env:PEGASUS_CHROME_STORE = Join-Path $env:TEMP "sheet-test-person-$PID.txt"
$out = Join-Path $pg "build\run-sheet$Mutant"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
$procs = @()
function Start-P($name, $file, $argv) {
  $p = Start-Process -FilePath $file -ArgumentList $argv -WorkingDirectory $pg -RedirectStandardOutput "$out\$name.log" -RedirectStandardError "$out\$name.err" -PassThru -WindowStyle Hidden
  $null = $p.Handle   # so its exit code can be read once it has gone
  $script:procs += $p; $p
}
function Has($file, $pattern) { (Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet) }
function Wait-Line($file, $pattern, $secs, $proc = $null) {   # ends on the line, or on $proc exiting (when given); $secs is the ceiling
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) {
    if (Has $file $pattern) { return $true }
    if ($proc -and $proc.HasExited) { return $false }
    Start-Sleep -Milliseconds 100
  }
  $false
}
# The port a program bound (it was started with port 0), from its ready line "<prefix>N"; 0 if it never printed one
function Bound-Port($p, $file, $prefix) {
  if (-not (Wait-Line $file ([regex]::Escape($prefix) + '\d+') 60 $p)) { return 0 }
  [int](([regex]::Match("$(Get-Content $file -Raw)", [regex]::Escape($prefix) + '(\d+)')).Groups[1].Value)
}
function Wait-Exit($p, $secs) { if (-not $p.WaitForExit($secs * 1000)) { Write-Host "TIMEOUT: pid $($p.Id)"; Stop-Process -Id $p.Id -Force } }
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }

try {
  Set-Content "$out\first-party.txt" @("test-world")
  $acc = Start-P "account" $accExe @("0", "$out\accounts.db", "--first-party", "$out\first-party.txt")   # port 0: the service says which it bound
  $aport = Bound-Port $acc "$out\account.log" "listening on 127.0.0.1:"
  if ($aport -eq 0) { throw "the account service did not start" }
  $url = "http://127.0.0.1:$aport"
  $end = (Get-Date).AddSeconds(60)
  do { Start-Sleep -Milliseconds 500; try { Invoke-WebRequest "$url/jwks.json" -OutFile "$out\jwks.json" -UseBasicParsing } catch {} }
  until ((Test-Path "$out\jwks.json") -or (Get-Date) -gt $end)
  $world = "tools\fixtures\first.ddd"
  $srv = Start-P "server" $srvExe @("--port", "0", "--loopback", "--world", $world, "--world-id", "test-world", "--account-keys", "$out\jwks.json", "--allow-guests", "--steps", "9000")
  $port = Bound-Port $srv "$out\server.log" "Serving on UDP port "
  if ($port -eq 0) { throw "the server did not start" }

  if ($Mutant -ne "") { $env:PEGASUS_MUTANT = $Mutant }
  $env:PEGASUS_SHEET = "120,ada@example.org"
  $env:PEGASUS_SHEET_CODE_FILE = "$out\code.txt"
  $env:PEGASUS_SHEET_NAME = "Ada L,adult"
  $s = Start-P "clientS" $exe @("--no-audio", "--join", "127.0.0.1:$port", "--world", $world, "--steps", "1500", "--stand", "--world-id", "test-world", "--account-url", $url, "--signin-dir", "$out\dirS")
  if (Wait-Line "$out\account.log" "the code for ada@example.org is \d{6}" 40) {
    $code = (Select-String -Path "$out\account.log" -Pattern "the code for ada@example.org is (\d{6})").Matches[0].Groups[1].Value
    Set-Content "$out\code.txt" $code
  }
  Wait-Exit $s 120
  Remove-Item Env:PEGASUS_SHEET, Env:PEGASUS_SHEET_CODE_FILE, Env:PEGASUS_SHEET_NAME

  Check "the sheet asked the service for a code" (Has "$out\account.log" "the code for ada@example.org is")
  Check "the browser signed in by the sheet" (Has "$out\clientS.log" "signin: signed in as")
  Check "the badge read guest or stayed so at first, then private with the alias" (Has "$out\clientS.log" "browser: badge: Ada L private")
  Check "the server logs the join as signed in" (Has "$out\server.log" "joined.*signed in as \S+")
  Check "with the alias the sheet gave" (Has "$out\server.log" "joined: Ada L, adult")

  # L: the holder now has a profile code. The sheet asks for it: the right one rejoins as private, a wrong one shows the tries left
  $set = Start-P "setlock" $exe @("--no-audio", "--set-lock", "4321", "--account-url", $url, "--signin-dir", "$out\dirS")
  Wait-Exit $set 30
  foreach ($case in @(@("clientL", "4321"), @("clientW", "1111"))) {
    $env:PEGASUS_SHEET_LOCK = $case[1]
    $p = Start-P $case[0] $exe @("--no-audio", "--join", "127.0.0.1:$port", "--world", $world, "--steps", "900", "--stand", "--world-id", "test-world", "--account-url", $url, "--signin-dir", "$out\dirS")
    Wait-Exit $p 120
  }
  Remove-Item Env:PEGASUS_SHEET_LOCK
  Check "the sheet asked for the profile code" (Has "$out\clientL.log" "browser: sheet: .*profile code is needed")
  Check "with the right code the badge reads private" (Has "$out\clientL.log" "browser: badge: Ada L private")
  Check "a wrong code shows the tries left" (Has "$out\clientW.log" "browser: sheet: the profile code is wrong; \d (try|tries) left")

  # P: the same press, without the sheet and with it up
  $press = @("--no-audio", "--world", $world, "--steps", "400", "--press", "240,0,0", "--signin-dir", "$out\dirP", "--account-url", $url)
  $env:PEGASUS_XR_LOG = "$out\press-free.txt"
  $p0 = Start-P "clientP0" $exe $press
  Wait-Exit $p0 120
  $env:PEGASUS_XR_LOG = "$out\press-sheet.txt"
  $env:PEGASUS_SHEET = "60,"
  $p1 = Start-P "clientP1" $exe $press
  Wait-Exit $p1 120
  Remove-Item Env:PEGASUS_SHEET, Env:PEGASUS_XR_LOG
  Check "the press reaches the world with no sheet" (Has "$out\press-free.txt" "press from")
  # "nothing happened" counts only if the client was there for it: it ran past the press (step 240) to its end. A headless run has no line
  # for the sheet being up; a sheet that never came up lets the press in, as P0 shows, and fails here
  $ran = [regex]::Match("$(Get-Content "$out\clientP1.log" -Raw -ErrorAction SilentlyContinue)", '(?m)^sim: (\d+) steps,').Groups[1].Value
  $there = ($ran -ne "") -and ([int]$ran -gt 240) -and (Has "$out\clientP1.log" '^pegasus: ok') -and ($p1.ExitCode -eq 0)
  Check "with the sheet up, the press does nothing (the client ran $ran steps, exit $($p1.ExitCode))" ($there -and -not (Has "$out\press-sheet.txt" "press from"))
} catch { Write-Host "ERROR: $_"; $fail++ } finally {
  foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }
  Remove-Item Env:PEGASUS_MUTANT, Env:PEGASUS_CHROME_STORE -ErrorAction SilentlyContinue
  Remove-Item $env:PEGASUS_MESH_CACHE -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fail -gt 0) { Write-Host "SHEET TEST FAILED ($fail)"; exit 1 }
Write-Host "SHEET TEST PASSED"; exit 0
