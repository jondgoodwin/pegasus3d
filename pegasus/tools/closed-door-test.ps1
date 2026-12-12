# Closed-door test (W396): what the shell shows when the account service runs --approved-only, driven by script.
# A: a new address signs in by the sheet (the server admits guests, so the browser is in first); its statement is refused not_ready, so the
#    sheet says "not ready" and the badge never reads private.
# B: a guest at our own (first-party) world that admits no guests: the sheet says the same, with "Sign in".
# C: a guest at a far world (not first-party) that admits no guests: the refusal is the server's, and the sheet does NOT say "not ready".
# S: a shot of each of the three sheets (note, shut door, account view) on a local world: build\run-closed-door\shot-*.bmp
# Usage: closed-door-test.ps1
# Build first: pegasus, pegasusserver (release), accountservice (debug).
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$pg = Split-Path -Parent $here
$root = Split-Path -Parent $pg
$exe = Join-Path $pg "build\release\pegasus.exe"
$srvExe = Join-Path $root "pegasusserver\build\release\pegasusserver.exe"
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$accExe = Join-Path $root "accountservice\build\debug\accountservice.exe"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "door-sheet-cache-$PID"
$env:PEGASUS_CHROME_STORE = Join-Path $env:TEMP "door-sheet-person-$PID.txt"
$out = Join-Path $pg "build\run-closed-door"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
$procs = @()
function Start-P($name, $file, $argv) {
  $p = Start-Process -FilePath $file -ArgumentList $argv -WorkingDirectory $pg -RedirectStandardOutput "$out\$name.log" -RedirectStandardError "$out\$name.err" -PassThru -WindowStyle Hidden
  $script:procs += $p; $p
}
function Has($file, $pattern) { (Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet) }
function Wait-Line($file, $pattern, $secs, $proc = $null) {   # ends on the line, or on $proc exiting (when given); $secs is the ceiling
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) { if (Has $file $pattern) { return $true }; if ($proc -and $proc.HasExited) { return $false }; Start-Sleep -Milliseconds 100 }
  $false
}
# The port a program bound (it was started with port 0), from its ready line "<prefix>N"; 0 if it never printed one
function Bound-Port($p, $file, $prefix) {
  if (-not (Wait-Line $file ([regex]::Escape($prefix) + '\d+') 60 $p)) { return 0 }
  [int](([regex]::Match([string](Get-Content $file -Raw), [regex]::Escape($prefix) + '(\d+)')).Groups[1].Value)
}
function Wait-Exit($p, $secs) { if (-not $p.WaitForExit($secs * 1000)) { Write-Host "TIMEOUT: pid $($p.Id)"; Stop-Process -Id $p.Id -Force } }
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
$world = "worlds\first.ddd"
$notReady = "browser: sheet: not ready"

