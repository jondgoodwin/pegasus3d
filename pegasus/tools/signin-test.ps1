# Covers: pegasus/src/signin.cone, pegasuscore/src/netplay.cone, pegasuscore/src/simactor.cone, pegasusserver/src/pegasusserver.cone, accountservice/src/accountservice.cone, accounts/src/*.cone, pegasus/tools/fixtures/first.ddd
# Sign-in test (W274): the account service, a server that trusts its keys, and headless browsers on loopback.
# Cases: A signed in (admitted, named), B guest (refused, W324), C a statement for another world (refused), D no statement (refused after
# its wait), E the holder's child profile (W305: admitted under the child's alias, young).
# W324: the holder sets a profile code (A then needs --lock; N, without it, sends no statement); F, an invited friend, opens an
# invitation once on a second browser and joins as invited; a profile moves to another account; a server with --allow-guests takes G.
# W306: also the token's protected store, a refresh.txt moved into it, and a second sign-in from the store alone.
# Usage: signin-test.ps1 [-Mutant admit-unverified|allow-guests]   (with a mutant the test must FAIL: D gets in; or the main server is
# given --allow-guests and B gets in). Build first: pegasus, pegasusserver (release), accountservice (debug).
param([string]$Mutant = "")
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$pg = Split-Path -Parent $here
$root = Split-Path -Parent $pg
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) 'testenv.ps1')   # W408: the test window stays off the screen
$exe = Join-Path $pg "build\release\pegasus.exe"
$srvExe = Join-Path $root "pegasusserver\build\release\pegasusserver.exe"
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$accExe = Join-Path $root "accountservice\build\debug\accountservice.exe"
$env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "signin-test-cache-$PID"
$out = Join-Path $pg "build\run-signin$Mutant"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
$procs = @()
function Start-P($name, $file, $argv) {
  $p = Start-Process -FilePath $file -ArgumentList $argv -WorkingDirectory $pg -RedirectStandardOutput "$out\$name.log" -RedirectStandardError "$out\$name.err" -PassThru -WindowStyle Hidden
  $script:procs += $p; $p
}
function Wait-Line($file, $pattern, $secs, $proc = $null) {   # ends on the line, or on $proc exiting (when given); $secs is the ceiling
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) {
    if ((Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet)) { return $true }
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
function Has($file, $pattern) { (Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet) }
# What secretstore keeps as refresh.sec, read by .NET's own DPAPI with the same entropy (W306)
Add-Type -AssemblyName $(if ($PSVersionTable.PSVersion.Major -ge 6) { "System.Security.Cryptography.ProtectedData" } else { "System.Security" })
function Read-Token($dir) {
  $e = [Text.Encoding]::ASCII.GetBytes("pegasus3d secretstore: refresh")
  [Text.Encoding]::ASCII.GetString([Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes("$dir\refresh.sec"), $e, 'CurrentUser'))
}
function Holds($file, $text) { [Text.Encoding]::GetEncoding(28591).GetString([IO.File]::ReadAllBytes($file)).Contains($text) }

try {
  Set-Content "$out\first-party.txt" @("# our own worlds", "https://jondgoodwin.com/", "test-world", "other-world")
  $acc = Start-P "account" $accExe @("0", "$out\accounts.db", "--first-party", "$out\first-party.txt")
  $aport = Bound-Port $acc "$out\account.log" "listening on 127.0.0.1:"
  if ($aport -eq 0) { Write-Host "the account service did not start"; exit 1 }
  $url = "http://127.0.0.1:$aport"
  # sign in by an emailed code: the service prints the code on its console (the stand-in for mail); this script types it on the browser's stdin
  function Sign-In($email, $dir, $name, $log) {
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $exe; $psi.WorkingDirectory = $pg; $psi.UseShellExecute = $false
  $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
  $psi.Arguments = "--no-audio --signin $email --account-url $url --signin-dir `"$dir`""
  # .NET writes the console input encoding's preamble on a redirected stdin; where that is UTF-8 with a BOM (as on Jon's
  # laptop, 6 Dec), the code arrived as BOM + digits and was refused. Type with no preamble.
  $inEnc = [Console]::InputEncoding; [Console]::InputEncoding = New-Object System.Text.UTF8Encoding $false
  $si = [System.Diagnostics.Process]::Start($psi)
  [Console]::InputEncoding = $inEnc
  $siOut = $si.StandardOutput.ReadToEndAsync()
  if (-not (Wait-Line "$out\account.log" "the code for $email is \d{6}\s*$" 60)) { throw "no code printed" }
  $code = (Select-String -Path "$out\account.log" -Pattern "the code for $email is (\d{6})").Matches[0].Groups[1].Value
  Write-Host "code typed: [$code]"
  # a new account: the code, then the holder's alias and age band
  $cb = [System.Text.Encoding]::ASCII.GetBytes("$code`n$name`nadult`n"); $si.StandardInput.BaseStream.Write($cb, 0, $cb.Length); $si.StandardInput.BaseStream.Flush(); $si.StandardInput.Close()
  Wait-Exit $si 30
  Set-Content "$out\$log.log" $siOut.Result
  Check "$name's sign-in ended with the token kept" ($si.ExitCode -eq 0 -and (Has "$out\$log.log" "signed in as"))
  }
  # one account command of the browser, waited for; its log is $log.log
  function Run-Account($log, $dir, $argv) {
    $p = Start-P $log $exe (@("--no-audio", "--account-url", $url, "--signin-dir", "$out\$dir") + $argv)
    Wait-Exit $p 30
  }
  function Token-In($log, $what) { $m = Select-String -Path "$out\$log.log" -Pattern "signin: ${what}: (\S+)"; if ($m) { $m.Matches[0].Groups[1].Value } else { "none" } }
  Sign-In "ada@example.org" "$out\dirA" "Ada L" "signin"
  # the holder adds a child's profile (this spends the token and keeps the next, so the store is read after it)
  $add = Start-P "addprofile" $exe @("--no-audio", "--add-profile", "Konner", "--age-band", "under13", "--account-url", $url, "--signin-dir", "$out\dirA")
  Wait-Exit $add 30
  Check "the child's profile was added" (Has "$out\addprofile.log" "added the profile Konner")
  Run-Account "addpip" "dirA" @("--add-profile", "Pip", "--age-band", "13to17")
  # W324: the holder's lock, then an invitation and a transfer
  Run-Account "setlock" "dirA" @("--set-lock", "4321")
  Check "the holder's code is set" (Has "$out\setlock.log" "the profile code is set")
  Run-Account "nolock" "dirA" @("--invite", "2", "--age-band", "under13")
  Check "an invitation without the code is refused" ((Has "$out\nolock.log" "signin: refused") -and -not (Has "$out\nolock.log" "signin: invitation:"))
  Run-Account "invite" "dirA" @("--invite", "2", "--age-band", "13to17", "--lock", "4321")
  $inv = Token-In "invite" "invitation"
  Check "an invitation was made" ($inv -ne "none")
  Run-Account "accept" "dirF" @("--accept-invite", $inv, "--alias", "Mo")
  Check "the friend's browser opened it" (Has "$out\accept.log" "signed in as the invited profile Mo")
  Run-Account "again" "dirG" @("--accept-invite", $inv, "--alias", "Nim")
  Check "a second open is refused" ((Has "$out\again.log" "already used") -and -not (Test-Path "$out\dirG\refresh.sec"))
  Run-Account "scoped" "dirF" @("--invite", "1", "--age-band", "adult")
  Check "the friend's sign-in reaches no holder route" (Has "$out\scoped.log" "of one profile only")
  Sign-In "bob@example.org" "$out\dirH" "Bob" "signinbob"
  # W421: one step: --name and --birth ride with the code request; the browser asks for nothing more (only the code is typed)
  $psi1 = New-Object System.Diagnostics.ProcessStartInfo
  $psi1.FileName = $exe; $psi1.WorkingDirectory = $pg; $psi1.UseShellExecute = $false
  $psi1.RedirectStandardInput = $true; $psi1.RedirectStandardOutput = $true; $psi1.RedirectStandardError = $true
  $psi1.Arguments = "--no-audio --signin zed@example.org --name Zed --birth 1990-05-05 --account-url $url --signin-dir `"$out\dirZ`""
  $inEnc1 = [Console]::InputEncoding; [Console]::InputEncoding = New-Object System.Text.UTF8Encoding $false
  $si1 = [System.Diagnostics.Process]::Start($psi1)
  [Console]::InputEncoding = $inEnc1
  $si1Out = $si1.StandardOutput.ReadToEndAsync()
  if (-not (Wait-Line "$out\account.log" "the code for zed@example.org is \d{6}\s*$" 60)) { throw "no code printed for zed" }
  $zcode = (Select-String -Path "$out\account.log" -Pattern "the code for zed@example.org is (\d{6})").Matches[0].Groups[1].Value
  $zb = [System.Text.Encoding]::ASCII.GetBytes("$zcode`n"); $si1.StandardInput.BaseStream.Write($zb, 0, $zb.Length); $si1.StandardInput.BaseStream.Flush(); $si1.StandardInput.Close()
  Wait-Exit $si1 30
  Set-Content "$out\signinzed.log" $si1Out.Result
  Check "W421: --signin --name --birth signs in as the name given, asking nothing more" ($si1.ExitCode -eq 0 -and (Has "$out\signinzed.log" "signed in as Zed") -and -not (Has "$out\signinzed.log" "age band"))
  Run-Account "boblock" "dirH" @("--set-lock", "9999")
  Run-Account "transfer" "dirA" @("--transfer", "Pip", "--lock", "4321")
  Run-Account "accepttransfer" "dirH" @("--accept-transfer", (Token-In "transfer" "transfer"), "--lock", "9999")
  Check "the profile moved to the other account" (Has "$out\accepttransfer.log" "this account now has the profile Pip")
  $token = Read-Token "$out\dirA"
  Check "the token is kept as refresh.sec, and no refresh.txt" ($token.Length -gt 20 -and -not (Test-Path "$out\dirA\refresh.txt"))
  Check "refresh.sec does not hold the token's bytes" (-not (Holds "$out\dirA\refresh.sec" $token))
  Invoke-WebRequest "$url/jwks.json" -OutFile "$out\jwks.json" -UseBasicParsing
  # First, a login from before the store (W306): a plain refresh.txt and no refresh.sec. One client against a server of its own signs
  # in by it, and moves it into the store. A, below, then signs in from refresh.sec alone. (This cannot come after C: C spends a used
  # token, and the service then ends every sign-in of the account.)
  [IO.File]::WriteAllText("$out\dirA\refresh.txt", $token)
  Remove-Item "$out\dirA\refresh.sec"
  $srv0 = Start-P "server0" $srvExe @("--port", "0", "--loopback", "--world", "tools\fixtures\first.ddd", "--world-id", "test-world", "--account-keys", "$out\jwks.json", "--steps", "900")
  $port0 = Bound-Port $srv0 "$out\server0.log" "Serving on UDP port "
  if ($port0 -eq 0) { Write-Host "first server did not start"; exit 1 }
  $m = Start-P "clientM" $exe @("--no-audio", "--join", "127.0.0.1:$port0", "--world", "tools\fixtures\first.ddd", "--steps", "200", "--stand", "--world-id", "test-world", "--account-url", $url, "--signin-dir", "$out\dirA", "--lock", "4321")
  Wait-Exit $m 120
  Wait-Exit $srv0 120
  Check "a refresh.txt signs in by refresh" ((Has "$out\clientM.log" "answering the server as the signed-in person") -and (Has "$out\server0.log" "joined.*signed in as \S+ \([^,]+\)\s*$"))
  Check "it was moved into refresh.sec and deleted" (-not (Test-Path "$out\dirA\refresh.txt") -and (Test-Path "$out\dirA\refresh.sec"))
  $next = Read-Token "$out\dirA"
  Check "the store holds the rotated token" ($next.Length -gt 20 -and $next -ne $token)
  if ($Mutant -ne "") { $env:PEGASUS_MUTANT = $Mutant }
  $world = "tools\fixtures\first.ddd"
  $srv = Start-P "server" $srvExe @("--port", "0", "--loopback", "--world", $world, "--world-id", "test-world", "--account-keys", "$out\jwks.json", "--steps", "4200", $(if ($Mutant -eq "allow-guests") { "--allow-guests" }))
  Remove-Item Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
  $port = Bound-Port $srv "$out\server.log" "Serving on UDP port "
  if ($port -eq 0) { Write-Host "server did not start"; exit 1 }
  $cl = @("--no-audio", "--join", "127.0.0.1:$port", "--world", $world, "--steps", "200", "--stand")
  # A refresh token is spent once it is used, and using it again ends every sign-in of the account. So the signed-in browsers
  # (A, then E, then C) take it in turn: each starts only when the one before has kept its new token.
  $a = Start-P "clientA" $exe ($cl + @("--world-id", "test-world", "--account-url", $url, "--signin-dir", "$out\dirA", "--lock", "4321"))
  $f = Start-P "clientF" $exe ($cl + @("--world-id", "test-world", "--account-url", $url, "--signin-dir", "$out\dirF"))
  [void](Wait-Line "$out\server.log" "joined: Mo, young, invited" 60)
  $b =Start-P "clientB" $exe ($cl + @("--world-id", "test-world", "--signin-dir", "$out\dirB", "--guest"))
  $d = Start-P "clientD" $exe (@("--no-audio", "--join", "127.0.0.1:$port", "--world", $world, "--steps", "1400", "--stand", "--world-id", "test-world", "--signin-dir", "$out\dirD", "--no-statement"))
  [void](Wait-Line "$out\server.log" "joined: Ada L, adult" 60)
  $e = Start-P "clientE" $exe ($cl + @("--world-id", "test-world", "--account-url", $url, "--signin-dir", "$out\dirA", "--profile", "Konner"))
  [void](Wait-Line "$out\server.log" "joined: Konner, young" 60)
  $n = Start-P "clientN" $exe (@("--no-audio", "--join", "127.0.0.1:$port", "--world", $world, "--steps", "1400", "--stand", "--world-id", "test-world", "--account-url", $url, "--signin-dir", "$out\dirA"))
  [void](Wait-Line "$out\clientN.log" "signed no statement" 60)
  Copy-Item -Recurse "$out\dirA" "$out\dirC"
  $c = Start-P "clientC" $exe ($cl + @("--world-id", "other-world", "--account-url", $url, "--signin-dir", "$out\dirC", "--lock", "4321"))
  foreach ($p in @($a, $b, $c, $d, $e, $f, $n)) { Wait-Exit $p 120 }
  Wait-Exit $srv 120
  $sl = "$out\server.log"
  $joined = @(Select-String -Path $sl -Pattern "sim: person \d+ joined at step").Count
  Check "A joined signed in, with its name" (Has $sl "joined.*signed in as \S+ \([^,]+\)\s*$")
  Check "B, a guest, was refused" (Has $sl "refused: a guest, and guests are not admitted")
  Check "F joined as the invited friend, young" (Has $sl "joined: Mo, young, invited\s*$")
  Check "N, the holder without the code, sent no statement" (Has "$out\clientN.log" "signed in, but the service signed no statement")
  Check "C refused: its statement is bad" (Has $sl "refused: its statement is bad")
  Check "C's statement was a signed-in one, not a guest's" (Has "$out\clientC.log" "answering the server as the signed-in person")
  Check "D refused: no statement" (Has $sl "refused: no statement")
  Check "E joined as the child, young" (Has $sl "joined: Konner, young\s*$")
  Check "A joined with the alias and band the holder typed" (Has $sl "joined: Ada L, adult\s*$")
  Check "exactly three joined (A, E and F), got $joined" ($joined -eq 3)
  Check "A signed in from refresh.sec alone" (Has "$out\clientA.log" "answering the server as the signed-in person")
  $srv2 = Start-P "server2" $srvExe @("--port", "0", "--loopback", "--world", $world, "--world-id", "test-world", "--account-keys", "$out\jwks.json", "--allow-guests", "--steps", "900")
  $port2 = Bound-Port $srv2 "$out\server2.log" "Serving on UDP port "
  if ($port2 -eq 0) { throw "the --allow-guests server did not start" }
  $g = Start-P "clientG" $exe @("--no-audio", "--join", "127.0.0.1:$port2", "--world", $world, "--steps", "200", "--stand", "--world-id", "test-world", "--signin-dir", "$out\dirB", "--guest")
  Wait-Exit $g 120
  Wait-Exit $srv2 120
  Check "with --allow-guests, G joined as a guest" (Has "$out\server2.log" "joined.*\(guest \w+, guest\)")
} catch { Write-Host "ERROR: $_"; $fail++ } finally {
  foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }
  Remove-Item $env:PEGASUS_MESH_CACHE -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fail -gt 0) { Write-Host "SIGNIN TEST FAILED ($fail)"; exit 1 }
Write-Host "SIGNIN TEST PASSED"; exit 0
