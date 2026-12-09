# Sign-in test (W274): the account service, a server that trusts its keys, and headless browsers on loopback.
# Cases: A signed in (admitted, named), B guest (admitted), C a statement for another world (refused), D no statement (refused after its wait),
# E the holder's child profile (W305: admitted under the child's alias, young).
# W306: also the token's protected store, a refresh.txt moved into it, and a second sign-in from the store alone.
# Usage: signin-test.ps1 [-Mutant admit-unverified]   (with the mutant the test must FAIL: D gets in). Build first: pegasus, pegasusserver, accountservice (debug).
param([string]$Mutant = "")
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$pg = Split-Path -Parent $here
$root = Split-Path -Parent $pg
$exe = Join-Path $pg "build\release\pegasus.exe"
$srvExe = Join-Path $root "pegasusserver\build\release\pegasusserver.exe"
if (-not (Test-Path -LiteralPath $srvExe -PathType Leaf)) { Write-Output "FAIL: no server exe: looked for $([IO.Path]::GetFullPath($srvExe)) (build pegasusserver)"; exit 1 }
$accExe = Join-Path $root "accountservice\build\debug\accountservice.exe"
$env:PATH = "$env:PATH;C:\libs\SDL3-3.4.16\lib\x64;C:\src\cone\deps\openssl"
$env:PEGASUS_MESH_CACHE = Join-Path $env:TEMP "signin-test-cache-$PID"
$out = Join-Path $pg "build\run-signin$Mutant"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item "$out\*" -Recurse -Force -ErrorAction SilentlyContinue
$procs = @()
function Start-P($name, $file, $argv) {
  $p = Start-Process -FilePath $file -ArgumentList $argv -WorkingDirectory $pg -RedirectStandardOutput "$out\$name.log" -RedirectStandardError "$out\$name.err" -PassThru -WindowStyle Hidden
  $script:procs += $p; $p
}
function Wait-Line($file, $pattern, $secs) {
  $end = (Get-Date).AddSeconds($secs)
  while ((Get-Date) -lt $end) {
    if ((Test-Path $file) -and (Select-String -Path $file -Pattern $pattern -Quiet)) { return $true }
    Start-Sleep -Milliseconds 100
  }
  $false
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
  $aport = Get-Random -Minimum 8500 -Maximum 8900
  $port = Get-Random -Minimum 47200 -Maximum 48900
  Set-Content "$out\first-party.txt" @("# our own worlds", "https://jondgoodwin.com/", "test-world")
  $acc = Start-P "account" $accExe @("$aport", "$out\accounts.db", "--first-party", "$out\first-party.txt")
  if (-not (Wait-Line "$out\account.log" "isten|serving|port" 15)) { Start-Sleep -Seconds 1 }
  $url = "http://127.0.0.1:$aport"
  # sign in by an emailed code: the service prints the code on its console (the stand-in for mail); this script types it on the browser's stdin
  $psi = New-Object System.Diagnostics.ProcessStartInfo
  $psi.FileName = $exe; $psi.WorkingDirectory = $pg; $psi.UseShellExecute = $false
  $psi.RedirectStandardInput = $true; $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
  $psi.Arguments = "--no-audio --signin ada@example.org --account-url $url --signin-dir `"$out\dirA`""
  # .NET writes the console input encoding's preamble on a redirected stdin; where that is UTF-8 with a BOM (as on Jon's
  # laptop, 6 Dec), the code arrived as BOM + digits and was refused. Type with no preamble.
  $inEnc = [Console]::InputEncoding; [Console]::InputEncoding = New-Object System.Text.UTF8Encoding $false
  $si = [System.Diagnostics.Process]::Start($psi)
  [Console]::InputEncoding = $inEnc
  $siOut = $si.StandardOutput.ReadToEndAsync()
  if (-not (Wait-Line "$out\account.log" "the code for ada@example.org is \d{6}\s*$" 20)) { Write-Host "no code printed"; exit 1 }
  $code = (Select-String -Path "$out\account.log" -Pattern "the code for ada@example.org is (\d{6})").Matches[0].Groups[1].Value
  Write-Host "code typed: [$code]"
  # a new account: the code, then the holder's alias and age band
  $cb = [System.Text.Encoding]::ASCII.GetBytes("$code`nAda L`nadult`n"); $si.StandardInput.BaseStream.Write($cb, 0, $cb.Length); $si.StandardInput.BaseStream.Flush(); $si.StandardInput.Close()
  Wait-Exit $si 30
  Set-Content "$out\signin.log" $siOut.Result
  Check "sign-in ended with the token kept" ($si.ExitCode -eq 0 -and (Has "$out\signin.log" "signed in as"))
  # the holder adds a child's profile (this spends the token and keeps the next, so the store is read after it)
  $add = Start-P "addprofile" $exe @("--no-audio", "--add-profile", "Konner", "--age-band", "under13", "--account-url", $url, "--signin-dir", "$out\dirA")
  Wait-Exit $add 30
  Check "the child's profile was added" (Has "$out\addprofile.log" "added the profile Konner")
  $token = Read-Token "$out\dirA"
  Check "the token is kept as refresh.sec, and no refresh.txt" ($token.Length -gt 20 -and -not (Test-Path "$out\dirA\refresh.txt"))
  Check "refresh.sec does not hold the token's bytes" (-not (Holds "$out\dirA\refresh.sec" $token))
  Invoke-WebRequest "$url/jwks.json" -OutFile "$out\jwks.json" -UseBasicParsing
  # First, a login from before the store (W306): a plain refresh.txt and no refresh.sec. One client against a server of its own signs
  # in by it, and moves it into the store. A, below, then signs in from refresh.sec alone. (This cannot come after C: C spends a used
  # token, and the service then ends every sign-in of the account.)
  [IO.File]::WriteAllText("$out\dirA\refresh.txt", $token)
  Remove-Item "$out\dirA\refresh.sec"
  $port0 = $port + 1
  $srv0 = Start-P "server0" $srvExe @("--port", "$port0", "--loopback", "--world", "worlds\first.ddd", "--world-id", "test-world", "--account-keys", "$out\jwks.json", "--steps", "900")
  if (-not (Wait-Line "$out\server0.log" "Serving on UDP port" 60)) { Write-Host "first server did not start"; exit 1 }
  $m = Start-P "clientM" $exe @("--no-audio", "--join", "127.0.0.1:$port0", "--world", "worlds\first.ddd", "--steps", "200", "--stand", "--world-id", "test-world", "--account-url", $url, "--signin-dir", "$out\dirA")
  Wait-Exit $m 120
  Wait-Exit $srv0 120
  Check "a refresh.txt signs in by refresh" ((Has "$out\clientM.log" "answering the server as the signed-in person") -and (Has "$out\server0.log" "joined.*signed in as \S+ \([^,]+\)\s*$"))
  Check "it was moved into refresh.sec and deleted" (-not (Test-Path "$out\dirA\refresh.txt") -and (Test-Path "$out\dirA\refresh.sec"))
  $next = Read-Token "$out\dirA"
  Check "the store holds the rotated token" ($next.Length -gt 20 -and $next -ne $token)
  if ($Mutant -ne "") { $env:PEGASUS_MUTANT = $Mutant }
  $world = "worlds\first.ddd"
  $srv = Start-P "server" $srvExe @("--port", "$port", "--loopback", "--world", $world, "--world-id", "test-world", "--account-keys", "$out\jwks.json", "--steps", "1800")
  Remove-Item Env:PEGASUS_MUTANT -ErrorAction SilentlyContinue
  if (-not (Wait-Line "$out\server.log" "Serving on UDP port" 30)) { Write-Host "server did not start"; exit 1 }
  $cl = @("--no-audio", "--join", "127.0.0.1:$port", "--world", $world, "--steps", "200", "--stand")
  # A refresh token is spent once it is used, and using it again ends every sign-in of the account. So the signed-in browsers
  # (A, then E, then C) take it in turn: each starts only when the one before has kept its new token.
  $a = Start-P "clientA" $exe ($cl + @("--world-id", "test-world", "--account-url", $url, "--signin-dir", "$out\dirA"))
  Start-Sleep -Milliseconds 1500
  $b = Start-P "clientB" $exe ($cl + @("--world-id", "test-world", "--signin-dir", "$out\dirB", "--guest"))
  $d = Start-P "clientD" $exe (@("--no-audio", "--join", "127.0.0.1:$port", "--world", $world, "--steps", "1400", "--stand", "--world-id", "test-world", "--signin-dir", "$out\dirD", "--no-statement"))
  [void](Wait-Line "$out\server.log" "joined: Ada L, adult" 20)
  $e = Start-P "clientE" $exe ($cl + @("--world-id", "test-world", "--account-url", $url, "--signin-dir", "$out\dirA", "--profile", "Konner"))
  [void](Wait-Line "$out\server.log" "joined: Konner, young" 20)
  Copy-Item -Recurse "$out\dirA" "$out\dirC"
  $c = Start-P "clientC" $exe ($cl + @("--world-id", "other-world", "--account-url", $url, "--signin-dir", "$out\dirC"))
  foreach ($p in @($a, $b, $c, $d, $e)) { Wait-Exit $p 120 }
  Wait-Exit $srv 120
  $sl = "$out\server.log"
  $joined = @(Select-String -Path $sl -Pattern "sim: person \d+ joined at step").Count
  Check "A joined signed in, with its name" (Has $sl "joined.*signed in as \S+ \([^,]+\)\s*$")
  Check "B joined as a guest" (Has $sl "joined.*\(guest \w+, guest\)")
  Check "C refused: its statement is bad" (Has $sl "refused: its statement is bad")
  Check "C's statement was a signed-in one, not a guest's" (Has "$out\clientC.log" "answering the server as the signed-in person")
  Check "D refused: no statement" (Has $sl "refused: no statement")
  Check "E joined as the child, young" (Has $sl "joined: Konner, young\s*$")
  Check "A joined with the alias and band the holder typed" (Has $sl "joined: Ada L, adult\s*$")
  Check "exactly three joined (A, B and E), got $joined" ($joined -eq 3)
  Check "A signed in from refresh.sec alone" (Has "$out\clientA.log" "answering the server as the signed-in person")
} catch { Write-Host "ERROR: $_"; $fail++ } finally {
  foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }
  Remove-Item $env:PEGASUS_MESH_CACHE -Recurse -Force -ErrorAction SilentlyContinue
}
if ($fail -gt 0) { Write-Host "SIGNIN TEST FAILED ($fail)"; exit 1 }
Write-Host "SIGNIN TEST PASSED"; exit 0
