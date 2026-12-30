# Covers: pegasus/src/playeractor.cone, pegasus/src/signin.cone, pegasus/src/pegasus.cone, pegasuscore/src/simactor.cone, pegasuscore/src/netplay.cone
# Covers: accountservice/src/accountservice.cone, accounts/src/*.cone, pegasus/tools/fixtures/portal*.ddd, pegasus/tools/worldserve.py, pegasus/tools/selfsigned.ps1
# Closed-door test (W396): what the shell shows when the account service runs --approved-only, driven by script.
# A: a new address signs in by the sheet (the server admits guests, so the browser is in first); its statement is refused not_ready, so the
#    sheet says "not ready" and the badge never reads private.
# B: a guest at our own (first-party) world that admits no guests: the sheet says the same, with "Sign in".
# C: a guest at a far world (not first-party) that admits no guests: the refusal is the server's, and the sheet does NOT say "not ready".
# S: a shot of each of the two sheets (note, shut door) on a local world: build\run-closed-door\shot-*.bmp
# W435, a signed-in person who crosses into a served world is signed in there (worlds served over https on loopback; 'o' worlds are first-party, 'x' are not):
# E: starts in a static world (a kept sign-in), crosses into a closed-door served world: admitted, the server verified a statement naming the portal's world id.
# F: starts in one served world, crosses into another server's closed-door world: admitted the same way.
# G: crosses into a served world that is not first-party: no statement is sent, the server turns the guest away, and the toast says why (the person stays).
# H: starts signed out, crosses into a closed-door world: the sheet's line is said and the person stays in the static world.
# Usage: closed-door-test.ps1 [-Mutant audience-from-server|crossing-no-signer|first-world-exempt]   (the first two must make E and F fail, the third I)
# I (W437): starts directly in a served world that is not first-party, signed in: no statement, the log line, a guest.
param([string]$Mutant = "")
# Build first: pegasus, pegasusserver (release), accountservice (debug).
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$pg = Split-Path -Parent $here
$root = Split-Path -Parent $pg
. (Join-Path $here 'testenv.ps1')   # W408/W490: the test window stays off the screen, and the test's own person file, never the person's
$exe = Join-Path $pg "build\release\pegasus.exe"
$srvExe = Join-Path $root "pegasusserver\build\release\pegasusserver.exe"
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$accExe = Join-Path $root "accountservice\build\debug\accountservice.exe"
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
  [int](([regex]::Match("$(Get-Content $file -Raw)", [regex]::Escape($prefix) + '(\d+)')).Groups[1].Value)
}
function Wait-Exit($p, $secs) { if (-not $p.WaitForExit($secs * 1000)) { Write-Host "TIMEOUT: pid $($p.Id)"; Stop-Process -Id $p.Id -Force } }
$fail = 0
function Check($what, $ok) { if ($ok) { Write-Host "ok   $what" } else { Write-Host "FAIL $what"; $script:fail++ } }
$world = "tools\fixtures\first.ddd"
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
  # Servers started together with no key yet each make their own (a fault of pegasusserver), as on a fresh computer: so this
  # test's servers have a key folder of their own, made by one server alone before any of them
  $keys = "$out\serverkey"
  $maker = Start-P "serverKey" $srvExe @("--port", "0", "--loopback", "--dev-names", "--steps", "1", "--world-dir", "tools\fixtures", "--world-url", "https://localhost/first.ddd", "--key-dir", $keys)
  Wait-Exit $maker 60
  if (-not (Has "$out\serverKey.log" "the server's key")) { throw "no server key was made" }
  # no fixed step count: the servers run until this script stops them (the finally block), so they outlive clients A, B and C
  $srvA = Start-P "serverA" $srvExe @("--port", "0", "--loopback", "--world", $world, "--world-id", "test-world", "--account-keys", "$out\jwks.json", "--allow-guests", "--key-dir", $keys)
  $srvB = Start-P "serverB" $srvExe @("--port", "0", "--loopback", "--world", $world, "--world-id", "test-world", "--account-keys", "$out\jwks.json", "--key-dir", $keys)
  $srvC = Start-P "serverC" $srvExe @("--port", "0", "--loopback", "--world", $world, "--world-id", "far-world", "--account-keys", "$out\jwks.json", "--key-dir", $keys)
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

  # ---- W435: crossings. Worlds are served over https on loopback; the account service names "$base/o" as first-party
  $env:PATH = "$env:PATH;C:\Program Files\Git\usr\bin"      # openssl, for the self-signed certificate
  $certs = Join-Path $out "certs"
  $null = & (Join-Path $here "selfsigned.ps1") $certs
  $env:PEGASUS_TEST_TRUST_CA = Join-Path $certs "cert.pem"
  $wdir = Join-Path $out "w"
  New-Item -ItemType Directory -Force $wdir | Out-Null
  function Free-Udp { $u = New-Object System.Net.Sockets.UdpClient 0; $p = $u.Client.LocalEndPoint.Port; $u.Close(); $p }
  $udpB = Free-Udp; $udpC = Free-Udp; $udpX = Free-Udp
  $a0 = Get-Content (Join-Path $pg "tools\fixtures\portala.ddd") -Raw
  $b0 = Get-Content (Join-Path $pg "tools\fixtures\portalb.ddd") -Raw
  function Make-Far($name, $udp, $backTo) {   # a served world: its rendering file names its server
    $b = $b0 -replace '(?m)^world portalb\b', "world $name" -replace 'to: portala\b', "to: $backTo"
    $b = $b -replace "(?m)^(world $name[^\r\n]*)", "`$1`n  worldState(server: `"127.0.0.1:$udp`");"
    Set-Content -Path (Join-Path $wdir "$name.ddd") -Value $b -NoNewline
    Set-Content -Path (Join-Path $wdir "$name.state.ddd") -Value "// state`nfield held: part = None, mutable: true;`neach p in pillars.parts {`n  on(clicked(p), set(held, p));`n}`n"
  }
  function Make-Door($name, $to) {            # a static world whose door leads to $to
    $a = $a0 -replace 'to: portalb\b', "to: $to" -replace '(?m)^world portala\b', "world $name"
    Set-Content -Path (Join-Path $wdir "$name.ddd") -Value $a -NoNewline
  }
  Make-Door "osa" "osb"; Make-Door "osx" "xsx"; Make-Far "osb" $udpB "osa"; Make-Far "xsx" $udpX "osa"
  # osc: a served world with a door (the walk of --cross-at reaches it) leading to osb, another server's world
  Make-Door "osc" "osb"
  $oscPath = Join-Path $wdir "osc.ddd"; $oscText = (Get-Content $oscPath -Raw).TrimEnd()   # (the world is a block: the pointer goes in before its closing brace)
  Set-Content -Path $oscPath -Value ($oscText.Substring(0, $oscText.Length - 1) + "  worldState(server: `"127.0.0.1:$udpC`");`n}`n") -NoNewline
  Copy-Item (Join-Path $wdir "osb.state.ddd") (Join-Path $wdir "osc.state.ddd")
  $fs = Start-P "files" "python" @("-u", (Join-Path $here "worldserve.py"), $wdir, "--port", "0", "--tls", (Join-Path $certs "cert.pem"), (Join-Path $certs "key.pem"))
  $fport = 0
  for ($i = 0; $i -lt 600 -and $fport -eq 0 -and -not $fs.HasExited; $i++) { Start-Sleep -Milliseconds 100; if ((Test-Path "$out\files.log") -and ((Get-Content "$out\files.log" -Raw) -match 'on (\d+)')) { $fport = [int]$Matches[1] } }
  if ($fport -eq 0) { throw "the file server did not start" }
  $base = "https://127.0.0.1:$fport"
  Set-Content "$out\first-party2.txt" @("$base/o")
  $acc2 = Start-P "account2" $accExe @("0", "$out\accounts2.db", "--first-party", "$out\first-party2.txt")
  $aport2 = Bound-Port $acc2 "$out\account2.log" "listening on 127.0.0.1:"
  if ($aport2 -eq 0) { throw "the second account service did not start" }
  $url2 = "http://127.0.0.1:$aport2"
  $end = (Get-Date).AddSeconds(60)
  do { Start-Sleep -Milliseconds 500; try { Invoke-WebRequest "$url2/jwks.json" -OutFile "$out\jwks2.json" -UseBasicParsing } catch {} }
  until ((Test-Path "$out\jwks2.json") -or (Get-Date) -gt $end)
  # closed-door servers: they take statements only, and their world id is the address the portal leads to
  $srvArgs = @("--port", "0", "--loopback", "--world-dir", $wdir, "--account-keys", "$out\jwks2.json", "--dev-names")
  $sB = Start-P "serverE" $srvExe (@("--port", "$udpB", "--loopback", "--world-dir", $wdir, "--world-url", "$base/osb.ddd", "--world-id", "$base/osb.ddd", "--account-keys", "$out\jwks2.json", "--dev-names", "--key-dir", $keys))
  $sC = Start-P "serverF" $srvExe (@("--port", "$udpC", "--loopback", "--world-dir", $wdir, "--world-url", "$base/osc.ddd", "--world-id", "$base/osc.ddd", "--account-keys", "$out\jwks2.json", "--dev-names", "--key-dir", $keys))
  $sX = Start-P "serverG" $srvExe (@("--port", "$udpX", "--loopback", "--world-dir", $wdir, "--world-url", "$base/xsx.ddd", "--world-id", "$base/xsx.ddd", "--account-keys", "$out\jwks2.json", "--dev-names", "--key-dir", $keys))
  foreach ($n in @(@("serverE", $udpB), @("serverF", $udpC), @("serverG", $udpX))) { if (-not (Wait-Line "$out\$($n[0]).log" "Serving on UDP port $($n[1])" 60)) { throw "$($n[0]) did not start" } }
  # a kept sign-in, as Jon had: the sheet signs a new address in, and the refresh token stays in dirX
  $env:PEGASUS_SHEET = "120,jon@door.test"
  $env:PEGASUS_SHEET_CODE_FILE = "$out\code2.txt"
  $env:PEGASUS_SHEET_NAME = "Jon J,adult"
  $k = Start-P "signinX" $exe @("--no-audio", "--world", $world, "--steps", "9000", "--account-url", $url2, "--signin-dir", "$out\dirX")
  if (Wait-Line "$out\account2.log" "the code for jon@door.test is \d{6}" 90) {
    Set-Content "$out\code2.txt" (Select-String -Path "$out\account2.log" -Pattern "the code for jon@door.test is (\d{6})").Matches[0].Groups[1].Value
  }
  $kept = Wait-Line "$out\signinX.log" "signin: signed in as" 120
  if (-not $k.HasExited) { Stop-Process -Id $k.Id -Force }
  Remove-Item Env:PEGASUS_SHEET, Env:PEGASUS_SHEET_CODE_FILE, Env:PEGASUS_SHEET_NAME
  Check "E0: a kept sign-in was made" $kept
  if ($Mutant) { $env:PEGASUS_MUTANT = $Mutant }
  $cross = @("--no-audio", "--steps", "1500", "--no-proximity", "--cross-at", "60", "--account-url", $url2)
  # E: static start, signed in, through the door
  $e = Start-P "clientE" $exe (@("--world", "$base/osa.ddd") + $cross + @("--signin-dir", "$out\dirX"))
  Wait-Exit $e 120
  Check "E: the person crossed from the static world into the closed-door world" ((Has "$out\clientE.log" "the person inhabits zone 1") -and (Has "$out\clientE.log" "admitted a person in zone 1"))
  Check "E: the statement named the portal's world id" (Has "$out\clientE.log" ("signin: the statement names the world " + [regex]::Escape("$base/osb.ddd") + "\s*$"))
  Check "E: the server verified the statement (a signed-in person, not a guest)" ((Wait-Line "$out\serverE.log" "signed in as \S+ \([^,)]+\)" 20) -and -not (Has "$out\clientE.log" "REFUSED by"))
  # F: from one served world into another server's
  $f = Start-P "clientF" $exe (@("--join", "127.0.0.1:$udpC", "--world", "$base/osc.ddd", "--world-id", "$base/osc.ddd") + $cross + @("--signin-dir", "$out\dirX"))
  Wait-Exit $f 120
  Check "F: the person crossed from one server into another's" ((Has "$out\clientF.log" "the person inhabits zone 1") -and -not (Has "$out\clientF.log" "REFUSED by"))
  Check "F: the statement named the second world's id" (Has "$out\clientF.log" ("signin: the statement names the world " + [regex]::Escape("$base/osb.ddd") + "\s*$"))
  if (-not $Mutant) {
    # G: a served world that is not first-party gets no statement, and the refusal is shown
    $g = Start-P "clientG" $exe (@("--world", "$base/osx.ddd") + $cross + @("--signin-dir", "$out\dirX"))
    Wait-Exit $g 120
    Check "G: no statement was sent to the world that is not first-party" ((Has "$out\clientG.log" "is not a first-party world: no statement is sent") -and -not (Has "$out\clientG.log" "answering the server as the signed-in person"))
    Check "G: the server turned the guest away" (Has "$out\clientG.log" "REFUSED by the server: guests are not admitted")
    Check "G: the person is told why (toast), and stays in the static world" ((Has "$out\clientG.log" "browser: toast: This world is only open to people with an account. Sign in to go in.") -and -not (Has "$out\clientG.log" "the person inhabits zone 1"))
    # H: signed out, through the door of a first-party world that admits no guests
    $h = Start-P "clientH" $exe (@("--world", "$base/osa.ddd") + $cross + @("--signin-dir", "$out\dirH"))
    Wait-Exit $h 120
    Check "H: the sheet says the door is shut, with Sign in" (Has "$out\clientH.log" "${notReady}: our world turned a guest away")
    Check "H: the person is still in the static world" ((Has "$out\clientH.log" "the crossing is cancelled; the person is in zone 0 again") -and -not (Has "$out\clientH.log" "the person inhabits zone 1"))
  }
  # I (W437): the person starts directly in a served world that is not first-party, signed in: no statement is sent, the line shows, and the person is a guest
  $i1 = Start-P "clientI" $exe (@("--join", "127.0.0.1:$udpX", "--world", "$base/xsx.ddd", "--world-id", "$base/xsx.ddd", "--no-audio", "--steps", "600", "--no-proximity", "--account-url", $url2, "--signin-dir", "$out\dirX"))
  Wait-Exit $i1 120
  Check "I: the first world is checked too: no statement was sent to a world that is not first-party" ((Has "$out\clientI.log" "is not a first-party world: no statement is sent") -and -not (Has "$out\clientI.log" "answering the server as the signed-in person"))
  Check "I: the person is a guest (the closed-door server turned the guest away)" ((Has "$out\clientI.log" "REFUSED by the server: guests are not admitted") -and -not (Has "$out\clientI.log" "sim: joined as person"))
  if ($Mutant) { Remove-Item Env:PEGASUS_MUTANT }

  # S: a shot of each stage, against a shot of the same world with no sheet: the card stands over the middle of the picture,
  # and the two stages say different things
  $p0 = Start-P "shot-plain" $exe @("--no-audio", "--world", $world, "--shot", "$out\shot-plain.bmp", "--shot-after", "200", "--account-url", $url, "--signin-dir", "$out\dirS")
  Wait-Exit $p0 120
  # measured: a sheet differs from the world alone over 0.97 and 0.98 of the middle (asked: over 0.5), note from shut over 0.39 (asked: over 0.1)
  # the share of the middle of picture a (the middle half each way) that differs from picture b; -1 if either is missing
  Set-Content "$out\differ.py" @'
import sys
from PIL import Image, ImageChops
a, b = [Image.open(p).convert('RGB') for p in sys.argv[1:3]]
w, h = a.size
box = (w // 4, h // 4, w * 3 // 4, h * 3 // 4)
d = ImageChops.difference(a.crop(box), b.resize(a.size).crop(box)).convert('L').point(lambda v: 255 if v > 16 else 0)
print(round(sum(1 for v in d.tobytes() if v) / (d.size[0] * d.size[1]), 4))
'@
  function Differs($a, $b) { if ((Test-Path "$out\$a") -and (Test-Path "$out\$b")) { [double](& python "$out\differ.py" "$out\$a" "$out\$b") } else { -1.0 } }
  foreach ($which in @("note", "shut")) {
    $env:PEGASUS_SHEET = "60,"
    $env:PEGASUS_SHEET_SHOW = $which
    $s = Start-P "shot-$which" $exe @("--no-audio", "--world", $world, "--shot", "$out\shot-$which.bmp", "--shot-after", "200", "--account-url", $url, "--signin-dir", "$out\dirS")
    Wait-Exit $s 120
    $share = Differs "shot-$which.bmp" "shot-plain.bmp"
    Check "S: the $which sheet shows in its shot (share of the middle that differs from the world alone: $share)" ($share -gt 0.5)
  }
  $share = Differs "shot-note.bmp" "shot-shut.bmp"
  Check "S: the note sheet and the shut-door sheet are different sheets (share that differs: $share)" ($share -gt 0.1)
  Remove-Item Env:PEGASUS_SHEET, Env:PEGASUS_SHEET_SHOW
} catch { Write-Host "ERROR: $_"; $fail++ } finally {
  foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }
  Remove-Item Env:PEGASUS_CHROME_STORE -ErrorAction SilentlyContinue
  Remove-Item $env:PEGASUS_MESH_CACHE -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fail -gt 0) { Write-Host "CLOSED DOOR TEST FAILED ($fail)"; exit 1 }
Write-Host "CLOSED DOOR TEST PASSED"; exit 0