try {
  Set-Content "$out\first-party.txt" @("test-world")
  $acc = Start-P "account" $accExe @("0", "$out\accounts.db", "--first-party", "$out\first-party.txt", "--approved-only", "--owner", "boss@door.test")
  $aport = Bound-Port $acc "$out\account.log" "listening on 127.0.0.1:"
  if ($aport -eq 0) { throw "the account service did not start" }
  $url = "http://127.0.0.1:$aport"
  $end = (Get-Date).AddSeconds(60)
  do { Start-Sleep -Milliseconds 500; try { Invoke-WebRequest "$url/jwks.json" -OutFile "$out\jwks.json" -UseBasicParsing } catch {} }
  until ((Test-Path "$out\jwks.json") -or (Get-Date) -gt $end)
  # no fixed step count: the servers run until this script stops them (the finally block), so they outlive clients A, B and C
  $srvA = Start-P "serverA" $srvExe @("--port", "0", "--loopback", "--world", $world, "--world-id", "test-world", "--account-keys", "$out\jwks.json", "--allow-guests")
  $srvB = Start-P "serverB" $srvExe @("--port", "0", "--loopback", "--world", $world, "--world-id", "test-world", "--account-keys", "$out\jwks.json")
  $srvC = Start-P "serverC" $srvExe @("--port", "0", "--loopback", "--world", $world, "--world-id", "far-world", "--account-keys", "$out\jwks.json")
  $portA = Bound-Port $srvA "$out\serverA.log" "Serving on UDP port "
  $portB = Bound-Port $srvB "$out\serverB.log" "Serving on UDP port "
  $portC = Bound-Port $srvC "$out\serverC.log" "Serving on UDP port "
  foreach ($n in @("A", "B", "C")) { if ((Get-Variable "port$n").Value -eq 0) { throw "server$n did not start" } }

  # A: a new address, by the sheet
  $env:PEGASUS_SHEET = "120,newbie@door.test"
  $env:PEGASUS_SHEET_CODE_FILE = "$out\code.txt"
  $env:PEGASUS_SHEET_NAME = "Newbie N,adult"
  $a = Start-P "clientA" $exe @("--no-audio", "--join", "127.0.0.1:$portA", "--world", $world, "--steps", "9000", "--stand", "--world-id", "test-world", "--account-url", $url, "--signin-dir", "$out\dirA")
  if (Wait-Line "$out\account.log" "the code for newbie@door.test is \d{6}" 90) {
    $code = (Select-String -Path "$out\account.log" -Pattern "the code for newbie@door.test is (\d{6})").Matches[0].Groups[1].Value
    Set-Content "$out\code.txt" $code
  }
  # the client runs until the sheet has said its word (at most 120 s), then it is stopped: no fixed step count to outrun the code
  $said = Wait-Line "$out\clientA.log" "${notReady}: the account is registered" 120
  if (-not $a.HasExited) { Stop-Process -Id $a.Id -Force }
  Remove-Item Env:PEGASUS_SHEET, Env:PEGASUS_SHEET_CODE_FILE, Env:PEGASUS_SHEET_NAME
  Check "A: the new address signed in by the sheet" (Has "$out\clientA.log" "signin: signed in as")
  Check "A: the service refused its statement (not_ready)" (Has "$out\clientA.log" "would not sign a statement: .*not_ready")
  Check "A: the sheet says it is not ready" (Has "$out\clientA.log" "${notReady}: the account is registered")
  Check "A: the badge never reads private (and its client ran to the sheet's word)" ($said -and -not (Has "$out\clientA.log" "browser: badge: .* private"))
  Check "A: the owner was mailed once for it" ((Select-String -Path "$out\account.log" -Pattern "door mail to boss@door.test: New registration: newbie@door.test").Count -eq 1)

  # B: a guest at our world, which admits no guests
  $b = Start-P "clientB" $exe @("--no-audio", "--join", "127.0.0.1:$portB", "--world", $world, "--steps", "600", "--stand", "--world-id", "test-world", "--account-url", $url, "--signin-dir", "$out\dirB")
  Wait-Exit $b 120
  Check "B: the server turned the guest away" (Has "$out\clientB.log" "REFUSED by the server: guests are not admitted")
  Check "B: the sheet says it is not ready, with Sign in" (Has "$out\clientB.log" "${notReady}: our world turned a guest away")

  # D (W430): a client that gives no statement (not signed in, answers no challenge) meets the challenge of a server that admits no guests:
  # the shut-door sheet comes within 5 s of the challenge, and the client has stopped joining (no stand in a still world).
  $d = Start-P "clientD" $exe @("--no-audio", "--join", "127.0.0.1:$portB", "--world", $world, "--steps", "900", "--stand", "--no-statement", "--world-id", "test-world", "--account-url", $url, "--signin-dir", "$out\dirD")   # no shot here: a refused join ends the run before a frame is shot; the shut sheet's shot is S below
  $dAsk = Wait-Line "$out\clientD.log" "asks for a signed statement" 60
  $dSaid = Wait-Line "$out\clientD.log" "${notReady}: our world turned a guest away" 5   # within 5 s of the challenge
  Wait-Exit $d 120
  Check "D: the client met the challenge with no statement to give" $dAsk
  Check "D: the sheet says the door is shut, with Sign in" $dSaid
  Check "D: the client stopped joining" ((Has "$out\clientD.log" "REFUSED by the server: guests are not admitted") -and -not (Has "$out\clientD.log" "sim: joined as person"))

  # C: a guest at a far world
  $c = Start-P "clientC" $exe @("--no-audio", "--join", "127.0.0.1:$portC", "--world", $world, "--steps", "600", "--stand", "--world-id", "far-world", "--account-url", $url, "--signin-dir", "$out\dirC")
  Wait-Exit $c 120
  Check "C: the far server turned the guest away" (Has "$out\clientC.log" "REFUSED by the server: guests are not admitted")
  Check "C: the sheet does not say it is not ready" (-not (Has "$out\clientC.log" $notReady))

  # S: a shot of each stage
  foreach ($which in @("note", "shut", "account")) {
    $env:PEGASUS_SHEET = "60,"
    $env:PEGASUS_SHEET_SHOW = $which
    $s = Start-P "shot-$which" $exe @("--no-audio", "--world", $world, "--shot", "$out\shot-$which.bmp", "--shot-after", "200", "--account-url", $url, "--signin-dir", "$out\dirS")
    Wait-Exit $s 120
    Check "S: a shot of the $which sheet was taken" ((Test-Path "$out\shot-$which.bmp") -and (Get-Item "$out\shot-$which.bmp").Length -gt 1000)
  }
  Remove-Item Env:PEGASUS_SHEET, Env:PEGASUS_SHEET_SHOW
} catch { Write-Host "ERROR: $_"; $fail++ } finally {
  foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }
  Remove-Item Env:PEGASUS_CHROME_STORE -ErrorAction SilentlyContinue
  Remove-Item $env:PEGASUS_MESH_CACHE -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fail -gt 0) { Write-Host "CLOSED DOOR TEST FAILED ($fail)"; exit 1 }
Write-Host "CLOSED DOOR TEST PASSED"; exit 0
